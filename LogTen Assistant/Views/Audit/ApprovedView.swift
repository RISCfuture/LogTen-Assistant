import Corrections
import LogbookModel
import Review
import SwiftUI

/// Audit & Fix ▸ Approved: the findings marked for correction or to fix in LogTen, ready to
/// apply.
struct ApprovedView: View {
  @Bindable var session: LogbookSession

  private var rows: [FindingRow] {
    FindingRow.rows(
      for: session.findingsMarkedToFix.filter(session.matchesSearch),
      book: session.reviewBook,
      picked: session.pickedCorrections,
      pickedOptionalEdits: session.pickedOptionalEdits,
      customFields: session.logbook?.customFields ?? [],
      flight: session.flight
    )
  }

  private var retiredCount: Int { session.carryForward?.retired.count ?? 0 }

  private var showsBar: Bool { session.hasFixesToApply || retiredCount > 0 }

  var body: some View {
    let rows = rows
    Group {
      if !rows.isEmpty {
        FindingsTable(
          rows: rows,
          timeZone: session.settings.pilot.homeTimeZone,
          selection: $session.selectedFindingIDs,
          session: session,
          kind: "approved",
          recordedDates: session.recordedFixDates
        )
      } else if !session.hasFixesToApply {
        ContentUnavailableView(
          "No Approved Fixes",
          systemImage: "tray",
          description: Text(
            "Mark findings for correction or to fix in LogTen in a review page to apply them here."
          )
        )
      } else {
        ContentUnavailableView.search
      }
    }
    .scrollEdgeEffectStyle(.hard, for: .bottom)
    .safeAreaBar(edge: .bottom) {
      if showsBar {
        ApprovedBar(
          session: session,
          fixCount: session.approvedCorrections.count,
          handFixCount: session.findingsToFixInLogTen.count
        )
      }
    }
  }
}

/// Counts every finding marked to fix, whatever the search shows, with the Apply button.
private struct ApprovedBar: View {
  let session: LogbookSession
  let fixCount: Int
  let handFixCount: Int

  private var retired: Int { session.carryForward?.retired.count ?? 0 }

  private var recordedDates: [Date] { Array(session.recordedFixDates.values) }

  /// How many fixes the app applies and how many the user makes in LogTen, leaving out a kind
  /// with none.
  private var counts: String {
    [
      fixCount > 0 ? String(localized: "\(fixCount) fixes to apply") : nil,
      handFixCount > 0 ? String(localized: "\(handFixCount) findings to fix in LogTen") : nil
    ]
    .compactMap(\.self)
    .formatted(.list(type: .and))
  }

  var body: some View {
    HStack {
      VStack(alignment: .leading) {
        Text(counts)
        if let latest = recordedDates.max() {
          RecordedFixesNote(count: recordedDates.count, latest: latest)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("approved.recordedNote")
        }
        if retired > 0 {
          Text(
            "\(retired) earlier decisions no longer apply because their findings are gone."
          )
          .foregroundStyle(.secondary)
        }
      }
      Spacer()
      Button("Apply Fixes…") { session.presentedSheet = .apply }
        .disabled(fixCount + handFixCount == 0 || !session.canStartDataTask)
        .accessibilityIdentifier("approved.apply")
    }
    .padding()
  }
}

/// How many approved fixes were recorded but not sent to LogTen, and when the latest was:
/// “3 fixes recorded Nov 9 — not sent to LogTen”.
struct RecordedFixesNote: View {
  let count: Int
  let latest: Date

  var body: some View {
    Text(
      "\(count) fixes recorded \(latest, format: .dateTime.month().day()) — not sent to LogTen"
    )
  }
}

#Preview(
  "Approved Fixes",
  traits: .sampleSession { session in
    PreviewHelper.approveCorrections(in: session)
    session.sidebarSelection = .audit(.approved)
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  PageColumnPreview(session: session)
}

#Preview(
  "Recorded Before",
  traits: .sampleSession { session in
    PreviewHelper.approveAndRecord(3, in: session)
    session.sidebarSelection = .audit(.approved)
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  PageColumnPreview(session: session)
}

#Preview("No Approved Fixes", traits: .sampleSession { $0.sidebarSelection = .audit(.approved) }) {
  @Environment(LogbookSession.self)
  @Previewable var session
  PageColumnPreview(session: session)
}
