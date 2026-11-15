import XCTest

/// The app-wide Settings window. Each test leaves the settings it changes as it found them, since
/// the app keeps them between launches.
final class AppSettingsTests: XCTestCase {
  @MainActor
  private func openSettings() -> AppSettingsScreen {
    OpenLogbookScreen.launch(extraArguments: ["-UITestStubs", "flysto"]).openSettings()
  }

  @MainActor
  func testAccountsShowWhichServicesAreSetUpAndEditCredentialsInASheet() {
    let settings = openSettings().showAccounts()
    settings.assertService("FlySto", shows: "Saved in Keychain")
    settings.assertService("OpenSky Network", shows: "Not set up")

    settings.selectService("FlySto").assertEditButton(isTitled: "Change…")
    settings.selectService("OpenSky Network").assertEditButton(isTitled: "Set Up…")

    settings.editSelectedService()
    settings.assertCredentialsSheet(forServicePrefixed: "settings.openSky", canTest: false)
    settings.typeOpenSkyCredentials(id: "pilot-api-client", secret: "secret")
    settings.assertCredentialsSheet(forServicePrefixed: "settings.openSky", canTest: true)
    settings.cancelCredentials()
    settings.assertService("OpenSky Network", shows: "Not set up")
  }

  @MainActor
  func testUpdateChoicesStickWhileTheWindowStaysOpen() {
    let settings = openSettings().showUpdates()
    settings.chooseUpdateCadence("Weekly").assertUpdateCadence("Weekly")
    settings.setIncludesPrereleases(true).assertIncludesPrereleases(true)

    settings.showAccounts().showUpdates()
    settings.assertUpdateCadence("Weekly")
    settings.assertIncludesPrereleases(true)

    settings.chooseUpdateCadence("Daily").setIncludesPrereleases(false)
  }

  @MainActor
  func testSendingToLogTenNeedsADisposableLogbookInDevelopmentBuilds() {
    let settings = openSettings().showAdvanced()
    settings.setDisposableLogbookOpen(false)
    settings.assertSendingNeedsDisposableLogbook(true)
    settings.assertWriterModeChoice("Send them to LogTen", isEnabled: false)

    settings.setDisposableLogbookOpen(true)
    settings.chooseWriterMode("Send them to LogTen")
    settings.assertWriterModeSelected("Send them to LogTen")
    settings.assertSendingNeedsDisposableLogbook(false)

    settings.chooseWriterMode("Record the import packages").setDisposableLogbookOpen(false)
  }

  @MainActor
  func testFindingIDsAreAToggleUnderTroubleshooting() {
    let settings = openSettings().showAdvanced()
    settings.setShowsFindingIDs(true).assertShowsFindingIDs(true)
    settings.setShowsFindingIDs(false).assertShowsFindingIDs(false)
  }

  @MainActor
  func testCrashReportingIsOptedOutUntilTheToggleIsSwitchedOn() {
    let settings = openSettings().showPrivacy()
    settings.setSendsCrashReports(false).assertSendsCrashReports(false)

    settings.setSendsCrashReports(true).assertSendsCrashReports(true)
    settings.showAccounts().showPrivacy()
    settings.assertSendsCrashReports(true)

    settings.setSendsCrashReports(false).assertSendsCrashReports(false)
  }
}
