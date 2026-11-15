import Audit
import AuditWorkflow
import LogbookModel
import Review
import SwiftUI

/// The inspector for a review table, laid out like LogTen's: the selected finding's Checks
/// section first, then its evidence and its flight's details, with any correction's changes
/// shown in place and the details its sources disagree with marked. The decision bar stays in
/// view below.
struct FindingInspector: View {
  let session: LogbookSession

  private var selectedFinding: Finding? {
    guard session.selectedFindingIDs.count == 1, let id = session.selectedFindingIDs.first else {
      return nil
    }
    return session.finding(id)
  }

  var body: some View {
    Group {
      if let finding = selectedFinding {
        FindingDetail(session: session, finding: finding)
          .id(finding.id)
      } else if session.selectedFindingIDs.isEmpty {
        ContentUnavailableView {
          Text("No Finding Selected")
        } description: {
          if !session.listedFindingIDs.isEmpty {
            Text("Select a finding to see its evidence and decide it.")
          }
        }
      } else {
        SeveralFindingsView(session: session)
      }
    }
    .accessibilityIdentifier("findingInspector")
  }
}

/// Several selected findings, decided together, with what the fix button would do with those
/// not yet marked.
private struct SeveralFindingsView: View {
  let session: LogbookSession

  private var hasDraftNotes: Bool {
    session.selectedFindingIDs.contains { !session.note(for: $0).isEmpty }
  }

  var body: some View {
    let selection = session.fixSelection
    ContentUnavailableView {
      Text("\(selection.count, format: .number) Findings Selected")
    } description: {
      FixBreakdown(selection: selection)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .safeAreaBar(edge: .bottom) {
      DecisionBar(
        session: session,
        status: .several(selection),
        selection: selection,
        hasDraftNotes: hasDraftNotes
      )
    }
  }
}

/// How the findings not yet marked to fix would be fixed: by the app, by hand in LogTen, or
/// not until a correction is picked for each. Each kind present takes a line.
private struct FixBreakdown: View {
  let selection: FixSelection

  private var lines: [String] {
    [
      selection.correctable.isEmpty
        ? nil : String(localized: "\(selection.correctable.count) can be corrected automatically"),
      selection.byHand.isEmpty
        ? nil : String(localized: "\(selection.byHand.count) must be fixed in LogTen"),
      selection.needsChoice.isEmpty
        ? nil
        : String(
          localized:
            "\(selection.needsChoice.count) need a correction chosen. Select each on its own to pick one."
        )
    ]
    .compactMap(\.self)
  }

  var body: some View {
    if !lines.isEmpty {
      Text(lines.joined(separator: "\n"))
    }
  }
}

/// One finding in full, with the decision bar below.
private struct FindingDetail: View {
  let session: LogbookSession
  let finding: Finding

  private var flight: Flight? { finding.recordIDs.lazy.compactMap { session.flight($0) }.first }

  private var shownCorrection: CorrectionOption? { session.shownCorrection(of: finding) }

  private var flightRestriction: CorrectionRestriction? {
    CorrectionRestriction(protecting: finding.recordIDs.compactMap { session.flight($0) })
  }

  var body: some View {
    InspectorPage {
      if let flightRestriction {
        InfoNote { Text(flightRestriction.flightWarning) }
      }
      InspectorSection(String(localized: "Checks")) {
        FindingChecks(session: session, finding: finding)
      }
      FindingEvidenceSections(session: session, finding: finding, flight: flight)
      if let flight {
        FlightLinksSection(
          session: session,
          flight: flight,
          flyStoURLs: session.auditRun?.followUps[finding.id]?.sources ?? []
        )
        FlightDetailsSections(
          details: FlightDetails(
            flight: flight,
            customFields: session.logbook?.customFields ?? [],
            timeZone: session.settings.pilot.homeTimeZone,
            changes: session.shownChanges(of: finding),
            discrepancies: discrepancies(on: flight)
          )
        )
      }
    }
    .safeAreaBar(edge: .bottom) {
      DecisionBar(
        session: session,
        status: .finding(
          session.reviewBook.decision(for: finding.id),
          correction: shownCorrection?.title
        ),
        selection: session.fixSelection,
        explainsFixInLogTen: shownCorrection == nil,
        noteFindingID: finding.id,
        flight: flight
      )
    }
  }

  private func discrepancies(on flight: Flight) -> [SourceDiscrepancy] {
    (session.auditRun?.sourceChoices[flight.id] ?? []).compactMap {
      SourceDiscrepancy($0, flight: flight)
    }
  }
}

#Preview("Selected Finding", traits: .sampleSession { PreviewHelper.selectFinding(in: $0) }) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { FindingInspector(session: session) }
}

#Preview(
  "Scrolled to a Pinned Section Bar",
  traits: .sampleSession { PreviewHelper.selectFinding(in: $0) }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview {
    FindingInspector(session: session)
      .defaultScrollAnchor(.center)
  }
}

#Preview(
  "Several Corrections",
  traits: .sampleSession { session in
    PreviewHelper.selectFinding(in: session) { $0.corrections.count > 1 }
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { FindingInspector(session: session) }
}

#Preview(
  "Several Selected",
  traits: .sampleSession { session in
    session.sidebarSelection = .audit(.logbookConsistency)
    let findings = session.findings(in: FindingList(queue: .logbookConsistency))
    session.selectedFindingIDs = Set(findings.prefix(3).map(\.id))
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { FindingInspector(session: session) }
}

#Preview(
  "No Selection",
  traits: .sampleSession { $0.sidebarSelection = .audit(.logbookConsistency) }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { FindingInspector(session: session) }
}
