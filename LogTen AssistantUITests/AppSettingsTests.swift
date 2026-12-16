import Testing
import XCUITestKit

/// The app-wide Settings window. Each test leaves the settings it changes as it found them, since
/// the app keeps them between launches.
@MainActor
@Suite(.terminatesApp)
struct `App settings` {
  private func openSettings() async -> AppSettingsScreen {
    await OpenLogbookScreen.launch(extraArguments: ["-UITestStubs", "flysto"]).openSettings()
  }

  @Test
  func `shows which services are set up on Accounts and edits credentials in a sheet`() async {
    let settings = await openSettings().showAccounts()
    await settings.assertService("FlySto", shows: "Saved in Keychain")
    await settings.assertService("OpenSky Network", shows: "Not set up")

    await settings.selectService("FlySto").assertEditButton(isTitled: "Change…")
    await settings.selectService("OpenSky Network").assertEditButton(isTitled: "Set Up…")

    await settings.editSelectedService()
    await settings.assertCredentialsSheet(forServicePrefixed: "settings.openSky", canTest: false)
    await settings.typeOpenSkyCredentials(id: "pilot-api-client", secret: "secret")
    await settings.assertCredentialsSheet(forServicePrefixed: "settings.openSky", canTest: true)
    await settings.cancelCredentials()
    await settings.assertService("OpenSky Network", shows: "Not set up")
  }

  @Test
  func `keeps update choices while the window stays open`() async {
    let settings = await openSettings().showUpdates()
    await settings.chooseUpdateCadence("Weekly").assertUpdateCadence("Weekly")
    await settings.setIncludesPrereleases(true).assertIncludesPrereleases(true)

    await settings.showAccounts().showUpdates()
    await settings.assertUpdateCadence("Weekly")
    await settings.assertIncludesPrereleases(true)

    await settings.chooseUpdateCadence("Daily").setIncludesPrereleases(false)
  }

  @Test
  func `requires a disposable logbook to send to LogTen in development builds`() async {
    let settings = await openSettings().showAdvanced()
    await settings.setDisposableLogbookOpen(false)
    await settings.assertSendingNeedsDisposableLogbook(true)
    await settings.assertWriterModeChoice("Send them to LogTen", isEnabled: false)

    await settings.setDisposableLogbookOpen(true)
    await settings.chooseWriterMode("Send them to LogTen")
    await settings.assertWriterModeSelected("Send them to LogTen")
    await settings.assertSendingNeedsDisposableLogbook(false)

    await settings.chooseWriterMode("Record the import packages").setDisposableLogbookOpen(false)
  }

  @Test
  func `offers finding IDs as a toggle under Troubleshooting`() async {
    let settings = await openSettings().showAdvanced()
    await settings.setShowsFindingIDs(true).assertShowsFindingIDs(true)
    await settings.setShowsFindingIDs(false).assertShowsFindingIDs(false)
  }

  @Test
  func `opts out of crash reporting until the toggle is switched on`() async {
    let settings = await openSettings().showPrivacy()
    await settings.setSendsCrashReports(false).assertSendsCrashReports(false)

    await settings.setSendsCrashReports(true).assertSendsCrashReports(true)
    await settings.showAccounts().showPrivacy()
    await settings.assertSendsCrashReports(true)

    await settings.setSendsCrashReports(false).assertSendsCrashReports(false)
  }
}
