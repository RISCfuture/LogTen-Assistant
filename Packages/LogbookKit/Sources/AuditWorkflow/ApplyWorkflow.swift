import os
import Diagnostics
public import Corrections
public import Foundation
public import LogbookModel

/// What applying the approved findings would do: the proposal, the preflight against a fresh
/// snapshot, and the batches to deliver.
public struct ApplyPlan: Hashable, Sendable {
  /// The longest `logten://` URL a batch is allowed to produce, in characters.
  public static let defaultMaximumURLLength = 8_000

  /// The approved changes, with each record's state when it was approved.
  public var proposal: CorrectionProposal

  /// Which operations are ready and which are excluded, with the manual checklist.
  public var preflight: PreflightResult

  /// The batches of ready changes, pilot batch first.
  public var batches: [CorrectionBatch]

  /// The number of flights the batches change.
  public var flightCount: Int { Set(batches.flatMap(\.recordIDs)).count }

  /**
   Plans the application of approved findings.

   - Parameters:
     - approvals: The approved findings and their chosen options, in order.
     - notes: The reviewer's notes, by finding.
     - audited: The snapshot the findings were computed from.
     - current: A snapshot taken just now, which preflight checks against.
     - installedLogTenBuild: The installed LogTen's `CFBundleVersion`, if known.
     - metadata: The metadata the packages will carry.
     - maximumURLLength: The longest import URL a batch may produce.
   - Throws: `CorrectionError` if nothing is approved or a ready change can't be packaged.
   */
  public init(
    approving approvals: [ApprovedCorrection],
    notes: [FindingID: String] = [:],
    audited: Logbook,
    current: Logbook,
    installedLogTenBuild: String? = nil,
    metadata: ImportPackageMetadata,
    maximumURLLength: Int = defaultMaximumURLLength
  ) throws(CorrectionError) {
    proposal = try CorrectionProposal(approving: approvals, notes: notes, logbook: audited)
    preflight = Preflight.check(
      proposal,
      against: current,
      installedLogTenBuild: installedLogTenBuild
    )
    batches = try CorrectionBatch.plan(
      preflight.readyChanges,
      maximumURLLength: maximumURLLength,
      metadata: metadata
    )
  }
}

/**
 Delivers batches to LogTen through a writer, journals each one, and verifies it.

 A batch a recording writer saved to disk was never sent to LogTen, so it is journaled without
 verification. A sent batch is journaled and saved as soon as LogTen has it, so what reverting it
 needs survives a failed verification or the app quitting, then verified by polling fresh
 snapshots until its changes appear or the verifier gives up.
 */
public struct BatchDelivery: Sendable {
  /// The writer packages go through.
  public var writer: any CorrectionWriter

  /// Waits for and checks each sent batch.
  public var verifier: BatchVerifier

  /// The metadata every package carries.
  public var metadata: ImportPackageMetadata

  /// Creates a delivery.
  public init(
    writer: any CorrectionWriter,
    verifier: BatchVerifier = .init(),
    metadata: ImportPackageMetadata
  ) {
    self.writer = writer
    self.verifier = verifier
    self.metadata = metadata
  }

  /**
   The batch that reverts a journaled batch, checked against a fresh snapshot.

   - Parameters:
     - entryID: The journal entry to revert.
     - journal: The journal.
     - current: A snapshot taken just now.
   - Throws: ``RevertError`` if the entry can't be reverted or a flight changed since.
   */
  public static func revertBatch(
    for entryID: UUID,
    in journal: ApplyJournal,
    current: Logbook
  ) throws(RevertError) -> CorrectionBatch {
    guard let batch = journal.revertBatch(for: entryID) else { throw .notApplied }
    let issues = Preflight.check(batch.changes, against: current)
    let blocked = zip(batch.changes, issues).filter { !$0.1.isEmpty }
    guard blocked.isEmpty else {
      throw .blocked(blocked.map { BlockedChange(change: $0.0, issues: $0.1) })
    }
    return batch
  }

  private static func entry(_ id: UUID, in journal: ApplyJournal) -> ApplyJournalEntry {
    guard let entry = journal.entry(id) else {
      preconditionFailure("The journal lost the entry it just recorded")
    }
    return entry
  }

  /**
   Delivers one batch, journals it, and verifies it if it was sent.

   A sent batch's entry is saved before verification starts and again once it is verified. If
   that first save fails, verification goes ahead and the second save tries again.

   - Parameters:
     - batch: The batch.
     - revertedEntryID: The journal entry the batch reverts, if it is a compensating batch.
     - journal: The journal to record the delivery and verification in. It holds the entry
       even when delivering throws after the writer returned.
     - applied: Batches of this apply already delivered and verified since `before`.
     - before: The snapshot taken before the first batch of this apply.
     - save: Saves the journal where it is kept.
     - snapshot: Takes and reads a fresh snapshot.
   - Returns: The journal entry, with its verification if the batch was sent.
   - Throws: The writer's error if nothing was delivered; ``ApplyError/unverified(_:underlying:)``
     if the batch was sent but verifying it failed; ``ApplyError/journalNotSaved(_:underlying:)``
     if the batch was delivered but the journal couldn't be saved.
   */
  public func deliver(
    _ batch: CorrectionBatch,
    reverting revertedEntryID: UUID? = nil,
    into journal: inout ApplyJournal,
    after applied: [CorrectionBatch] = [],
    before: Logbook,
    saving save: (ApplyJournal) async throws -> Void,
    snapshot: () async throws -> Logbook
  ) async throws -> ApplyJournalEntry {
    let package = try ImportPackage(batch: batch, metadata: metadata)
    let receipt = try await writer.write(package, for: batch)
    LogbookLog.apply.info("Delivered a correction batch to LogTen")
    let entryID = journal.recordDelivery(
      of: batch,
      package: package,
      receipt: receipt,
      reverting: revertedEntryID
    )
    if receipt.recordedFile == nil {
      do {
        try await save(journal)
      } catch {
        LogbookLog.apply.error(
          "Couldn’t save the journal before verifying: \(error.localizedDescription, privacy: .private)"
        )
      }
      do {
        let verification = try await verifier.waitAndVerify(
          batch,
          after: applied,
          before: before,
          snapshot: snapshot
        )
        journal.recordVerification(verification, for: entryID)
      } catch {
        LogbookLog.apply.error(
          "Couldn’t verify a delivered batch: \(error.localizedDescription, privacy: .private)"
        )
        try await commit(journal, entryID: entryID, with: save)
        throw ApplyError.unverified(Self.entry(entryID, in: journal), underlying: error)
      }
    }
    try await commit(journal, entryID: entryID, with: save)
    return Self.entry(entryID, in: journal)
  }

  /// Saves the journal after a delivery, reporting a failure as the delivered entry's.
  private func commit(
    _ journal: ApplyJournal,
    entryID: UUID,
    with save: (ApplyJournal) async throws -> Void
  ) async throws(ApplyError) {
    do {
      try await save(journal)
    } catch {
      LogbookLog.apply.error(
        "Couldn’t save the journal after delivery: \(error.localizedDescription, privacy: .private)"
      )
      throw .journalNotSaved(Self.entry(entryID, in: journal), underlying: error)
    }
  }
}

/**
 Applies batches to a logbook one at a time, and reverts them, journaling each delivery.

 Every delivery goes through ``BatchDelivery``, so a batch's entry is saved before it is
 verified. Applying stops at the first batch that the logbook no longer fits, that can't be
 delivered, verified or journaled, or that fails verification.
 */
public struct ApplyRunner {
  /// Delivers, journals and verifies each batch.
  public var delivery: BatchDelivery

  /// Takes and reads a fresh snapshot of the logbook.
  public var snapshot: () async throws -> Logbook

  /// Saves the journal where it is kept.
  public var saveJournal: (ApplyJournal) async throws -> Void

  /**
   Creates a runner.

   - Parameters:
     - delivery: Delivers, journals and verifies each batch.
     - snapshot: Takes and reads a fresh snapshot of the logbook.
     - saveJournal: Saves the journal where it is kept.
   */
  public init(
    delivery: BatchDelivery,
    snapshot: @escaping () async throws -> Logbook,
    saveJournal: @escaping (ApplyJournal) async throws -> Void
  ) {
    self.delivery = delivery
    self.snapshot = snapshot
    self.saveJournal = saveJournal
  }

  /// Checks a batch against a fresh snapshot, so a flight changed since planning isn't
  /// overwritten.
  private static func check(_ batch: CorrectionBatch, fits current: Logbook)
    throws(ApplyError)
  {
    let issues = Preflight.check(batch.changes, against: current).flatMap(\.self)
    guard issues.isEmpty else { throw .logbookChanged(issues) }
  }

  /**
   Delivers batches in order, each after checking it against a fresh snapshot.

   - Parameters:
     - batches: The batches, pilot batch first.
     - journal: The journal to record the deliveries in.
     - isCancelled: Whether the user asked to stop, checked before each batch.
     - report: Called with a batch's index as it starts and as it ends. Batches never reported
       weren't started.
   */
  public func apply(
    _ batches: [CorrectionBatch],
    into journal: inout ApplyJournal,
    isCancelled: () -> Bool = { false },
    report: (Int, BatchEvent) -> Void
  ) async {
    var applied = [CorrectionBatch]()
    var baseline: Logbook?
    for (index, batch) in batches.enumerated() {
      guard !isCancelled() else { return }
      report(index, .started)
      do {
        let current = try await snapshot()
        try Self.check(batch, fits: current)
        let before = baseline ?? current
        baseline = before
        let entry = try await delivery.deliver(
          batch,
          into: &journal,
          after: applied,
          before: before,
          saving: saveJournal,
          snapshot: snapshot
        )
        report(index, .finished(entry))
        guard entry.status != .failed else { return }
        applied.append(batch)
      } catch {
        LogbookLog.apply.error(
          "Batch \(index, privacy: .public) failed: \(error.localizedDescription, privacy: .private)"
        )
        report(index, .failed(error))
        return
      }
    }
  }

  /**
   Reverts a journaled batch by delivering its compensating batch, after checking it against a
   fresh snapshot.

   - Parameters:
     - entryID: The entry to revert.
     - journal: The journal holding the entry, which records the compensating batch.
     - backUp: Backs the logbook up before the compensating batch is delivered, if it needs to
       be; the backup is saved in the journal.
   - Returns: The compensating batch's entry.
   - Throws: ``RevertError`` if the entry can't be reverted, or what delivering throws.
   */
  public func revert(
    _ entryID: UUID,
    in journal: inout ApplyJournal,
    backingUp backUp: (() async throws -> BackupManifest)? = nil
  ) async throws -> ApplyJournalEntry {
    let current = try await snapshot()
    let batch = try BatchDelivery.revertBatch(for: entryID, in: journal, current: current)
    if let backUp {
      journal.backup = try await backUp()
      try await saveJournal(journal)
    }
    return try await delivery.deliver(
      batch,
      reverting: entryID,
      into: &journal,
      before: current,
      saving: saveJournal,
      snapshot: snapshot
    )
  }
}

/// What happened to one batch while ``ApplyRunner`` applied it.
public enum BatchEvent {
  /// The batch is being checked, delivered and, if it is sent to LogTen, verified.
  case started
  /// The batch was delivered and journaled, and verified if it was sent.
  case finished(ApplyJournalEntry)
  /// The batch couldn't be delivered, verified or journaled. An ``ApplyError`` carries the
  /// entry of a batch that was delivered.
  case failed(any Error)
}

/// Why applying a batch stopped short.
public enum ApplyError: Error {
  /// The logbook changed since the plan was made, so the batch wasn't delivered.
  case logbookChanged([PreflightIssue])
  /// LogTen received the batch, but verifying it failed. Its journal entry awaits
  /// verification.
  case unverified(ApplyJournalEntry, underlying: any Error)
  /// The batch was delivered, but the journal recording it couldn't be saved.
  case journalNotSaved(ApplyJournalEntry, underlying: any Error)

  /// The journal entry of the delivered batch, if it was delivered.
  public var entry: ApplyJournalEntry? {
    switch self {
      case .logbookChanged: nil
      case .unverified(let entry, _), .journalNotSaved(let entry, _): entry
    }
  }
}

extension ApplyError: LocalizedError {
  public var errorDescription: String? {
    switch self {
      case .logbookChanged:
        String(localized: "The batch wasn’t applied.", bundle: .module)
      case .unverified:
        String(
          localized: "LogTen received the batch, but it couldn’t be verified.",
          bundle: .module
        )
      case .journalNotSaved:
        String(
          localized: "The batch was delivered, but Applied History couldn’t be saved.",
          bundle: .module
        )
    }
  }

  public var failureReason: String? {
    switch self {
      case .logbookChanged(let issues):
        String(
          localized:
            "The logbook changed since the plan was made. \(Set(issues.map(\.explanation)).sorted().joined(separator: " "))",
          bundle: .module
        )
      case .unverified(_, let underlying):
        String(
          localized:
            "\(underlying.localizedDescription) Applied History keeps the batch and what reverting it needs; choose Verify Again there once LogTen shows the change.",
          bundle: .module
        )
      case .journalNotSaved(_, let underlying):
        String(
          localized:
            "\(underlying.localizedDescription) Applied History shows the batch until this window closes.",
          bundle: .module
        )
    }
  }
}

/// A compensating change that can't be applied as it stands.
public struct BlockedChange: Hashable, Sendable {
  /// The change.
  public var change: FieldChange

  /// Why it can't be applied.
  public var issues: [PreflightIssue]
}

/// Why a batch can't be reverted.
public enum RevertError: Error, Hashable, Sendable {
  /// The batch isn't applied and in effect.
  case notApplied
  /// Some flights changed since the batch was applied.
  case blocked([BlockedChange])
}

extension RevertError: LocalizedError {
  public var errorDescription: String? {
    String(localized: "The batch can’t be reverted.", bundle: .module)
  }

  public var failureReason: String? {
    switch self {
      case .notApplied:
        String(
          localized: "The batch isn’t applied, or another batch already reverted it.",
          bundle: .module
        )
      case .blocked(let changes):
        changes.flatMap(\.issues).map(\.explanation).uniqued().joined(separator: " ")
    }
  }

  public var recoverySuggestion: String? {
    switch self {
      case .notApplied: nil
      case .blocked:
        String(localized: "Restore the affected entries by hand in LogTen.", bundle: .module)
    }
  }
}

extension Array where Element: Hashable {
  fileprivate func uniqued() -> Self {
    var seen = Set<Element>()
    return filter { seen.insert($0).inserted }
  }
}
