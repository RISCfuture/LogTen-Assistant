import Corrections
import SwiftUI

/// The inspector for Applied History: the selected batch, its status and its changes.
struct AppliedHistoryInspector: View {
  let session: LogbookSession

  private var entry: ApplyJournalEntry? {
    session.selectedJournalEntryID.flatMap { session.journal?.entry($0) }
  }

  private var hasEntries: Bool { session.journal?.entries.isEmpty == false }

  var body: some View {
    Group {
      if let entry {
        JournalEntryDetail(entry: entry, session: session)
          .id(entry.id)
      } else {
        ContentUnavailableView {
          Text("No Batch Selected")
        } description: {
          if hasEntries {
            Text("Select a batch to see its status and changes.")
          }
        }
      }
    }
    .accessibilityIdentifier("appliedHistoryInspector")
  }
}

#Preview(
  "Nothing Applied",
  traits: .sampleSession { $0.sidebarSelection = .audit(.appliedHistory) }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { AppliedHistoryInspector(session: session) }
}

#Preview(
  "No Selection",
  traits: .sampleSession { session in
    PreviewHelper.selectAppliedBatch(in: session)
    session.selectedJournalEntryID = nil
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { AppliedHistoryInspector(session: session) }
}

#Preview(
  "Batch Selected",
  traits: .sampleSession(PreviewHelper.selectAppliedBatch)
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { AppliedHistoryInspector(session: session) }
}
