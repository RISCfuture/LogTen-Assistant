import XCTest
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
  func showAccounts() -> Self { show("Accounts", waitingFor: "settings.accounts") }

  /// Shows the Updates tab.
  @discardableResult
  func showUpdates() -> Self { show("Updates", waitingFor: "settings.updateCadence") }

  /// Shows the Privacy tab.
  @discardableResult
  func showPrivacy() -> Self { show("Privacy", waitingFor: "settings.sendCrashReports") }

  /// Shows the Advanced tab.
  @discardableResult
  func showAdvanced() -> Self { show("Advanced", waitingFor: "settings.writerMode") }

  // MARK: Accounts

  /// Selects a service's row in the Accounts table, by the service's name.
  @discardableResult
  func selectService(_ name: String) -> Self {
    accountsTable.staticTexts[name].assertExists().click()
    return self
  }

  /// Fails the test unless the table lists a service and shows a status, such as "Not set up".
  func assertService(
    _ name: String,
    shows status: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    accountsTable.staticTexts[name].assertExists(file: file, line: line)
    accountsTable.staticTexts[status].assertExists(file: file, line: line)
  }

  /// Opens the credentials sheet of the selected service with the button under the table.
  @discardableResult
  func editSelectedService() -> Self {
    app.buttons["settings.accounts.edit"].assertExists().click()
    return self
  }

  /// Fails the test unless the button under the Accounts table has a title.
  func assertEditButton(
    isTitled title: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let button = app.buttons["settings.accounts.edit"].assertExists(file: file, line: line)
    XCTAssertEqual(button.label, title, file: file, line: line)
  }

  /// Types the OpenSky client ID and secret in the credentials sheet.
  @discardableResult
  func typeOpenSkyCredentials(id: String, secret: String) -> Self {
    let idField = app.descendant(id: "settings.openSkyClientID").assertExists()
    idField.click()
    idField.typeText(id)
    let secretField = app.descendant(id: "settings.openSkyClientSecret").assertExists()
    secretField.click()
    secretField.typeText(secret)
    return self
  }

  /// Fails the test unless the credentials sheet of a service, by its identifier prefix such
  /// as `settings.openSky`, is showing with its Test Connection button enabled or disabled.
  func assertCredentialsSheet(
    forServicePrefixed prefix: String,
    canTest: Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let button = app.buttons["\(prefix).test"].assertExists(file: file, line: line)
    XCTAssertEqual(button.isEnabled, canTest, file: file, line: line)
  }

  /// Closes the credentials sheet with Cancel.
  func cancelCredentials() {
    app.sheets.firstMatch.buttons["Cancel"].assertExists().click()
    app.sheets.firstMatch.assertHidden()
  }

  // MARK: Updates

  /// Chooses how often the app looks for updates, by the choice's title, such as "Weekly".
  @discardableResult
  func chooseUpdateCadence(_ title: String) -> Self {
    app.descendant(id: "settings.updateCadence").assertExists().click()
    app.menuItems[title].assertExists().click()
    return self
  }

  /// Fails the test unless the cadence picker shows a title.
  func assertUpdateCadence(
    _ title: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let picker = app.descendant(id: "settings.updateCadence").assertExists(file: file, line: line)
    XCTAssertEqual(picker.text, title, file: file, line: line)
  }

  /// Switches "Include prerelease versions" on or off.
  @discardableResult
  func setIncludesPrereleases(_ isOn: Bool) -> Self {
    setToggle("settings.updatePrereleases", isOn)
  }

  /// Fails the test unless "Include prerelease versions" is on or off.
  func assertIncludesPrereleases(
    _ isOn: Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    assertToggle("settings.updatePrereleases", isOn, file: file, line: line)
  }

  // MARK: Privacy

  /// Switches sending crash reports on or off.
  @discardableResult
  func setSendsCrashReports(_ isOn: Bool) -> Self {
    setToggle("settings.sendCrashReports", isOn)
  }

  /// Fails the test unless sending crash reports is on or off.
  func assertSendsCrashReports(
    _ isOn: Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    assertToggle("settings.sendCrashReports", isOn, file: file, line: line)
  }

  // MARK: Advanced

  /// Switches on or off the declaration that LogTen has a disposable logbook open, which
  /// development builds offer.
  @discardableResult
  func setDisposableLogbookOpen(_ isOn: Bool) -> Self {
    setToggle("settings.disposableLogbook", isOn)
  }

  /// Fails the test unless the writer mode menu says sending needs a disposable logbook, or
  /// doesn't.
  func assertSendingNeedsDisposableLogbook(
    _ needs: Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let sentence = app.staticTexts.matching(
      NSPredicate(format: "value CONTAINS %@", "Sending needs a disposable")
    ).firstMatch
    if needs {
      sentence.assertExists(file: file, line: line)
    } else {
      sentence.assertHidden(file: file, line: line)
    }
  }

  /// Chooses how approved fixes reach the logbook, by the choice's title.
  @discardableResult
  func chooseWriterMode(_ title: String) -> Self {
    app.descendant(id: "settings.writerMode").assertExists().click()
    app.menuItems[title].assertExists().click()
    return self
  }

  /// Fails the test unless the writer mode menu offers a choice as enabled or disabled.
  func assertWriterModeChoice(
    _ title: String,
    isEnabled: Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    app.descendant(id: "settings.writerMode").assertExists(file: file, line: line).click()
    let item = app.menuItems[title].assertExists(file: file, line: line)
    XCTAssertEqual(item.isEnabled, isEnabled, file: file, line: line)
    app.typeKey(.escape, modifierFlags: [])
  }

  /// Fails the test unless the writer mode menu shows a title.
  func assertWriterModeSelected(
    _ title: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let picker = app.descendant(id: "settings.writerMode").assertExists(file: file, line: line)
    XCTAssertEqual(picker.text, title, file: file, line: line)
  }

  /// Switches "Show finding IDs" on or off.
  @discardableResult
  func setShowsFindingIDs(_ isOn: Bool) -> Self { setToggle("settings.showsFindingIDs", isOn) }

  /// Fails the test unless "Show finding IDs" is on or off.
  func assertShowsFindingIDs(
    _ isOn: Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    assertToggle("settings.showsFindingIDs", isOn, file: file, line: line)
  }

  // MARK: Helpers

  private func show(_ tab: String, waitingFor identifier: String) -> Self {
    window.assertExists()
    window.toolbars.buttons[tab].assertExists().click()
    app.descendant(id: identifier).assertExists()
    return self
  }

  private func setToggle(_ identifier: String, _ isOn: Bool) -> Self {
    let toggle = app.descendant(id: identifier).assertExists()
    if toggle.isOn != isOn { toggle.click() }
    return self
  }

  private func assertToggle(
    _ identifier: String,
    _ isOn: Bool,
    file: StaticString,
    line: UInt
  ) {
    let toggle = app.descendant(id: identifier).assertExists(file: file, line: line)
    XCTAssertEqual(toggle.isOn, isOn, identifier, file: file, line: line)
  }
}
