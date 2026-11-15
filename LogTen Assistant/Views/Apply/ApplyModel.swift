import os
import Diagnostics
import AuditWorkflow
import Corrections
import Foundation
import LogbookModel
import Observation
import Review
import Workspace

/**
 Drives the Apply sheet: plans the approved fixes against a fresh snapshot, backs the logbook up,
 then delivers the pilot batch and the rest one at a time, verifying each. Last, it lists what to
 fix by hand in LogTen and checks, by auditing again, which of those the user's edits cleared.

 Applying can't start until the logbook is backed up, by the app's copy, the user's own backup
 in LogTen, or both. Cancelling stops before the next batch; a batch already handed to LogTen is still
 verified.
 */
@Observable
final class ApplyModel {
  /// Where applying stands.
  private(set) var step = Step.preparing

  /// The plan, once prepared.
  private(set) var plan: ApplyPlan?

  /// The backup, once made.
  private(set) var backup: BackupManifest?

  /// Whether the backup is being made.
  private(set) var isBackingUp = false

  /// How much of taking the fresh snapshot is done, from 0 to 1, while preparing.
  private(set) var preparationFraction: Double?

  /// How much of the backup is done, from 0 to 1, while it is being made.
  private(set) var backupFraction: Double?

  /// Whether the user confirms they made a backup in LogTen.
  var confirmsLogTenBackup = false

  /// Each batch's state, in delivery order.
  private(set) var batches = [BatchProgress]()

  /// Whether the user asked to stop after the batch under way.
  private(set) var isCancelled = false

  /// Whether packages go to LogTen rather than to disk.
  private(set) var sendsToLogTen = false

  /// When the planned fixes recorded by an earlier apply were recorded, by finding, as of
  /// preparing.
  private(set) var recordedBefore = [FindingID: Date]()

  /// What to fix by hand in LogTen, once prepared.
  private(set) var handFixes: HandFixList?

  /// The hand fixes the last Check Again found cleared, or `nil` before checking.
  private(set) var cleared: Set<FindingID>?

  /// Whether Check Again is auditing the logbook.
  private(set) var isChecking = false

  @ObservationIgnored private let session: LogbookSession
  @ObservationIgnored private let overlay = LogTenEditOverlay()
  @ObservationIgnored private var writer: (any CorrectionWriter)?

  /// Whether the plan has any batch to deliver.
  var hasBatches: Bool { !(plan?.batches.isEmpty ?? true) }

  /// Whether there is anything to fix by hand in LogTen.
  var hasHandFixes: Bool { handFixes?.items.isEmpty == false }

  /// The sheet's steps: reviewing, backing up and applying the fixes LogTen can import, then
  /// fixing the rest by hand.
  var pages: [ApplyWizardPage] {
    let applying: [ApplyWizardPage] = hasBatches ? [.review, .backUp, .apply] : []
    return applying + (hasHandFixes || !hasBatches ? [.fixInLogTen] : [])
  }

  /// Whether at least one backup is done: the app's copy or the user's own in LogTen.
  var hasBackup: Bool { backup != nil || confirmsLogTenBackup }

  /// Whether both backups are done: the app's copy and the user's own in LogTen.
  var hasBothBackups: Bool { backup != nil && confirmsLogTenBackup }

  /// How many approved fixes the plan covers.
  var fixCount: Int { plan?.proposal.operations.count ?? 0 }

  /// Whether the Apply button is enabled.
  var canApply: Bool { hasBatches && hasBackup && step == .ready }

  /// How many batches have been delivered.
  var deliveredCount: Int { batches.count { $0.entry != nil } }

  /// How many batches were left undelivered.
  var stoppedCount: Int { batches.count { $0.state == .stopped } }

  /// The journal entry of the last batch delivered, if any was.
  var lastDeliveredEntryID: ApplyJournalEntry.ID? { batches.last { $0.entry != nil }?.entry?.id }

  /// The user's notes, by finding.
  private var notes: [FindingID: String] {
    session.reviewBook.records.compactMapValues { $0.note.isEmpty ? nil : $0.note }
  }

  /// Creates the model for a session's approved findings.
  init(session: LogbookSession) {
    self.session = session
  }

  /**
   Takes a fresh snapshot and plans the approved fixes against it, unless the apply journal
   couldn't be read, and lists what to fix by hand. With no approved fixes, it only makes the
   list.
   */
  func prepare() async {
    step = .preparing
    preparationFraction = nil
    guard session.logbook != nil, session.workspace != nil else { return }
    guard !session.approvedCorrections.isEmpty else {
      listHandFixes()
      step = .ready
      return
    }
    if let error = session.savedJournal.error {
      step = .failed(error.userMessage)
      return
    }
    do {
      plan(against: try await session.freshLogbook { [self] in preparationFraction = $0 })
    } catch {
      step = .failed(error.userMessage)
    }
  }

  /// Plans the approved fixes against the logbook as it is now, and lists what to fix by hand.
  func plan(against current: Logbook) {
    guard let audited = session.logbook else { return }
    plan(session.approvedCorrections, notes: notes, audited: audited, current: current)
  }

  /// Lists the findings marked to fix in LogTen, then the approved fixes LogTen can't import.
  private func listHandFixes() {
    guard let logbook = session.logbook else { return }
    let excluded = Set(plan?.preflight.excluded.map(\.operation.findingID) ?? [])
    let unimportable = session.approvedCorrections.map(\.finding).filter {
      excluded.contains($0.id)
    }
    let toFix = session.findingsToFixInLogTen
    handFixes = HandFixList(
      findings: toFix + unimportable,
      notes: notes,
      checklist: plan?.preflight.checklist ?? ManualChecklist(items: []),
      recommendations: Dictionary(
        uniqueKeysWithValues: toFix.map { ($0.id, session.shownChanges(of: $0)) }
      ),
      logbook: logbook
    )
    cleared = nil
  }

  /// Shows an entry in LogTen and opens a panel over LogTen listing what to change in it.
  func editInLogTen(_ recordID: RecordID) async -> LogTenFlightRevealer.Outcome? {
    guard let flight = session.flight(recordID),
      let entry = handFixes?.entries.first(where: { $0.id == recordID })
    else { return nil }
    let outcome = await LogTenFlightRevealer.reveal(
      flight,
      among: session.logbook?.flights ?? [],
      timeZone: session.settings.pilot.homeTimeZone
    )
    if outcome != .logTenMissing {
      overlay.show(
        title: String(localized: "Edit in LogTen"),
        content: LogTenEditOverlayContent(
          heading: LogbookLabels(session: session).flight(recordID) ?? "",
          entry: entry,
          customFields: session.logbook?.customFields ?? []
        )
      )
    }
    return outcome
  }

  /// Closes the panel over LogTen, if it is open.
  func closeOverlay() {
    overlay.close()
  }

  /// Audits the logbook again and notes which hand fixes it no longer reports.
  func checkAgain() async {
    guard let handFixes else { return }
    isChecking = true
    defer { isChecking = false }
    await session.runAudit()
    cleared = handFixes.cleared(by: session.auditRun?.findings ?? [])
  }

  /**
   Plans fixes against the logbook as it is now.

   - Parameters:
     - approvals: The approved fixes, in order.
     - notes: The reviewer's notes, by finding.
     - audited: The snapshot the fixes were found in.
     - current: A snapshot taken just now.
     - maximumURLLength: The longest import URL a batch may produce.
   */
  func plan(
    _ approvals: [ApprovedCorrection],
    notes: [FindingID: String] = [:],
    audited: Logbook,
    current: Logbook,
    maximumURLLength: Int = ApplyPlan.defaultMaximumURLLength
  ) {
    guard let workspace = session.workspace else { return }
    do {
      let plan = try ApplyPlan(
        approving: approvals,
        notes: notes,
        audited: audited,
        current: current,
        installedLogTenBuild: LogTenVersion.installedBuild(),
        metadata: .app,
        maximumURLLength: maximumURLLength
      )
      self.plan = plan
      listHandFixes()
      recordedBefore = session.recordedFixDates
      batches = plan.batches.map { BatchProgress(batch: $0) }
      let chosen = WriterPolicy.writer(for: workspace, isFixture: session.isFixture)
      writer = chosen.writer
      sendsToLogTen = chosen.sendsToLogTen
      step = .ready
    } catch {
      LogbookLog.apply.error("Couldn’t plan the fixes: \(error.userMessage, privacy: .private)")
      step = .failed(error.userMessage)
    }
  }

  /// Backs the logbook up into its workspace.
  func backUp() async {
    guard let workspace = session.workspace else { return }
    isBackingUp = true
    backupFraction = nil
    defer { isBackingUp = false }
    do {
      var journal = try session.recordableJournal()
      backup = try await withFractionReports(
        deliveredTo: { [self] in backupFraction = $0 },
        body: {
          try await LogbookBackupTask(reference: session.reference, workspace: workspace)
            .run(progress: $0)
        }
      )
      journal.backup = backup
      try await session.saveJournal(journal)
    } catch {
      LogbookLog.apply.error(
        "Couldn’t back up before applying: \(error.userMessage, privacy: .private)"
      )
      session.actionError = error
    }
  }

  /// Delivers the batches in order, stopping early if cancelled or a batch fails verification.
  /// Batches not reached are marked stopped.
  func apply() async {
    guard canApply else { return }
    LogbookLog.apply.info("Applying \(self.batches.count, privacy: .public) batches")
    step = .applying
    session.isApplying = true
    await deliverBatches()
    markUndeliveredBatchesStopped()
    session.isApplying = false
    step = .finished
    LogbookLog.apply.info(
      "Apply finished: \(self.deliveredCount, privacy: .public) delivered, \(self.stoppedCount, privacy: .public) stopped"
    )
    await session.runAudit()
  }

  /// Delivers the batches through the session's apply runner. The session keeps the journal
  /// even if saving it failed, so Applied History shows every batch delivered.
  private func deliverBatches() async {
    guard let writer, !batches.isEmpty else { return }
    var journal: ApplyJournal
    do {
      journal = try session.recordableJournal()
    } catch {
      LogbookLog.apply.error(
        "Couldn’t read the journal before delivering: \(error.userMessage, privacy: .private)"
      )
      batches[0].state = .error(error.userMessage)
      return
    }
    await session.applyRunner(writer: writer).apply(
      batches.map(\.batch),
      into: &journal,
      isCancelled: { [self] in isCancelled },
      report: { [self] index, event in record(event, forBatchAt: index) }
    )
    session.journal = journal
  }

  private func record(_ event: BatchEvent, forBatchAt index: Int) {
    switch event {
      case .started:
        batches[index].state = sendsToLogTen ? .waitingForLogTen : .recording
      case .finished(let entry):
        batches[index].entry = entry
        batches[index].state = .finished(entry.status)
      case .failed(let error):
        batches[index].entry = (error as? ApplyError)?.entry
        batches[index].state = .error(error.userMessage)
    }
  }

  /// Marks the batches never started as stopped. Their fixes stay approved, so they can be applied
  /// later.
  private func markUndeliveredBatchesStopped() {
    for index in batches.indices where batches[index].state == .pending {
      batches[index].state = .stopped
    }
  }

  /// Stops applying after the batch under way.
  func cancel() { isCancelled = true }

  /// Moves to a step without doing its work, so a preview can show the sheet at that step.
  func showForPreview(_ step: Step) { self.step = step }

  /// Shows the first batch delivered and the second under way, partway through applying.
  func showApplyingForPreview() {
    for index in batches.indices {
      batches[index].state =
        switch index {
          case 0: .finished(sendsToLogTen ? .verified : .delivered)
          case 1: sendsToLogTen ? .waitingForLogTen : .recording
          default: .pending
        }
    }
    step = .applying
  }

  /// Shows the first batch recorded and the rest not applied, as after stopping early.
  func showStoppedForPreview() {
    for index in batches.indices {
      batches[index].state = index == 0 ? .finished(.delivered) : .stopped
    }
    step = .finished
  }

  /// Where applying stands.
  enum Step: Equatable {
    /// The fresh snapshot is being taken and the plan made.
    case preparing
    /// The plan is ready for review and backup.
    case ready
    /// Batches are being delivered.
    case applying
    /// Every batch was delivered, or applying stopped.
    case finished
    /// Planning failed.
    case failed(String)
  }
}

/// One batch's progress through the Apply sheet.
struct BatchProgress: Identifiable {
  /// The batch.
  let batch: CorrectionBatch

  /// Where the batch stands.
  var state = State.pending

  /// The batch's journal entry, once delivered.
  var entry: ApplyJournalEntry?

  var id: String { batch.id }

  /// Where a batch stands.
  enum State: Equatable {
    /// Not delivered yet.
    case pending
    /// Not delivered because applying stopped first; its fixes stay approved.
    case stopped
    /// Being saved to disk.
    case recording
    /// Handed to LogTen; waiting for the user to confirm the import and for the change to show.
    case waitingForLogTen
    /// Delivered, with its journal status.
    case finished(ApplyJournalEntry.Status)
    /// Delivery failed.
    case error(String)
  }
}

extension LogbookSession {
  /// Whether packages go to LogTen rather than to disk.
  var sendsToLogTen: Bool {
    guard let workspace else { return false }
    return WriterPolicy.writer(for: workspace, isFixture: isFixture).sendsToLogTen
  }

  /// Shows the apply journal and saves it to the workspace. If saving fails, the journal stays
  /// shown and kept until a later save succeeds.
  func saveJournal(_ journal: ApplyJournal) async throws {
    self.journal = journal
    hasUnsavedJournal = true
    try await workspace?.save(JournalDocument(journal: journal))
    hasUnsavedJournal = false
  }

  /**
   The journal to record a delivery or a backup in: the saved one, or a new one if none is
   saved yet.

   - Throws: ``JournalUnreadableError`` if the saved journal couldn't be read, since a new one
     would be saved over it.
   */
  func recordableJournal() throws -> ApplyJournal {
    try savedJournal.recordable(storeUUID: logbook?.identity.storeUUID ?? UUID())
  }

  /// Applies and reverts batches through a writer, against fresh snapshots of the logbook,
  /// saving the journal to the workspace.
  func applyRunner(writer: any CorrectionWriter) -> ApplyRunner {
    ApplyRunner(
      delivery: BatchDelivery(writer: writer, metadata: .app),
      snapshot: { [self] in try await freshLogbook() },
      saveJournal: { [self] in try await saveJournal($0) }
    )
  }

  /**
   Reverts a delivered batch by delivering its compensating batch, after checking it against a
   fresh snapshot.

   A batch sent to LogTen is preceded by a fresh backup of the logbook; the caller has the
   user confirm a LogTen backup first. The session keeps the journal even if saving it failed,
   so Applied History shows the compensating batch.
   */
  func revert(_ entryID: UUID) async {
    guard canStartDataTask, let workspace, var journal else { return }
    activity = Activity(title: String(localized: "Reverting batch…"))
    let (writer, sendsToLogTen) = WriterPolicy.writer(for: workspace, isFixture: isFixture)
    do {
      let revertEntry = try await applyRunner(writer: writer).revert(
        entryID,
        in: &journal,
        backingUp: sendsToLogTen ? backup(into: workspace) : nil
      )
      selectedJournalEntryID = revertEntry.id
    } catch {
      actionError = error
    }
    self.journal = journal
    activity = nil
    await runAudit()
  }

  /// Backs the logbook up into its workspace.
  private func backup(into workspace: Workspace) -> () async throws -> BackupManifest {
    { [reference] in try await LogbookBackupTask(reference: reference, workspace: workspace).run() }
  }

  /// Whether a journal entry can be reverted now.
  func canRevert(_ entry: ApplyJournalEntry) -> Bool {
    journal?.revertBatch(for: entry.id) != nil && canStartDataTask
  }

  /**
   Verifies a batch sent to LogTen again, against a fresh snapshot, and saves the result. A
   batch whose changes don't show yet keeps waiting, since LogTen may not have imported it.
   */
  func verifyAgain(_ entryID: UUID) async {
    guard canStartDataTask, var journal else { return }
    activity = Activity(title: String(localized: "Verifying batch…"))
    do {
      journal.reverify(entryID, in: try await freshLogbook())
      try await saveJournal(journal)
    } catch {
      actionError = error
    }
    activity = nil
    if needsEvidenceReload { await reloadEvidenceWhenIdle() }
  }

  /// Whether a journal entry can be verified again now.
  func canVerifyAgain(_ entry: ApplyJournalEntry) -> Bool {
    entry.isAwaitingVerification && canStartDataTask
  }

  /// Backs up the logbook into its workspace, outside of applying, unless the apply journal
  /// couldn't be read.
  func backUpLogbook() async {
    guard let workspace, activity == nil else { return }
    activity = Activity(title: String(localized: "Backing up the logbook…"))
    do {
      var journal = try recordableJournal()
      let manifest = try await LogbookBackupTask(reference: reference, workspace: workspace).run()
      journal.backup = manifest
      try await saveJournal(journal)
      dataSourceStatus = String(
        localized:
          "Backed up \(manifest.files.count) files to \(manifest.directory.lastPathComponent)."
      )
    } catch {
      actionError = error
    }
    activity = nil
    if needsEvidenceReload { await reloadEvidenceWhenIdle() }
  }
}

extension ImportPackageMetadata {
  private static let versionKey = "CFBundleShortVersionString"
  private static let unknownVersion = "1.0"

  /// The metadata the app's packages carry: its name and version.
  static var app: Self {
    Self(version: Bundle.main.object(forInfoDictionaryKey: versionKey) as? String ?? unknownVersion)
  }
}
