import Testing
import XCUIAutomation
import XCUITestKit

/// The app-wide Settings window, which reopens on the tab it last showed.
@MainActor
struct AppSettingsScreen {
  let app: XCUIApplication

  /// The Settings window.
  var window: XCUIElement {
    app.windows.containing(.any, identifier: "settings.help").firstMatch
  }

  private var accountsTable: XCUIElement { app.descendant(id: "settings.accounts") }

  /// Shows the Accounts tab.
  @discardableResult
  func showAccounts() async -> Self { await show("Accounts", waitingFor: "settings.accounts") }

  /// Shows the Updates tab.
  @discardableResult
  func showUpdates() async -> Self { await show("Updates", waitingFor: "settings.updateCadence") }

  /// Shows the Privacy tab.
  @discardableResult
  func showPrivacy() async -> Self {
    await show("Privacy", waitingFor: "settings.sendCrashReports")
  }

  /// Shows the Advanced tab.
  @discardableResult
  func showAdvanced() async -> Self { await show("Advanced", waitingFor: "settings.writerMode") }

  // MARK: Accounts

  /// Selects a service's row in the Accounts table, by the service's name.
  @discardableResult
  func selectService(_ name: String) async -> Self {
    await accountsTable.staticTexts[name].assertExists().click()
    return self
  }

  /// Fails the test unless the table lists a service and shows a status, such as "Not set up".
  func assertService(
    _ name: String,
    shows status: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await accountsTable.staticTexts[name].assertExists(sourceLocation: sourceLocation)
    await accountsTable.staticTexts[status].assertExists(sourceLocation: sourceLocation)
  }

  /// Opens the credentials sheet of the selected service with the button under the table.
  @discardableResult
  func editSelectedService() async -> Self {
    await app.buttons["settings.accounts.edit"].assertExists().click()
    return self
  }

  /// Fails the test unless the button under the Accounts table has a title.
  func assertEditButton(
    isTitled title: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let button = await app.buttons["settings.accounts.edit"].assertExists(
      sourceLocation: sourceLocation
    )
    #expect(button.label == title, sourceLocation: sourceLocation)
  }

  /// Types the OpenSky client ID and secret in the credentials sheet.
  @discardableResult
  func typeOpenSkyCredentials(id: String, secret: String) async -> Self {
    let idField = await app.descendant(id: "settings.openSkyClientID").assertExists()
    idField.click()
    idField.typeText(id)
    let secretField = await app.descendant(id: "settings.openSkyClientSecret").assertExists()
    secretField.click()
    secretField.typeText(secret)
    return self
  }

  /// Fails the test unless the credentials sheet of a service, by its identifier prefix such
  /// as `settings.openSky`, is showing with its Test Connection button enabled or disabled.
  func assertCredentialsSheet(
    forServicePrefixed prefix: String,
    canTest: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let button = await app.buttons["\(prefix).test"].assertExists(sourceLocation: sourceLocation)
    #expect(button.isEnabled == canTest, sourceLocation: sourceLocation)
  }

  /// Closes the credentials sheet with Cancel.
  func cancelCredentials() async {
    await app.sheets.firstMatch.buttons["Cancel"].assertExists().click()
    await app.sheets.firstMatch.assertHidden()
  }

  // MARK: Updates

  /// Chooses how often the app looks for updates, by the choice's title, such as "Weekly".
  @discardableResult
  func chooseUpdateCadence(_ title: String) async -> Self {
    await app.descendant(id: "settings.updateCadence").assertExists().click()
    await app.menuItems[title].assertExists().click()
    return self
  }

  /// Fails the test unless the cadence picker shows a title.
  func assertUpdateCadence(
    _ title: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let picker = await app.descendant(id: "settings.updateCadence").assertExists(
      sourceLocation: sourceLocation
    )
    #expect(picker.text == title, sourceLocation: sourceLocation)
  }

  /// Switches "Include prerelease versions" on or off.
  @discardableResult
  func setIncludesPrereleases(_ isOn: Bool) async -> Self {
    await setToggle("settings.updatePrereleases", isOn)
  }

  /// Fails the test unless "Include prerelease versions" is on or off.
  func assertIncludesPrereleases(
    _ isOn: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await assertToggle("settings.updatePrereleases", isOn, sourceLocation: sourceLocation)
  }

  // MARK: Privacy

  /// Switches sending crash reports on or off.
  @discardableResult
  func setSendsCrashReports(_ isOn: Bool) async -> Self {
    await setToggle("settings.sendCrashReports", isOn)
  }

  /// Fails the test unless sending crash reports is on or off.
  func assertSendsCrashReports(
    _ isOn: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await assertToggle("settings.sendCrashReports", isOn, sourceLocation: sourceLocation)
  }

  // MARK: Advanced

  /// Switches on or off the declaration that LogTen has a disposable logbook open, which
  /// development builds offer.
  @discardableResult
  func setDisposableLogbookOpen(_ isOn: Bool) async -> Self {
    await setToggle("settings.disposableLogbook", isOn)
  }

  /// Fails the test unless the writer mode menu says sending needs a disposable logbook, or
  /// doesn't.
  func assertSendingNeedsDisposableLogbook(
    _ needs: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let sentence = app.staticTexts.matching(
      NSPredicate(format: "value CONTAINS %@", "Sending needs a disposable")
    ).firstMatch
    if needs {
      await sentence.assertExists(sourceLocation: sourceLocation)
    } else {
      await sentence.assertHidden(sourceLocation: sourceLocation)
    }
  }

  /// Chooses how approved fixes reach the logbook, by the choice's title.
  @discardableResult
  func chooseWriterMode(_ title: String) async -> Self {
    await app.descendant(id: "settings.writerMode").assertExists().click()
    await app.menuItems[title].assertExists().click()
    return self
  }

  /// Fails the test unless the writer mode menu offers a choice as enabled or disabled.
  func assertWriterModeChoice(
    _ title: String,
    isEnabled: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let writerMode = app.descendant(id: "settings.writerMode")
    await writerMode.assertExists(sourceLocation: sourceLocation).click()
    let item = await app.menuItems[title].assertExists(sourceLocation: sourceLocation)
    #expect(item.isEnabled == isEnabled, sourceLocation: sourceLocation)
    app.typeKey(.escape, modifierFlags: [])
  }

  /// Fails the test unless the writer mode menu shows a title.
  func assertWriterModeSelected(
    _ title: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let picker = await app.descendant(id: "settings.writerMode").assertExists(
      sourceLocation: sourceLocation
    )
    #expect(picker.text == title, sourceLocation: sourceLocation)
  }

  /// Switches "Show finding IDs" on or off.
  @discardableResult
  func setShowsFindingIDs(_ isOn: Bool) async -> Self {
    await setToggle("settings.showsFindingIDs", isOn)
  }

  /// Fails the test unless "Show finding IDs" is on or off.
  func assertShowsFindingIDs(
    _ isOn: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await assertToggle("settings.showsFindingIDs", isOn, sourceLocation: sourceLocation)
  }

  // MARK: Helpers

  private func show(_ tab: String, waitingFor identifier: String) async -> Self {
    await window.assertExists()
    await window.toolbars.buttons[tab].assertExists().click()
    await app.descendant(id: identifier).assertExists()
    return self
  }

  private func setToggle(_ identifier: String, _ isOn: Bool) async -> Self {
    let toggle = await app.descendant(id: identifier).assertExists()
    if toggle.isOn != isOn { toggle.click() }
    return self
  }

  private func assertToggle(
    _ identifier: String,
    _ isOn: Bool,
    sourceLocation: SourceLocation
  ) async {
    let toggle = await app.descendant(id: identifier).assertExists(sourceLocation: sourceLocation)
    #expect(toggle.isOn == isOn, "\(identifier)", sourceLocation: sourceLocation)
  }
}
