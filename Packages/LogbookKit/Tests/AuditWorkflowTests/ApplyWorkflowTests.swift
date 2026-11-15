import AuditWorkflow
import Corrections
import Foundation
import LogbookModel
import LogbookTestSupport
import Synchronization
import Testing
import Workspace

@Suite
struct `Apply workflow` {
  private static let metadata = ImportPackageMetadata(version: "1.0")
  private static let arrival = utc("2026-10-12T15:25:00Z")
  private static let verifier = BatchVerifier(
    timeout: .milliseconds(200),
    pollInterval: .milliseconds(10)
  )

  private static func lateArrival(on flight: Flight) -> ApprovedCorrection {
    let option = CorrectionOption(
      title: "Use FlySto’s Time",
      changes: [
        FieldChange(
          flightKey: flight.flightKey,
          recordID: flight.id,
          field: .flightActualArrivalTime,
          old: flight[field: .flightActualArrivalTime],
          new: .date(arrival)
        )
      ]
    )
    let finding = Finding(
      rule: "telemetry_time",
      recordIDs: [flight.id],
      message: "In differs.",
      evidence: ["flight": .string(flight.id.rawValue)],
      corrections: [option]
    )
    return ApprovedCorrection(finding: finding, option: option)
  }

  /// The batch that moves a flight's in time to ``arrival``.
  private static func lateArrivalBatch(on flight: Flight) -> CorrectionBatch {
    CorrectionBatch(changes: lateArrival(on: flight).option.changes)
  }

  private static func delivery(through writer: any CorrectionWriter) -> BatchDelivery {
    BatchDelivery(writer: writer, verifier: verifier, metadata: metadata)
  }

  private static func runner(
    through writer: any CorrectionWriter,
    savingTo store: JournalStore,
    snapshot: @escaping () async throws -> Logbook
  ) -> ApplyRunner {
    ApplyRunner(delivery: delivery(through: writer), snapshot: snapshot, saveJournal: store.save)
  }

  /// A journal holding sent batches that were never verified.
  private static func unverifiedJournal(of batches: [CorrectionBatch]) throws -> ApplyJournal {
    var journal = ApplyJournal(storeUUID: UUID())
    for batch in batches {
      journal.recordDelivery(
        of: batch,
        package: try ImportPackage(batch: batch, metadata: metadata),
        receipt: WriteReceipt(batchID: batch.id, deliveredAt: .now)
      )
    }
    return journal
  }

  @Test
  func `sends ready flights in a pilot batch and lists the rest for manual editing`() throws {
    let flights = [flight("A"), flight("B"), flight("C", isLocked: true)]
    let book = logbook(flights)
    let flightsByID = Dictionary(uniqueKeysWithValues: flights.map { ($0.id, $0) })
    let approvals = flights.map(Self.lateArrival).map { approval in
      ApprovedCorrection(
        finding: approval.finding.markingCorrectionRestriction(on: flightsByID),
        option: approval.option
      )
    }

    let plan = try ApplyPlan(
      approving: approvals,
      audited: book,
      current: book,
      metadata: Self.metadata
    )

    #expect(plan.batches.map(\.recordIDs) == [["A"], ["B"]])
    #expect(plan.preflight.excluded.map(\.operation.recordIDs) == [["C"]])
    #expect(plan.preflight.checklist.items.map(\.change.recordID) == ["C"])
    #expect(approvals[2].finding.correctionRestriction == .locked)
    #expect(plan.preflight.excluded.map(\.issues) == [[.locked("C")]])
    #expect(plan.flightCount == 2)
  }

  @Test
  func `journals a recorded batch without verifying it`() async throws {
    let directory = try TemporaryDirectory()
    let book = logbook([flight("A")])
    let plan = try ApplyPlan(
      approving: [Self.lateArrival(on: book.flights[0])],
      audited: book,
      current: book,
      metadata: Self.metadata
    )
    let store = JournalStore()
    var journal = ApplyJournal(storeUUID: book.identity.storeUUID)

    let entry = try await Self.delivery(through: RecordingWriter(directory: directory.url))
      .deliver(plan.batches[0], into: &journal, before: book, saving: store.save) {
        Issue.record("A recorded batch was verified"); return book
      }

    #expect(entry.status == .delivered)
    #expect(!entry.isAwaitingVerification)
    #expect(entry.receipt.recordedFile?.lastPathComponent == "\(plan.batches[0].id).json")
    #expect(journal.appliedBatches.isEmpty)
    #expect(store.saved == [journal])
  }

  @Test
  func `saves a sent batch’s entry before verifying it`() async throws {
    let book = logbook([flight("A")])
    let logTen = LogTenStandIn(book)
    let store = JournalStore()
    var journal = ApplyJournal(storeUUID: book.identity.storeUUID)
    var savedWhenVerifying: ApplyJournal?

    let entry = try await Self.delivery(through: logTen).deliver(
      Self.lateArrivalBatch(on: book.flights[0]),
      into: &journal,
      before: book,
      saving: store.save
    ) {
      if savedWhenVerifying == nil { savedWhenVerifying = store.saved.last }
      return logTen.logbook
    }

    #expect(savedWhenVerifying?.unverifiedEntries.map(\.id) == [entry.id])
    #expect(entry.status == .verified)
    #expect(store.saved.last == journal)
  }

  @Test
  func `keeps a sent batch’s entry when verifying it fails, and verifies it again later`()
    async throws
  {
    let book = logbook([flight("A")])
    let batch = Self.lateArrivalBatch(on: book.flights[0])
    let logTen = LogTenStandIn(book)
    let store = JournalStore()
    var journal = ApplyJournal(storeUUID: book.identity.storeUUID)

    var thrown: (any Error)?
    do {
      _ = try await Self.delivery(through: logTen).deliver(
        batch,
        into: &journal,
        before: book,
        saving: store.save
      ) { throw CocoaError(.fileReadCorruptFile) }
    } catch {
      thrown = error
    }
    let error = try #require(thrown as? ApplyError)
    guard case .unverified(let entry, _) = error else {
      Issue.record("Expected an unverified batch, got \(error)")
      return
    }

    #expect(store.saved.last?.unverifiedEntries.map(\.id) == [entry.id])
    #expect(journal.revertBatch(for: entry.id) == nil)

    journal.reverify(entry.id, in: logTen.logbook)
    #expect(journal.entry(entry.id)?.status == .verified)
    #expect(journal.revertBatch(for: entry.id) == batch.compensating)
  }

  @Test
  func `verifies on reopening only the sent batches whose changes arrived`() throws {
    let book = logbook([flight("A"), flight("B")])
    let arrived = Self.lateArrivalBatch(on: book.flights[0])
    let declined = Self.lateArrivalBatch(on: book.flights[1])
    var journal = try Self.unverifiedJournal(of: [arrived, declined])
    let current = book.applying([arrived])

    let verifiedAny = journal.verifyArrivedEntries(in: current)

    #expect(verifiedAny)
    #expect(journal.entries.map(\.status) == [.verified, .delivered])
    #expect(journal.unverifiedEntries.map(\.batch) == [declined])

    let declinedID = journal.entries[1].id
    #expect(journal.reverify(declinedID, in: current) == nil)
    #expect(journal.entry(declinedID)?.status == .delivered)
  }

  @Test
  func `applies batches in order until the user stops`() async throws {
    let directory = try TemporaryDirectory()
    let book = logbook([flight("A"), flight("B")])
    let batches = book.flights.map(Self.lateArrivalBatch)
    let store = JournalStore()
    let runner = Self.runner(through: RecordingWriter(directory: directory.url), savingTo: store) {
      book
    }
    var journal = ApplyJournal(storeUUID: book.identity.storeUUID)
    var events = [String]()

    await runner.apply(
      batches,
      into: &journal,
      isCancelled: { events.contains("0 delivered") },
      report: { events.append("\($0) \($1.label)") }
    )

    #expect(events == ["0 started", "0 delivered"])
    #expect(journal.entries.map(\.batch) == [batches[0]])
    #expect(store.saved.last == journal)
  }

  @Test
  func `stops before a batch whose flight changed since planning`() async throws {
    let directory = try TemporaryDirectory()
    let book = logbook([flight("A")])
    let edited = logbook([flight("A", in: "2026-10-12T16:00:00Z")])
    let writer = RecordingWriter(directory: directory.url)
    let runner = Self.runner(through: writer, savingTo: JournalStore()) { edited }
    var journal = ApplyJournal(storeUUID: book.identity.storeUUID)
    var events = [String]()

    await runner.apply(book.flights.map(Self.lateArrivalBatch), into: &journal) {
      events.append("\($0) \($1.label)")
    }

    #expect(events == ["0 started", "0 failed: logbook changed"])
    #expect(journal.entries.isEmpty)
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.url.path).isEmpty)
  }

  @Test
  func `stops after a batch LogTen didn’t import`() async throws {
    let book = logbook([flight("A"), flight("B")])
    let logTen = LogTenStandIn(book, imports: false)
    let runner = Self.runner(through: logTen, savingTo: JournalStore()) { logTen.logbook }
    var journal = ApplyJournal(storeUUID: book.identity.storeUUID)
    var events = [String]()

    await runner.apply(book.flights.map(Self.lateArrivalBatch), into: &journal) {
      events.append("\($0) \($1.label)")
    }

    #expect(events == ["0 started", "0 failed"])
    #expect(journal.entries.map(\.status) == [.failed])
  }

  @Test
  func `reverts a sent batch with its old values after backing up`() async throws {
    let book = logbook([flight("A")])
    let logTen = LogTenStandIn(book)
    let store = JournalStore()
    let backup = BackupManifest(
      createdAt: .now,
      directory: URL(filePath: "/backups"),
      folderName: "Backup",
      files: []
    )
    let runner = Self.runner(through: logTen, savingTo: store) { logTen.logbook }
    var journal = ApplyJournal(storeUUID: book.identity.storeUUID)
    await runner.apply([Self.lateArrivalBatch(on: book.flights[0])], into: &journal) { _, _ in }
    let appliedID = try #require(journal.entries.first?.id)

    let revert = try await runner.revert(appliedID, in: &journal) { backup }

    #expect(revert.status == .verified)
    #expect(revert.revertedEntryID == appliedID)
    #expect(logTen.logbook == book)
    #expect(journal.appliedBatches.isEmpty)
    #expect(store.saved.last?.backup == backup)
    #expect(store.saved.last == journal)
  }

  @Test
  func `refuses to revert a batch whose flight changed since`() throws {
    let book = logbook([flight("A")])
    let batch = Self.lateArrivalBatch(on: book.flights[0])
    var journal = ApplyJournal(storeUUID: book.identity.storeUUID)
    let id = journal.recordDelivery(
      of: batch,
      package: try ImportPackage(batch: batch, metadata: Self.metadata),
      receipt: WriteReceipt(batchID: batch.id, deliveredAt: .now)
    )
    journal.recordVerification(
      BatchVerifier.verify(batch, before: book, current: book.applying([batch])),
      for: id
    )
    let edited = logbook([flight("A", in: "2026-10-12T16:00:00Z")])

    #expect {
      try BatchDelivery.revertBatch(for: id, in: journal, current: edited)
    } throws: { error in
      guard case .blocked(let changes) = error as? RevertError else { return false }
      return changes.map(\.change.recordID) == ["A"]
    }
  }

  @Test
  func `refuses to record in a saved journal that couldn’t be read`() async throws {
    let directory = try TemporaryDirectory()
    let workspace = try Workspace(directory: directory.url)
    let storeUUID = UUID()

    let absent = await SavedJournal.load(from: workspace)
    #expect(try absent.recordable(storeUUID: storeUUID) == ApplyJournal(storeUUID: storeUUID))

    try await workspace.save(UnreadableJournal())
    let unreadable = await SavedJournal.load(from: workspace)
    #expect(unreadable.journal == nil)
    #expect(throws: JournalUnreadableError.self) {
      try unreadable.recordable(storeUUID: storeUUID)
    }
  }
}

/**
 A stand-in for LogTen: each package sent to it is imported into its logbook, as the user
 confirming the import would, unless it declines every import.
 */
private final class LogTenStandIn: CorrectionWriter {
  private let state: Mutex<Logbook>
  private let imports: Bool

  /// The logbook as it is now.
  var logbook: Logbook { state.withLock { $0 } }

  init(_ logbook: Logbook, imports: Bool = true) {
    state = Mutex(logbook)
    self.imports = imports
  }

  func write(_: ImportPackage, for batch: CorrectionBatch) -> WriteReceipt {
    if imports { state.withLock { $0 = $0.applying([batch]) } }
    return WriteReceipt(batchID: batch.id, deliveredAt: .now)
  }
}

/// Every journal a test saved, in order.
private final class JournalStore {
  private(set) var saved = [ApplyJournal]()

  func save(_ journal: ApplyJournal) {
    saved.append(journal)
  }
}

/// A document stored where the apply journal is, which doesn't decode as one.
private struct UnreadableJournal: WorkspaceDocument {
  static let collection = JournalDocument.collection

  var documentID = "journal"
}

extension Logbook {
  /// The logbook with every change of some batches made, as LogTen would make them.
  fileprivate func applying(_ batches: [CorrectionBatch]) -> Self {
    var updated = self
    for change in batches.flatMap(\.changes) {
      guard let index = updated.flights.firstIndex(where: { $0.id == change.recordID }) else {
        continue
      }
      updated.flights[index][field: change.field] = change.new
    }
    return updated
  }
}

extension BatchEvent {
  /// The event's kind, with what stopped a batch the logbook no longer fits.
  fileprivate var label: String {
    switch self {
      case .started: "started"
      case .finished(let entry) where entry.status == .failed: "failed"
      case .finished: "delivered"
      case .failed(ApplyError.logbookChanged): "failed: logbook changed"
      case .failed(let error): "failed: \(error)"
    }
  }
}
