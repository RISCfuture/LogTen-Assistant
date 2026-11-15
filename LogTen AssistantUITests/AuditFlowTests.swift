import XCTest

final class AuditFlowTests: XCTestCase {
  @MainActor
  func testRecordsTheApprovedCorrections() {
    let window = LogbookWindowScreen.launchWithSampleLogbook(stubsFlySto: true)
    let emptyQueue = window.showQueue("aircraft_comparisons")
    emptyQueue.assertShowsNoTable()
    let dataSources = emptyQueue.showDataSourcesFromEmptyState().syncFlyStoFromPage()
    XCTAssertEqual(dataSources.status, "Synced 1 FlySto log.")

    let comparisons = window.showQueue("aircraft_comparisons").selectFinding(onAircraft: "N4321K")
    comparisons.assertProposesChange(to: "flight_actualArrivalTime")
    comparisons.markForCorrection()

    let times = window.showChecks("times").selectFinding(onAircraft: "N2468P")
    times.assertProposesChange(to: "flight_sic")
    times.chooseCorrection(1)
    times.assertProposesChange(to: "flight_pic")
    times.markForCorrection()

    let history = window.showApproved().applyApprovedFixes().backUpAndApply().showAppliedHistory()
    history.assertAppliedChange(to: "flight_actualArrivalTime")
    history.assertAppliedChange(to: "flight_pic")

    let approved = window.showApproved()
    approved.assertNotesRecordedFixes()
    approved.assertRowsMarkedRecorded()
    let sheet = approved.applyApprovedFixes()
    sheet.assertShowsRecordedBefore()
    sheet.cancel()
    XCTAssertEqual(window.showAppliedHistory().summary, "2 batches recorded, not sent to LogTen")
  }
}
