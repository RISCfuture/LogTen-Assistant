import Corrections
import LogbookModel
import SwiftUI

/// A batch’s details in the inspector: what it did, its status and its changes by flight.
struct JournalEntryDetail: View {
  let entry: ApplyJournalEntry
  let session: LogbookSession

  private var labels: LogbookLabels { LogbookLabels(session: session) }

  var body: some View {
    InspectorPage {
      InspectorSection(String(localized: "Batch")) {
        LabeledContent("Applied") {
          Text(entry.receipt.deliveredAt.formatted(date: .abbreviated, time: .shortened))
        }
        LabeledContent("Action") { Text(entry.actionTitle) }
        LabeledContent("Flights") {
          Text(entry.batch.recordIDs.count, format: .number).monospacedDigit()
        }
        LabeledContent("Changes") {
          Text(entry.batch.changes.count, format: .number).monospacedDigit()
        }
        if entry.isAwaitingVerification {
          Button("Verify Again") { Task { await session.verifyAgain(entry.id) } }
            .disabled(!session.canVerifyAgain(entry))
            .help("Check that LogTen shows this batch’s changes, so it can be reverted")
            .accessibilityIdentifier("appliedHistory.verifyAgain")
        }
        Button("Revert Batch…") { session.revertingEntryID = entry.id }
          .disabled(!session.canRevert(entry))
          .accessibilityIdentifier("appliedHistory.revert")
      }
      InspectorSection(String(localized: "Status")) {
        BatchStatus(entry: entry, labels: labels)
      }
      InspectorSection(String(localized: "Changes")) {
        BatchChanges(
          changes: entry.batch.changes,
          labels: labels,
          customFields: session.logbook?.customFields ?? []
        )
      }
    }
  }
}

/// The batch's status, such as “Verified”, followed by anything its verification found, by
/// flight.
private struct BatchStatus: View {
  let entry: ApplyJournalEntry
  let labels: LogbookLabels

  private var issues: [VerificationIssue] { entry.verification?.issues ?? [] }

  /// The flights the issues concern, in order, with `nil` for issues about no one flight.
  private var recordIDs: [RecordID?] {
    var seen = Set<RecordID?>()
    return issues.map(\.recordID).filter { seen.insert($0).inserted }
  }

  var body: some View {
    VStack(alignment: .leading) {
      Label(entry.displayStatus, systemImage: entry.statusSymbol)
        .foregroundStyle(.secondary)
        .accessibilityIdentifier("appliedHistory.status")
      ForEach(recordIDs, id: \.self) { recordID in
        VStack(alignment: .leading) {
          if let recordID {
            InspectorSubheading(labels.flightHeading(recordID))
          }
          ForEach(issues.filter { $0.recordID == recordID }, id: \.self) { issue in
            Text(labels.explanation(of: issue))
          }
        }
      }
    }
  }
}

/// A batch's changes, grouped under each flight in the order the batch lists them.
private struct BatchChanges: View {
  let changes: [FieldChange]
  let labels: LogbookLabels
  let customFields: [CustomFieldDefinition]

  private var recordIDs: [RecordID] {
    var seen = Set<RecordID>()
    return changes.map(\.recordID).filter { seen.insert($0).inserted }
  }

  var body: some View {
    VStack(alignment: .leading) {
      ForEach(recordIDs, id: \.self) { recordID in
        VStack(alignment: .leading) {
          InspectorSubheading(labels.flightHeading(recordID))
          ProposedChanges(
            changes: changes.filter { $0.recordID == recordID },
            customFields: customFields
          )
        }
      }
    }
  }
}

#Preview("Verified Batch", traits: .sampleSession(PreviewHelper.selectAppliedBatch)) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview {
    if let entry = session.journal?.entries.first {
      JournalEntryDetail(entry: entry, session: session)
    }
  }
}

#Preview("Awaiting Verification", traits: .sampleSession(PreviewHelper.selectUnverifiedBatch)) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview {
    if let entry = session.journal?.entries.first {
      JournalEntryDetail(entry: entry, session: session)
    }
  }
}

#Preview(
  "Verification Issues",
  traits: .sampleSession(PreviewHelper.selectAppliedBatchWithIssues)
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview {
    if let entry = session.journal?.entries.first {
      JournalEntryDetail(entry: entry, session: session)
    }
  }
}
