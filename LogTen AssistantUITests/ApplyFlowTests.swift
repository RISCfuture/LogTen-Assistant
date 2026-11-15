import XCTest

/// Data Sources, the Approved page and the Apply sheet on the sample logbook.
final class ApplyFlowTests: XCTestCase {
  private static let crewSeat = 0
  private static let seatTime = 1

  /// Approves the sample's Seat Time finding with its first correction.
  @MainActor
  private func approveSeatTime(in window: LogbookWindowScreen) {
    let queue = window.showQueue("logbook_consistency").selectRow(Self.seatTime)
    queue.chooseCorrection(0)
    queue.fix()
  }

  @MainActor
  func testApplyNeedsABackupAndCancelAppliesNothing() {
    let window = LogbookWindowScreen.launchWithSampleLogbook()
    let approved = window.showApproved()
    approved.assertNothingApproved()
    approved.assertToolbarApply(isEnabled: false)

    approveSeatTime(in: window)
    let backUp = window.showApproved().applyApprovedFixesFromToolbar().continueToBackUp()
    backUp.assertContinue(isEnabled: false)
    backUp.backUp()
    backUp.assertContinue(isEnabled: true)
    backUp.assertAsksBeforeContinuingWithOneBackup()
    backUp.confirmLogTenBackup()
    let batches = backUp.continueToApply()
    batches.assertApply(isEnabled: true)
    XCTAssertEqual(batches.applyTitle, "Record 1 Package")
    batches.cancel()

    let history = window.showAppliedHistory()
    history.assertNothingApplied()
    XCTAssertEqual(history.summary, "Nothing applied")
    _ = window.showApproved().assertToolbarApply(isEnabled: true)
  }

  @MainActor
  func testHandFixesOpenOnFixInLogTenAndCheckAgainReportsThoseStillFlagged() {
    let window = LogbookWindowScreen.launchWithSampleLogbook()
    window.showQueue("logbook_consistency")
      .selectRow(Self.crewSeat)
      .typeNote("Move the instructor to the right seat")
      .fix()

    let fixes = window.showApproved().fixInLogTenFromToolbar()
    XCTAssertEqual(fixes.notes, ["Move the instructor to the right seat"])
    fixes.checkAgain()
    XCTAssertEqual(fixes.clearedSummary, "0 of 1 finding cleared.")
    fixes.assertStillFlagged()
    fixes.done()
  }

  @MainActor
  func testWithdrawingAnApprovalReturnsTheFindingToUnreviewed() {
    let window = LogbookWindowScreen.launchWithSampleLogbook()
    approveSeatTime(in: window)

    let approved = window.showApproved()
    approved.withdrawApproval(ofRow: 0)
    approved.assertNothingApproved()
    XCTAssertEqual(window.summary, "No fixes approved")
    approved.assertToolbarApply(isEnabled: false)

    let queue = window.showQueue("logbook_consistency")
    queue.assertDecisionBadge(ofRow: Self.seatTime, is: "Unreviewed")
  }

  /// Applies the approved Seat Time fix to a fake LogTen that makes the batch's changes, and
  /// returns the Apply sheet once the batch is delivered and verified.
  @MainActor
  private func applyToFakeLogTen(
    _ writer: String,
    expecting status: String
  ) -> (window: LogbookWindowScreen, batches: ApplyBatchesScreen) {
    let window = LogbookWindowScreen.launchWithSampleLogbook(
      extraArguments: ["-UITestWriter", writer]
    )
    approveSeatTime(in: window)
    let batches = window.showApproved().applyApprovedFixesFromToolbar().backUpAndApply()
    return (window, batches.assertBatch(0, shows: status))
  }

  @MainActor
  func testABatchThatFailsVerificationAfterDeliveryCannotBeReverted() {
    let (_, batches) = applyToFakeLogTen("logten-lossy", expecting: "Verification Failed")

    let history = batches.showAppliedHistory().selectBatch(0)
    history.assertSelectedStatus("Verification Failed")
    history.assertRevert(isEnabled: false)
  }

  @MainActor
  func testRevertingAVerifiedBatchDeliversAnotherThatUndoesIt() {
    let (_, batches) = applyToFakeLogTen("logten", expecting: "Verified")

    let history = batches.showAppliedHistory().selectBatch(0)
    history.assertSelectedStatus("Verified")
    history.assertRevert(isEnabled: true)
    history.revertSelectedBatch()

    history.assertBatchCount(2)
    history.selectBatch(0).assertSelectedStatus("Verified")
    history.assertRevert(isEnabled: false)
    history.selectBatch(1).assertRevert(isEnabled: false)
  }

  @MainActor
  func testBackUpLogbookFromTheApplyMenu() {
    let window = LogbookWindowScreen.launchWithSampleLogbook()
    window.backUpFromMenu()
    window.assertMenuItem("Show Backups in Finder", in: "Apply", enabled: true)
  }
}
