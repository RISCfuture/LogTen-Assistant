import XCTest
import XCUITestKit

/// The Logbook Setup sheet a logbook with no saved settings shows before its first audit.
@MainActor
struct LogbookSetupScreen {
  let app: XCUIApplication

  var sheet: XCUIElement { app.sheets.firstMatch }

  private var stepIndicator: XCUIElement { app.descendant(id: "logbookSetup.stepIndicator") }

  /**
   Launches the app with the sample logbook as if it had no saved settings, and waits for the
   sheet. FlySto syncs are answered by the app's built-in stub, which returns one log of the
   sample logbook's Monterey flight. Further launch arguments, such as an appearance, go before
   `-UITestSetup`.
   */
  static func launchWithSampleLogbook(extraArguments: [String] = []) -> Self {
    let app = XCUIApplication()
    // `-UITestSetup` takes no value, so it goes last: the argument after it would be read as its
    // value, and a stray `flysto` would make the app try to open a file.
    app.launchArguments += [
      "-ApplePersistenceIgnoreState", "YES", "-UITestFixture", "sample", "-UITestStubs", "flysto"
    ]
    app.launchArguments += extraArguments + ["-UITestSetup"]
    app.launchAndWaitUntilReady { $0.sheets.firstMatch }
    let screen = Self(app: app)
    screen.assertShowsStep("Pilot")
    return screen
  }

  /// Goes to the next step with Continue.
  @discardableResult
  func `continue`() -> Self {
    app.buttons["logbookSetup.continue"].assertExists().click()
    return self
  }

  /// Goes to the previous step with Back.
  @discardableResult
  func back() -> Self {
    app.buttons["logbookSetup.back"].assertExists().click()
    return self
  }

  /// Syncs FlySto from the Data Sources step and waits for the sync to report.
  @discardableResult
  func syncFlySto(file: StaticString = #filePath, line: UInt = #line) -> Self {
    app.buttons["logbookSetup.syncFlySto"].assertExists(file: file, line: line).click()
    let status = app.descendant(id: "logbookSetup.status").assertExists(
      timeout: ScaledTimeouts.slowElement,
      file: file,
      line: line
    )
    let synced = NSPredicate(
      format: "value BEGINSWITH %@ OR label BEGINSWITH %@",
      "Synced",
      "Synced"
    )
    if !status.waitFor(synced, timeout: ScaledTimeouts.slowElement) {
      XCTFail("Expected the sync to report, found “\(status.text)”", file: file, line: line)
    }
    return self
  }

  /// Checks or unchecks "Others Fly It" for an aircraft on the Aircraft step.
  @discardableResult
  func setOthersFly(_ registration: String, on isOn: Bool) -> Self {
    setCheckbox(id: "logbookSetup.aircraft.\(registration)", on: isOn)
  }

  /// Checks or unchecks "not an airport" for a place on the Places step, by its identifier.
  @discardableResult
  func setNotAirport(_ identifier: String, on isOn: Bool) -> Self {
    setCheckbox(id: "logbookSetup.places.\(identifier)", on: isOn)
  }

  /// Clicks Skip Setup…, which asks to confirm.
  @discardableResult
  func skip() -> Self {
    app.buttons["logbookSetup.skip"].assertExists().click()
    app.buttons["logbookSetup.skip.confirm"].assertExists()
    return self
  }

  /// Clicks Cancel in the skip confirmation, which leaves the sheet where it was.
  @discardableResult
  func cancelSkip() -> Self {
    app.buttons["logbookSetup.skip.cancel"].assertExists().click()
    app.buttons["logbookSetup.skip.confirm"].assertHidden()
    return self
  }

  /// Clicks Skip Setup in the skip confirmation and waits for the audit.
  func confirmSkip() -> LogbookWindowScreen {
    app.buttons["logbookSetup.skip.confirm"].assertExists().click()
    return auditStarted()
  }

  /// Clicks Start Audit on the last step and waits for the audit.
  func startAudit() -> LogbookWindowScreen {
    app.buttons["logbookSetup.finish"].assertExists().click()
    return auditStarted()
  }

  /// Fails the test unless the sheet shows a step, by its name in the step indicator.
  func assertShowsStep(
    _ step: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    stepIndicator.assertExists(file: file, line: line)
    let matches = NSPredicate(format: "label ENDSWITH %@", ": \(step)")
    if !stepIndicator.waitFor(matches) {
      XCTFail("Expected the “\(step)” step, found “\(stepIndicator.label)”", file: file, line: line)
    }
  }

  /// Waits for the sheet to close and the audit to select Logbook Consistency.
  private func auditStarted() -> LogbookWindowScreen {
    sheet.assertHidden()
    app.outlines["findingsTable.logbook_consistency"].assertExists(
      timeout: ScaledTimeouts.slowElement
    )
    return LogbookWindowScreen(app: app)
  }

  private func setCheckbox(id: String, on isOn: Bool) -> Self {
    let checkbox = app.descendant(id: id).assertExists()
    if checkbox.isOn != isOn { checkbox.click() }
    return self
  }
}
