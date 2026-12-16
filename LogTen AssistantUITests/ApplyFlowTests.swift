import Testing
import XCUITestKit

/// Data Sources, the Approved page and the Apply sheet on the sample logbook.
@MainActor
@Suite(.terminatesApp)
struct `Apply flow` {
  private static let crewSeat = 0
  private static let seatTime = 1

  /// Approves the sample's Seat Time finding with its first correction.
  private func approveSeatTime(in window: LogbookWindowScreen) async {
    let queue = await window.showQueue("logbook_consistency").selectRow(Self.seatTime)
    await queue.chooseCorrection(0)
    await queue.fix()
  }

  @Test
  func `needs a backup before applying, and cancelling applies nothing`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    let approved = await window.showApproved()
    await approved.assertNothingApproved()
    await approved.assertToolbarApply(isEnabled: false)

    await approveSeatTime(in: window)
    let backUp = await window.showApproved().applyApprovedFixesFromToolbar().continueToBackUp()
    await backUp.assertContinue(isEnabled: false)
    await backUp.backUp()
    await backUp.assertContinue(isEnabled: true)
    await backUp.assertAsksBeforeContinuingWithOneBackup()
    await backUp.confirmLogTenBackup()
    let batches = await backUp.continueToApply()
    await batches.assertApply(isEnabled: true)
    #expect(await batches.applyTitle == "Record 1 Package")
    await batches.cancel()

    let history = await window.showAppliedHistory()
    await history.assertNothingApplied()
    #expect(await history.summary == "Nothing applied")
    _ = await window.showApproved().assertToolbarApply(isEnabled: true)
  }

  @Test
  func `opens hand fixes on Fix in LogTen, and Check Again reports those still flagged`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    await window.showQueue("logbook_consistency")
      .selectRow(Self.crewSeat)
      .typeNote("Move the instructor to the right seat")
      .fix()

    let fixes = await window.showApproved().fixInLogTenFromToolbar()
    #expect(fixes.notes == ["Move the instructor to the right seat"])
    await fixes.checkAgain()
    #expect(await fixes.clearedSummary == "0 of 1 finding cleared.")
    await fixes.assertStillFlagged()
    await fixes.done()
  }

  @Test
  func `returns a finding to unreviewed when its approval is withdrawn`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    await approveSeatTime(in: window)

    let approved = await window.showApproved()
    await approved.withdrawApproval(ofRow: 0)
    await approved.assertNothingApproved()
    #expect(await window.summary == "No fixes approved")
    await approved.assertToolbarApply(isEnabled: false)

    let queue = await window.showQueue("logbook_consistency")
    await queue.assertDecisionBadge(ofRow: Self.seatTime, is: "Unreviewed")
  }

  /// Applies the approved Seat Time fix to a fake LogTen that makes the batch's changes, and
  /// returns the Apply sheet once the batch is delivered and verified.
  private func applyToFakeLogTen(
    _ writer: String,
    expecting status: String
  ) async -> (window: LogbookWindowScreen, batches: ApplyBatchesScreen) {
    let window = await LogbookWindowScreen.launchWithSampleLogbook(
      extraArguments: ["-UITestWriter", writer]
    )
    await approveSeatTime(in: window)
    let batches = await window.showApproved().applyApprovedFixesFromToolbar().backUpAndApply()
    return await (window, batches.assertBatch(0, shows: status))
  }

  @Test
  func `cannot revert a batch that fails verification after delivery`() async {
    let (_, batches) = await applyToFakeLogTen("logten-lossy", expecting: "Verification Failed")

    let history = await batches.showAppliedHistory().selectBatch(0)
    await history.assertSelectedStatus("Verification Failed")
    await history.assertRevert(isEnabled: false)
  }

  @Test
  func `delivers another batch that undoes a reverted verified batch`() async {
    let (_, batches) = await applyToFakeLogTen("logten", expecting: "Verified")

    let history = await batches.showAppliedHistory().selectBatch(0)
    await history.assertSelectedStatus("Verified")
    await history.assertRevert(isEnabled: true)
    await history.revertSelectedBatch()

    await history.assertBatchCount(2)
    await history.selectBatch(0).assertSelectedStatus("Verified")
    await history.assertRevert(isEnabled: false)
    await history.selectBatch(1).assertRevert(isEnabled: false)
  }

  @Test
  func `backs up the logbook from the Apply menu`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    _ = await window.backUpFromMenu()
    await window.assertMenuItem("Show Backups in Finder", in: "Apply", enabled: true)
  }
}
