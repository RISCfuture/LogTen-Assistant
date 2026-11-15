import Corrections
import SwiftUI

/// The wizard's last step: what applying does, then each batch and how far delivery has got.
struct ApplyBatchesPage: View {
  let model: ApplyModel

  var body: some View {
    VStack(alignment: .leading) {
      ApplyExplanation(sendsToLogTen: model.sendsToLogTen)
      BatchTable(model: model)
      if model.step == .applying {
        ProgressView(
          value: Double(model.deliveredCount),
          total: Double(max(1, model.batches.count))
        )
        .transition(.opacity)
      }
      ApplyOutcomeNote(model: model)
    }
    .animation(.default, value: model.step)
  }
}

/// What applying does in the current mode, and how to undo it.
private struct ApplyExplanation: View {
  let sendsToLogTen: Bool

  var body: some View {
    VStack(alignment: .leading) {
      if sendsToLogTen {
        Text(
          "The fixes are sent to LogTen in batches, and LogTen asks you to confirm each import. The first batch is a single flight, so a problem shows up before the rest are sent."
        )
        Text(
          "Each batch is checked once LogTen imports it. ⌘Z can’t undo an import; to undo a batch, revert it from Applied History."
        )
      } else {
        Text(
          "Each batch is recorded as a package in the logbook’s workspace folder. Nothing is sent to LogTen, so the logbook doesn’t change."
        )
        Text(
          "A package is one LogTen import file: the data behind a logten:// link. There is one per batch, and the first holds a single flight."
        )
      }
    }
    .foregroundStyle(.secondary)
  }
}

/// The batches, pilot first, and where each stands.
private struct BatchTable: View {
  let model: ApplyModel

  private var rows: [BatchRow] {
    model.batches.enumerated().map { BatchRow(number: $0 + 1, progress: $1) }
  }

  var body: some View {
    Table(rows) {
      TableColumn("Batch") { row in Text(row.number, format: .number) }
        .width(64)
      TableColumn("Flights") { row in Text(row.progress.batch.recordIDs.count, format: .number) }
        .width(64)
      TableColumn("Status") { row in
        BatchStateText(state: row.progress.state)
          .foregroundStyle(.secondary)
          .help(row.progress.state.title)
          .accessibilityIdentifier("apply.batch.\(row.number - 1)")
      }
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .accessibilityIdentifier("apply.batchTable")
  }
}

/// Where a batch stands, with a spinner while it is being recorded or waits for LogTen.
private struct BatchStateText: View {
  let state: BatchProgress.State

  var body: some View {
    if state.isUnderWay {
      ActivityLabel(state.title)
    } else {
      Text(state.title)
    }
  }
}

/// A batch and its position in delivery order.
private struct BatchRow: Identifiable {
  let number: Int
  let progress: BatchProgress

  var id: String { progress.id }
}

/// What a stop left unapplied, or where to see the batches once they're all done.
private struct ApplyOutcomeNote: View {
  let model: ApplyModel

  var body: some View {
    Group {
      if model.stoppedCount > 0 {
        StoppedNote(count: model.stoppedCount)
          .accessibilityIdentifier("apply.stoppedNote")
      } else if model.step == .finished, model.sendsToLogTen {
        Text("Finished. Applied History lists each batch and can revert it.")
      } else if model.step == .finished {
        Text("Finished. Applied History lists each recorded package.")
      }
    }
    .font(.callout)
    .foregroundStyle(.secondary)
  }
}

/// How many batches a stopped run left unapplied, and that their fixes stay approved.
private struct StoppedNote: View {
  let count: Int

  var body: some View {
    if count == 1 {
      Text("1 batch not applied. Its fixes are still approved; apply them later from Approved.")
    } else {
      Text(
        "\(count, format: .number) batches not applied. Their fixes are still approved; apply them later from Approved."
      )
    }
  }
}

extension BatchProgress.State {
  fileprivate var isUnderWay: Bool {
    self == .recording || self == .waitingForLogTen
  }

  fileprivate var title: String {
    switch self {
      case .pending: String(localized: "Waiting")
      case .stopped: String(localized: "Not applied")
      case .recording: String(localized: "Recording…")
      case .waitingForLogTen: String(localized: "Waiting for LogTen…")
      case .finished(.delivered): String(localized: "Recorded")
      case .finished(let status): status.title
      case .error(let reason): reason
    }
  }
}
