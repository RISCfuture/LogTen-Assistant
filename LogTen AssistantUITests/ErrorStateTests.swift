import XCTest

/// What a person sees when opening a logbook or fetching data fails.
final class ErrorStateTests: XCTestCase {
  @MainActor
  func testALogbookThatFailsToOpenExplainsWhyAndOffersTryAgain() {
    let screen = LogbookOpenErrorScreen.launch()
    screen.assertExplainsTheFailure()
    screen.assertShowsNoLogbook()

    screen.tryAgain()
    screen.assertExplainsTheFailure()
  }

  @MainActor
  func testAFailedFlyStoSyncReportsTheErrorAndLeavesTheSyncAvailable() {
    let window = LogbookWindowScreen.launchWithSampleLogbook(
      extraArguments: ["-UITestStubs", "flysto-offline"]
    )
    let dataSources = window.showDataSources()
    dataSources.startFlyStoSync()

    window.dismissErrorAlert()
    dataSources.assertCanSyncFlySto()
  }
}
