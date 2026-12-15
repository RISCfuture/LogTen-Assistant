import Testing
import XCUIAutomation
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
  static func launchWithSampleLogbook(extraArguments: [String] = []) async -> Self {
    let app = XCUIApplication()
    // `-UITestSetup` takes no value, so it goes last: the argument after it would be read as its
    // value, and a stray `flysto` would make the app try to open a file.
    app.launchArguments += [
      "-ApplePersistenceIgnoreState", "YES", "-UITestFixture", "sample", "-UITestStubs", "flysto"
    ]
    app.launchArguments += extraArguments + ["-UITestSetup"]
    await app.launchAndWaitUntilReady { $0.sheets.firstMatch }
    let screen = Self(app: app)
    await screen.assertShowsStep("Pilot")
    return screen
  }

  /// Goes to the next step with Continue.
  @discardableResult
  func `continue`() async -> Self {
    await app.buttons["logbookSetup.continue"].assertExists().click()
    return self
  }

  /// Goes to the previous step with Back.
  @discardableResult
  func back() async -> Self {
    await app.buttons["logbookSetup.back"].assertExists().click()
    return self
  }

  /// Syncs FlySto from the Data Sources step and waits for the sync to report.
  @discardableResult
  func syncFlySto(sourceLocation: SourceLocation = #_sourceLocation) async -> Self {
    let button = app.buttons["logbookSetup.syncFlySto"]
    await button.assertExists(sourceLocation: sourceLocation).click()
    let status = await app.descendant(id: "logbookSetup.status").assertExists(
      timeout: ScaledTimeouts.slowElement,
      sourceLocation: sourceLocation
    )
    let synced = NSPredicate(
      format: "value BEGINSWITH %@ OR label BEGINSWITH %@",
      "Synced",
      "Synced"
    )
    if await !status.waitFor(synced, timeout: ScaledTimeouts.slowElement) {
      Issue.record(
        "Expected the sync to report, found “\(status.text)”",
        sourceLocation: sourceLocation
      )
    }
    return self
  }

  /// Checks or unchecks "Others Fly It" for an aircraft on the Aircraft step.
  @discardableResult
  func setOthersFly(_ registration: String, on isOn: Bool) async -> Self {
    await setCheckbox(id: "logbookSetup.aircraft.\(registration)", on: isOn)
  }

  /// Checks or unchecks "not an airport" for a place on the Places step, by its identifier.
  @discardableResult
  func setNotAirport(_ identifier: String, on isOn: Bool) async -> Self {
    await setCheckbox(id: "logbookSetup.places.\(identifier)", on: isOn)
  }

  /// Clicks Skip Setup…, which asks to confirm.
  @discardableResult
  func skip() async -> Self {
    await app.buttons["logbookSetup.skip"].assertExists().click()
    await app.buttons["logbookSetup.skip.confirm"].assertExists()
    return self
  }

  /// Clicks Cancel in the skip confirmation, which leaves the sheet where it was.
  @discardableResult
  func cancelSkip() async -> Self {
    await app.buttons["logbookSetup.skip.cancel"].assertExists().click()
    await app.buttons["logbookSetup.skip.confirm"].assertHidden()
    return self
  }

  /// Clicks Skip Setup in the skip confirmation and waits for the audit.
  func confirmSkip() async -> LogbookWindowScreen {
    await app.buttons["logbookSetup.skip.confirm"].assertExists().click()
    return await auditStarted()
  }

  /// Clicks Start Audit on the last step and waits for the audit.
  func startAudit() async -> LogbookWindowScreen {
    await app.buttons["logbookSetup.finish"].assertExists().click()
    return await auditStarted()
  }

  /// Fails the test unless the sheet shows a step, by its name in the step indicator.
  func assertShowsStep(
    _ step: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await stepIndicator.assertExists(sourceLocation: sourceLocation)
    let matches = NSPredicate(format: "label ENDSWITH %@", ": \(step)")
    if await !stepIndicator.waitFor(matches) {
      Issue.record(
        "Expected the “\(step)” step, found “\(stepIndicator.label)”",
        sourceLocation: sourceLocation
      )
    }
  }

  /// Waits for the sheet to close and the audit to select Logbook Consistency.
  private func auditStarted() async -> LogbookWindowScreen {
    await sheet.assertHidden()
    await app.outlines["findingsTable.logbook_consistency"].assertExists(
      timeout: ScaledTimeouts.slowElement
    )
    return LogbookWindowScreen(app: app)
  }

  private func setCheckbox(id: String, on isOn: Bool) async -> Self {
    let checkbox = await app.descendant(id: id).assertExists()
    if checkbox.isOn != isOn { checkbox.click() }
    return self
  }
}
