import Testing
import XCUITestKit

/// What a person sees when opening a logbook or fetching data fails.
@MainActor
@Suite(.terminatesApp)
struct `Error states` {
  @Test
  func `explains why a logbook failed to open and offers Try Again`() async {
    let screen = await LogbookOpenErrorScreen.launch()
    await screen.assertExplainsTheFailure()
    await screen.assertShowsNoLogbook()

    await screen.tryAgain()
    await screen.assertExplainsTheFailure()
  }

  @Test
  func `reports a failed FlySto sync and leaves the sync available`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook(
      extraArguments: ["-UITestStubs", "flysto-offline"]
    )
    let dataSources = await window.showDataSources()
    await dataSources.startFlyStoSync()

    await window.dismissErrorAlert()
    await dataSources.assertCanSyncFlySto()
  }
}
