#if DEBUG
  import Corrections
  import Foundation
  import LogbookModel

  /**
   A stand-in for LogTen that UI tests apply fixes to, selected by the `-UITestWriter` launch
   argument.

   It holds the sample logbook and makes each delivered batch's changes in it, as LogTen does
   once the user confirms an import. Snapshots of the sample logbook then show the changes, so
   the app verifies and reverts batches against it without touching a real logbook.
   */
  actor FakeLogTen {
    private static let argumentName = "UITestWriter"
    private static let lossyRemarks = "Rewritten by the fake LogTen."

    /// The stand-in this launch applies fixes to, or `nil` if the launch didn't ask for one.
    static let launched: FakeLogTen? = {
      guard let name = UserDefaults.standard.string(forKey: argumentName),
        let behavior = Behavior(rawValue: name),
        let sample = SampleLogbook(named: SampleLogbook.standardName)
      else { return nil }
      return FakeLogTen(logbook: sample.logbook, behavior: behavior)
    }()

    /// The logbook as it stands after the batches delivered so far.
    private(set) var logbook: Logbook

    private let behavior: Behavior

    /// A writer that delivers packages by making their changes in this stand-in.
    nonisolated var writer: some CorrectionWriter { Writer(logTen: self) }

    private init(logbook: Logbook, behavior: Behavior) {
      self.logbook = logbook
      self.behavior = behavior
    }

    fileprivate func importBatch(_ batch: CorrectionBatch) {
      for change in batch.changes {
        guard let index = logbook.flights.firstIndex(where: { $0.id == change.recordID })
        else { continue }
        logbook.flights[index][field: change.field] = change.new
      }
      if behavior == .lossy { rewriteRemarks(ofFlightIn: batch) }
    }

    private func rewriteRemarks(ofFlightIn batch: CorrectionBatch) {
      guard let recordID = batch.changes.first?.recordID,
        let index = logbook.flights.firstIndex(where: { $0.id == recordID })
      else { return }
      logbook.flights[index][field: .flightRemarks] = .text(Self.lossyRemarks)
    }

    /// How the stand-in imports a batch.
    enum Behavior: String {
      /// It makes exactly the batch's changes.
      case exact = "logten"

      /// It also rewrites the remarks of the batch's first flight, so verification fails.
      case lossy = "logten-lossy"
    }

    nonisolated fileprivate struct Writer: CorrectionWriter {
      let logTen: FakeLogTen

      func write(_: ImportPackage, for batch: CorrectionBatch) async throws -> WriteReceipt {
        await logTen.importBatch(batch)
        return WriteReceipt(batchID: batch.id, deliveredAt: .now)
      }
    }
  }
#endif
