import Testing
import XCUITestKit

@MainActor
@Suite(.terminatesApp)
struct `Audit flow` {
  @Test
  func `records the approved corrections`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook(stubsFlySto: true)
    let emptyQueue = await window.showChecks("recorded_flight_data")
    await emptyQueue.assertShowsNoTable()
    let dataSources = await emptyQueue.showDataSourcesFromEmptyState().syncFlyStoFromPage()
    #expect(await dataSources.status == "Synced 1 FlySto log.")

    let comparisons = await window.showChecks("recorded_flight_data").selectFinding(
      onAircraft: "N4321K"
    )
    await comparisons.assertProposesChange(to: "flight_actualArrivalTime")
    await comparisons.fix()

    let times = await window.showChecks("times").selectFinding(onAircraft: "N2468P")
    await times.assertProposesChange(to: "flight_sic")
    await times.chooseCorrection(1)
    await times.assertProposesChange(to: "flight_pic")
    await times.fix()

    let applyReview = await window.showApproved().applyApprovedFixes()
    let history = await applyReview.backUpAndApply().showAppliedHistory()
    await history.assertAppliedChange(to: "flight_actualArrivalTime")
    await history.assertAppliedChange(to: "flight_pic")

    let approved = await window.showApproved()
    await approved.assertNotesRecordedFixes()
    await approved.assertRowsMarkedRecorded()
    let sheet = await approved.applyApprovedFixes()
    await sheet.assertShowsRecordedBefore()
    await sheet.cancel()
    #expect(await window.showAppliedHistory().summary == "2 batches recorded, not sent to LogTen")
  }
}
