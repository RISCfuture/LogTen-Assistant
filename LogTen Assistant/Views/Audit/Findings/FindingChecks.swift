import Audit
import AuditWorkflow
import Corrections
import LogbookModel
import Review
import SwiftUI

/// The contents of a finding's Checks section: what it says and how serious it is, the
/// recommendation and the correction options.
struct FindingChecks: View {
  let session: LogbookSession
  let finding: Finding

  var body: some View {
    VStack(alignment: .leading) {
      FindingSummary(session: session, finding: finding)
      if let recommendation = finding.recommendation {
        VStack(alignment: .leading) {
          InspectorSubheading(String(localized: "Recommendation"))
          Text(recommendation)
            .accessibilityIdentifier("findingInspector.recommendation")
        }
      }
      CorrectionChoice(session: session, finding: finding)
    }
  }
}

/// What a finding says, how serious it is, and why it matters.
private struct FindingSummary: View {
  let session: LogbookSession
  let finding: Finding

  @AppStorage(AppSettingsKey.showsFindingIDs)
  private var showsFindingIDs = false

  private var analysis: FindingAnalysis? { session.auditRun?.analyses[finding.id] }
  private var followUp: AuditFollowUp? { session.auditRun?.followUps[finding.id] }

  private var notes: [String] {
    [analysis?.summary, followUp?.summary].compactMap(\.self)
      + (analysis?.notes ?? []) + (followUp?.notes ?? [])
  }

  var body: some View {
    VStack(alignment: .leading) {
      InspectorSubheading(RuleDisplay.title(of: finding.rule))
      SeverityBadge(severity: finding.severity)
        .accessibilityIdentifier("findingInspector.severity")
      Text(finding.message)
        .accessibilityIdentifier("findingInspector.message")
      if let explanation = finding.explanation {
        Text(explanation)
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("findingInspector.explanation")
      }
      if let citation = finding.citation {
        LabeledContent("Reference") {
          CitationText(citation: citation)
        }
      }
      ForEach(notes, id: \.self) { note in
        Text(note).foregroundStyle(.secondary)
      }
      if showsFindingIDs {
        LabeledContent("Finding ID") {
          Text(finding.id.rawValue).monospacedDigit()
        }
      }
    }
  }
}

/// A citation, as a link when it is a web address.
private struct CitationText: View {
  let citation: String

  private var url: URL? {
    URL(string: citation)?.webLink
  }

  var body: some View {
    if let url {
      Link(url.host() ?? citation, destination: url)
    } else {
      Text(citation)
    }
  }
}

/// The finding's correction: a menu of its options and the shown option's optional edits when it
/// offers several options, otherwise the option's title and a checkbox for each optional edit;
/// then the changes the shown option makes and what it does.
private struct CorrectionChoice: View {
  let session: LogbookSession
  let finding: Finding

  private var shown: CorrectionOption? { session.shownCorrection(of: finding) }

  var body: some View {
    if finding.corrections.count > 1 {
      VStack(alignment: .leading) {
        InspectorSubheading(String(localized: "Corrections"))
        CorrectionMenu(session: session, finding: finding, shown: shown)
        if let shown {
          OptionDetail(option: shown, finding: finding, session: session)
        } else {
          Text("Choose the correction to apply.")
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("findingInspector.chooseCorrection")
        }
      }
    } else if let shown {
      VStack(alignment: .leading) {
        InspectorSubheading(String(localized: "Correction: \(shown.title)"))
        ForEach(shown.optionalEdits) { edit in
          OptionalEditToggle(session: session, finding: finding, edit: edit)
        }
        OptionDetail(option: shown, finding: finding, session: session)
      }
    }
  }
}

/// A pull-down menu that picks one of a finding's correction options and includes or leaves out
/// the shown option's optional edits, each a checkmark item.
private struct CorrectionMenu: View {
  let session: LogbookSession
  let finding: Finding
  let shown: CorrectionOption?

  private var selection: Binding<CorrectionOptionID?> {
    Binding {
      shown?.id
    } set: { option in
      if let option { session.pick(option, for: finding) }
    }
  }

  var body: some View {
    Menu(shown?.title ?? String(localized: "Choose a Correction")) {
      Picker("Correction", selection: selection) {
        ForEach(Array(finding.corrections.enumerated()), id: \.element.id) { index, option in
          Text(option.title)
            .tag(Optional(option.id))
            .accessibilityIdentifier("findingInspector.correctionOption.\(index)")
        }
      }
      .pickerStyle(.inline)
      .labelsHidden()
      if let shown, shown.hasOptionalEdits {
        Section("Also Change") {
          ForEach(shown.optionalEdits) { edit in
            OptionalEditToggle(session: session, finding: finding, edit: edit)
          }
        }
      }
    }
    .fixedSize()
    .accessibilityIdentifier("findingInspector.correctionOptions")
  }
}

/// A checkbox, or a checkmark item in a menu, that includes one of the shown correction's
/// optional edits or leaves it out, noting when LogTen can't import the edit, so approving it
/// adds it to the checklist of changes to make by hand.
private struct OptionalEditToggle: View {
  let session: LogbookSession
  let finding: Finding
  let edit: OptionalEdit

  private var isIncluded: Binding<Bool> {
    Binding {
      session.shownOptionalEditChoices(of: finding).includes(edit)
    } set: { included in
      session.setOptionalEdit(edit, included: included, for: finding)
    }
  }

  var body: some View {
    Toggle(isOn: isIncluded) {
      Text(edit.title)
      if !edit.isImportable {
        Text("Make this one in LogTen yourself").foregroundStyle(.secondary)
      }
    }
    .accessibilityIdentifier("findingInspector.optionalEdit.\(edit.id)")
  }
}

/// A correction option's changes and what it does, with a note that approving it adds the change
/// to the checklist when the flight is signed or locked or LogTen can't import it.
private struct OptionDetail: View {
  let option: CorrectionOption
  let finding: Finding
  let session: LogbookSession

  var body: some View {
    ProposedChanges(
      changes: option.changes(including: session.shownOptionalEditChoices(of: finding)),
      customFields: session.logbook?.customFields ?? []
    )
    if let detail = option.detail {
      Text(detail).foregroundStyle(.secondary)
    }
    if finding.correctionRestriction != nil {
      Text(
        "Approving adds the change to the checklist of changes to make in LogTen yourself."
      )
      .foregroundStyle(.secondary)
      .accessibilityIdentifier("findingInspector.restriction")
    } else if !option.isImportable {
      Text(
        "LogTen can’t import this change. Approving it adds it to the checklist of changes to make in LogTen yourself."
      )
      .foregroundStyle(.secondary)
      .accessibilityIdentifier("findingInspector.manualChange")
    }
  }
}

#Preview("Several Corrections", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview {
    if let finding = session.auditRun?.findings.first(where: { $0.corrections.count > 1 }) {
      InspectorPage {
        InspectorSection("Checks") { FindingChecks(session: session, finding: finding) }
      }
    }
  }
}

#Preview("Optional Edits", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview {
    if let finding = session.auditRun?.findings.first(where: {
      $0.corrections.contains(where: \.hasOptionalEdits)
    }) {
      InspectorPage {
        InspectorSection("Checks") { FindingChecks(session: session, finding: finding) }
      }
    }
  }
}

#Preview("No Correction", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview {
    if let finding = session.auditRun?.findings.first(where: \.corrections.isEmpty) {
      InspectorPage {
        InspectorSection("Checks") { FindingChecks(session: session, finding: finding) }
      }
    }
  }
}
