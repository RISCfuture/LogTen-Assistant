import Foundation
import Testing
import XCUITestKit

private let isMacOS27_0 = {
  let system = ProcessInfo.processInfo.operatingSystemVersion
  return system.majorVersion == 27 && system.minorVersion == 0
}()

/// Decisions on the sample logbook's two Logbook Consistency findings: row 0, Crew Seat, which
/// proposes no correction, and row 1, Seat Time, which offers several.
@MainActor
@Suite(.terminatesApp)
struct `Review decisions` {
  private static let crewSeat = 0
  private static let seatTime = 1

  private func launchOnLogbookConsistency(
    slowAudit: Bool = false
  ) async -> (LogbookWindowScreen, ReviewQueueScreen) {
    let window = await LogbookWindowScreen.launchWithSampleLogbook(slowAudit: slowAudit)
    return await (window, window.showQueue("logbook_consistency"))
  }

  @Test
  func `advances on Keep as Logged and restores on undo`() async {
    let (window, queue) = await launchOnLogbookConsistency()
    #expect(await window.summary == "2 of 2 to review")

    await queue.selectRow(Self.crewSeat).keep()
    await queue.assertDecisionBadge(ofRow: Self.crewSeat, is: "Kept as Logged")
    #expect(queue.selectedRowIndex == Self.seatTime)
    #expect(await queue.decisionText == "Not reviewed")
    #expect(await window.summary == "1 of 2 to review")

    await window.undo("Keep as Logged")
    #expect(queue.selectedRowIndex == Self.crewSeat)
    #expect(await queue.decisionText == "Not reviewed")
    #expect(await window.summary == "2 of 2 to review")
  }

  @Test
  func `marks a finding as needing more evidence, then resets the decision`() async {
    let (window, queue) = await launchOnLogbookConsistency()

    await queue.selectRow(Self.crewSeat).decideFromMoreMenu("needs_evidence")
    await queue.selectRow(Self.crewSeat)
    #expect(await queue.decisionText == "Needs more evidence")
    #expect(await window.summary == "1 of 2 to review")

    await queue.decideFromMoreMenu("unreviewed")
    #expect(queue.selectedRowIndex == Self.crewSeat)
    #expect(await queue.decisionText == "Not reviewed")
    #expect(await window.summary == "2 of 2 to review")
  }

  @Test
  func `records a note draft with the decision`() async {
    let (_, queue) = await launchOnLogbookConsistency()

    await queue.selectRow(Self.crewSeat).typeNote("Checked the roster")
    await queue.selectRow(Self.seatTime).selectRow(Self.crewSeat)
    #expect(await queue.note == "Checked the roster")

    await queue.keep().selectRow(Self.crewSeat)
    #expect(await queue.decisionText == "Kept as logged")
    #expect(await queue.note == "Checked the roster")
  }

  @Test
  func `marks a finding with no correction to fix in LogTen`() async {
    let (window, queue) = await launchOnLogbookConsistency()

    await queue.selectRow(Self.crewSeat).fix()
    await queue.assertDecisionBadge(ofRow: Self.crewSeat, is: "Fix in LogTen")
    await queue.selectRow(Self.crewSeat)
    #expect(await queue.decisionText == "To fix in LogTen")

    _ = await window.showApproved()
    #expect(await window.summary == "1 fix approved")
  }

  @Test
  func `marks several findings to fix each their own way, and the button toggles`() async {
    let (window, queue) = await launchOnLogbookConsistency()

    await queue.selectRow(Self.crewSeat).toggleRow(Self.seatTime)
    #expect(await queue.decisionText == "None marked to fix")
    await queue.assertFixBreakdown(includes: "1 must be fixed in LogTen")
    await queue.assertFixBreakdown(includes: "1 needs a correction chosen")
    #expect(await queue.fixButtonTitle == "Fix in LogTen")
    await queue.fix()
    #expect(await queue.decisionText == "1 of 2 marked to fix")

    await queue.toggleRow(Self.crewSeat).chooseCorrection(0).toggleRow(Self.crewSeat)
    #expect(await queue.fixButtonTitle == "Mark for Correction")
    await queue.fix()
    #expect(await queue.decisionText == "All 2 marked to fix")
    #expect(await queue.fixButtonTitle == "Mark as Unreviewed")

    await queue.fix()
    #expect(await queue.decisionText == "None marked to fix")
    _ = await window.showApproved()
    #expect(await window.summary == "No fixes approved")
  }

  @Test
  func `toggles Keep as Logged`() async {
    let (_, queue) = await launchOnLogbookConsistency()

    await queue.selectRow(Self.crewSeat).toggleRow(Self.seatTime).keep()
    #expect(await queue.keepButtonTitle == "Mark as Unreviewed")
    await queue.keep()
    #expect(await queue.keepButtonTitle == "Keep as Logged")
    await queue.assertDecisionBadge(ofRow: Self.crewSeat, is: "Unreviewed")
  }

  @Test
  func `stays put on next and previous unreviewed when no other finding is unreviewed`() async {
    let (_, queue) = await launchOnLogbookConsistency()

    await queue.selectRow(Self.crewSeat).nextUnreviewed()
    #expect(queue.selectedRowIndex == Self.seatTime)
    queue.previousUnreviewed()
    #expect(queue.selectedRowIndex == Self.crewSeat)

    await queue.selectRow(Self.seatTime).keep()
    await queue.selectRow(Self.crewSeat).nextUnreviewed()
    #expect(queue.selectedRowIndex == Self.crewSeat)
  }

  @Test
  func `narrows the table when searched`() async {
    let (window, queue) = await launchOnLogbookConsistency()

    await window.search("Crew Seat")
    #expect(queue.rowCount == 1)
    #expect(await window.summary == "1 of 1 to review")

    await window.search("ZZZZ")
    await queue.assertShowsNoTable()
    #expect(await window.summary == "No matches")

    await window.clearSearch()
    #expect(queue.rowCount == 2)
    #expect(await window.summary == "2 of 2 to review")
  }

  @Test
  func `offers all flights when the scope is empty`() async {
    let (window, queue) = await launchOnLogbookConsistency()

    await window.chooseScope("Last 90 Days")
    await queue.assertShowsNoTable()
    await queue.showAllFlights()
    await queue.assertShowsTable()
    window.assertScopeSelected("All Flights")
  }

  @Test
  func `keeps earlier decisions when the audit runs again`() async {
    let (window, queue) = await launchOnLogbookConsistency(slowAudit: true)
    await queue.selectRow(Self.crewSeat).keep()

    await window.runAudit()
    await queue.assertShowsTable()
    await queue.selectRow(Self.crewSeat)
    await queue.assertDecisionBadge(ofRow: Self.crewSeat, is: "Kept as Logged")
    #expect(await queue.decisionText == "Kept as logged")
    #expect(await window.summary == "1 of 2 to review")
  }

  @Test(
    .enabled(
      if: !isMacOS27_0,
      "Clicking a row doesn’t give the findings table keyboard focus on macOS 27.0."
    )
  )
  func `toggles the fix with Space and shows the inspector with Return`() async {
    let (window, queue) = await launchOnLogbookConsistency()

    await queue.selectRow(Self.seatTime).fixWithSpace()
    #expect(await queue.fixButtonTitle == "Mark as Unreviewed")
    _ = await window.showApproved()
    #expect(await window.summary == "1 fix approved")
    await window.showQueue("logbook_consistency")
      .assertDecisionBadge(ofRow: Self.seatTime, is: "Correction")

    await queue.selectRow(Self.seatTime).fixWithSpace()
    #expect(await queue.fixButtonTitle == "Mark for Correction")
    _ = await window.showApproved()
    await window.showQueue("logbook_consistency")
      .assertDecisionBadge(ofRow: Self.seatTime, is: "Unreviewed")

    await window.toggleInspector()
    await queue.assertInspector(isShown: false)
    await queue.selectRow(Self.seatTime).showInspectorWithReturn().assertInspector(isShown: true)
  }
}
