import AuditWorkflow
import LogbookModel
import Review
import SwiftUI

/**
 The review decision for the selected findings, kept in view below the finding inspector.

 It states the decision plainly and offers two buttons that toggle. The fix button marks each
 finding for correction when the app can make the correction, otherwise to fix in LogTen,
 which lists the entry to change by hand when fixes are applied; once the findings are marked,
 it returns them to unreviewed. Keep as Logged works the same way. The rarer decisions are in a
 menu. The note below is the user's own reminder, shown again when they fix the entry. The
 Review menu has every decision with its shortcut.
 */
struct DecisionBar: View {
  let session: LogbookSession
  let status: DecisionStatus

  /// The selected findings, sorted by what the buttons do with them.
  let selection: FixSelection

  /// Whether to explain Fix in LogTen, for a finding the app can't correct.
  var explainsFixInLogTen = false

  /// The finding whose note the bar edits, or nil when it decides several at once.
  var noteFindingID: FindingID?

  /// The flight to show in LogTen, when the bar decides one finding about a flight.
  var flight: Flight?

  /// Whether any of the several selected findings has a note that a decision for all of them
  /// won't record.
  var hasDraftNotes = false

  var body: some View {
    VStack(alignment: .leading) {
      HStack(alignment: .firstTextBaseline) {
        DecisionStatusLabel(status: status)
        Spacer()
        if let flight {
          ShowInLogTenButton(
            session: session,
            flight: flight,
            accessibilityIdentifier: "findingInspector.showInLogTen"
          )
          .buttonStyle(.link)
        }
        MoreDecisionsMenu(session: session, selection: selection)
      }
      DecisionButtons(session: session, selection: selection)
      if explainsFixInLogTen {
        Text(
          "LogTen Assistant can’t make this change. Fix in LogTen lists the entry when you apply fixes, with a button that opens it in LogTen."
        )
        .foregroundStyle(.secondary)
        .accessibilityIdentifier("findingInspector.fixInLogTenExplanation")
      }
      if let noteFindingID {
        NoteField(session: session, findingID: noteFindingID, fixAction: selection.fixAction)
      } else if hasDraftNotes {
        Text("Notes aren’t recorded for several findings at once.")
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("findingInspector.draftsNotice")
      }
    }
    .inspectorTextSize()
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.windowBackground)
    .overlay(alignment: .top) { Divider() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("findingInspector.decisionButtons")
  }
}

/// What the decision bar reports about the selection.
enum DecisionStatus {
  /// One finding's decision, with the title of the correction it records or would record.
  case finding(ReviewDecision, correction: String?)

  /// Several findings, sorted by what the buttons do with them.
  case several(FixSelection)
}

/// The selection's decision, stated plainly.
private struct DecisionStatusLabel: View {
  let status: DecisionStatus

  var body: some View {
    switch status {
      case let .finding(decision, correction):
        Label {
          VStack(alignment: .leading) {
            Text(decision.statusTitle)
            if let correction, decision == .correction {
              Text("Correction: \(correction)").foregroundStyle(.secondary)
            }
          }
        } icon: {
          Image(systemName: decision.systemImage).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("findingInspector.decision")
      case let .several(selection):
        SeveralStatusText(count: selection.count, marked: selection.marked.count)
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("findingInspector.decision")
    }
  }
}

/// How many of several findings are marked to be fixed.
private struct SeveralStatusText: View {
  let count: Int
  let marked: Int

  var body: some View {
    if marked == count {
      Text("All \(count, format: .number) marked to fix")
    } else if marked > 0 {
      Text("\(marked, format: .number) of \(count, format: .number) marked to fix")
    } else {
      Text("None marked to fix")
    }
  }
}

/// Keep as Logged and the fix button, side by side when their titles fit, otherwise stacked.
private struct DecisionButtons: View {
  let session: LogbookSession
  let selection: FixSelection

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack { buttons }
      VStack { buttons }
    }
    .controlSize(.regular)
  }

  @ViewBuilder private var buttons: some View {
    KeepButton(session: session, action: selection.keepAction)
    FixButton(session: session, action: selection.fixAction)
      .disabled(!selection.canFix)
  }
}

/// The button that marks the selected findings to fix, or returns them to unreviewed. It's
/// prominent while it marks them.
private struct FixButton: View {
  let session: LogbookSession
  let action: FixAction

  var body: some View {
    let button = Button {
      session.performFix(advancing: true)
    } label: {
      Text(action.title).frame(maxWidth: .infinity)
    }
    .accessibilityIdentifier("decide.fix")
    if action == .unmark {
      button
    } else {
      button.buttonStyle(.borderedProminent)
    }
  }
}

/// The button that keeps the selected findings as logged, or returns them to unreviewed.
private struct KeepButton: View {
  let session: LogbookSession
  let action: KeepAction

  var body: some View {
    Button {
      session.performKeep(advancing: true)
    } label: {
      Text(action.title).frame(maxWidth: .infinity)
    }
    .accessibilityIdentifier("decide.keep")
  }
}

/// The note on one finding's decision, bound to the session so an unreviewed finding's draft
/// survives a change of selection and a decided finding's record updates in place.
private struct NoteField: View {
  let session: LogbookSession
  let findingID: FindingID
  let fixAction: FixAction

  @FocusState private var isFocused: Bool

  private var note: Binding<String> {
    Binding {
      session.note(for: findingID)
    } set: {
      session.setNote($0, for: findingID)
    }
  }

  private var help: String {
    guard fixAction != .unmark else { return "" }
    return String(localized: "Press ⌘↩ to \(fixAction.title.localizedLowercase) with this note.")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      TextField("Note", text: note, prompt: Text("Note to yourself"), axis: .vertical)
        .labelsHidden()
        .lineLimit(1...3)
        .frame(maxWidth: .infinity)
        .focused($isFocused)
        .onChange(of: isFocused) {
          session.isEditingText = isFocused
          if !isFocused { session.commitDecisionEdit() }
        }
        .onSubmit {
          session.commitDecisionEdit()
          session.focusTable()
        }
        .onDisappear {
          if isFocused { session.isEditingText = false }
          session.commitDecisionEdit()
        }
        .help(help)
        .accessibilityIdentifier("findingInspector.note")
      Text("Shown again when you fix the entry.")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
  }
}

/// The decisions made less often: whichever of Mark for Correction and Fix in LogTen the fix
/// button doesn't make, Needs More Evidence and Reset Decision.
private struct MoreDecisionsMenu: View {
  let session: LogbookSession
  let selection: FixSelection

  var body: some View {
    Menu {
      if selection.fixAction != .markForCorrection {
        DecisionButton(session: session, decision: .correction)
          .disabled(!selection.canMarkForCorrection)
      }
      if selection.fixAction != .fixInLogTen {
        DecisionButton(session: session, decision: .fixInLogTen)
      }
      DecisionButton(session: session, decision: .needsEvidence)
      Divider()
      DecisionButton(session: session, decision: .unreviewed)
    } label: {
      Label("More Decisions", systemImage: "ellipsis.circle")
        .labelStyle(.iconOnly)
    }
    .menuStyle(.button)
    .buttonStyle(.borderless)
    .menuIndicator(.hidden)
    .fixedSize()
    .help("More Decisions")
    .accessibilityIdentifier("findingInspector.moreDecisions")
  }
}

/// A menu item that records one decision for the selected findings. Reset Decision stays where
/// it is; the others move on to the next unreviewed finding.
private struct DecisionButton: View {
  let session: LogbookSession
  let decision: ReviewDecision

  var body: some View {
    Button(decision.actionName) { session.decideAndAdvance(decision) }
      .accessibilityIdentifier("decide.\(decision.rawValue)")
  }
}

#Preview(
  "Unreviewed with a Note",
  traits: .sampleSession { session in
    PreviewHelper.selectFinding(in: session) { session.canApprove($0, amongSeveral: false) }
    if let id = session.selectedFindingIDs.first {
      session.setNote("Correct the in time from the Hobbs meter.", for: id)
    }
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { FindingInspector(session: session) }
}

#Preview(
  "No Correction Offered",
  traits: .sampleSession { session in
    PreviewHelper.selectFinding(in: session) { !session.canApprove($0, amongSeveral: false) }
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { FindingInspector(session: session) }
}

#Preview(
  "Marked for Correction",
  traits: .sampleSession { session in
    PreviewHelper.selectFinding(in: session) { session.canApprove($0, amongSeveral: false) }
    session.decide(.correction)
    if let id = session.selectedFindingIDs.first {
      session.setNote("Signed by the instructor.", for: id)
    }
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { FindingInspector(session: session) }
}

#Preview(
  "Several, One Marked",
  traits: .sampleSession { session in
    session.sidebarSelection = .audit(.logbookConsistency)
    _ = PreviewHelper.approvableFindings(in: session)
    session.selectedFindingIDs = session.listedFindingIDs
    session.decide(.correction)
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { FindingInspector(session: session) }
}

#Preview(
  "Several with Notes",
  traits: .sampleSession { session in
    session.sidebarSelection = .audit(.logbookConsistency)
    let listed = session.listedFindingIDs
    let approvable = PreviewHelper.approvableFindings(in: session).filter { listed.contains($0.id) }
    let findings = session.findings(in: FindingList(queue: .logbookConsistency))
    let other = findings.first { !session.canApprove($0, amongSeveral: true) }
    let selected = approvable.prefix(2).map(\.id) + [other?.id].compactMap(\.self)
    session.selectedFindingIDs = Set(selected)
    if let id = selected.first {
      session.setNote("Checked against the Hobbs meter.", for: id)
    }
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { FindingInspector(session: session) }
}
