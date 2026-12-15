import Testing
import XCUIAutomation
import XCUITestKit

/// A logbook window showing the built-in sample logbook.
@MainActor
struct LogbookWindowScreen {
  /// The size a logbook window opens at unless a test asks for another: the app's own default,
  /// which has room for the sidebar, the page and the inspector.
  static let defaultWindowSize = CGSize(width: 1280, height: 800)

  let app: XCUIApplication

  private var violationsTable: XCUIElement { app.outlines["violationsTable"] }

  private var inspector: XCUIElement { app.descendant(id: "violationInspector") }

  /// The inspector beside a review queue.
  var findingInspector: XCUIElement { app.descendant(id: "findingInspector") }

  /// The logbook's window.
  var logbookWindow: XCUIElement {
    app.windows.matching(NSPredicate(format: "title ENDSWITH %@", "Logbook")).firstMatch
  }

  /// The sheet over the window, if one is showing.
  var sheet: XCUIElement { app.sheets.firstMatch }

  /// The alert over the window reporting a task that failed, if one is showing.
  var errorAlert: XCUIElement { app.sheets.containing(.button, identifier: "OK").firstMatch }

  /// The Data Sources page, whether or not it is showing.
  var dataSources: DataSourcesScreen { DataSourcesScreen(app: app) }

  /// The page bar's summary, such as "12 of 40 to review".
  var summary: String {
    get async {
      await app.descendant(id: "pageBar.summary").assertExists().text
    }
  }

  /**
   Launches the app with the sample logbook, which never touches LogTen's files, waits for the
   audit to finish and select Logbook Consistency, the sample's first queue with a finding to
   review, and waits for the window to come to rest in front, ready for its first click.

   The window opens at a fixed size, with window animations off, so nothing is still moving when
   that click lands.

   - Parameters:
     - stubsFlySto: Whether FlySto syncs are answered by the app's built-in stub, which returns
       one log of the sample logbook's Monterey flight.
     - slowAudit: Whether each audit takes three seconds longer, so a test can see it run.
     - windowSize: The size the logbook window opens at.
     - extraArguments: Further launch arguments, such as an appearance.
   */
  static func launchWithSampleLogbook(
    stubsFlySto: Bool = false,
    slowAudit: Bool = false,
    windowSize: CGSize = defaultWindowSize,
    extraArguments: [String] = []
  ) async -> Self {
    let app = XCUIApplication()
    app.launchArguments += ["-ApplePersistenceIgnoreState", "YES", "-UITestFixture", "sample"]
    app.launchArguments += ["-NSAutomaticWindowAnimationsEnabled", "NO"]
    app.launchArguments += windowSize.logbookWindowSizeArguments + extraArguments
    if stubsFlySto { app.launchArguments += ["-UITestStubs", "flysto"] }
    if slowAudit { app.launchArguments += ["-UITestLoadDelay", "3"] }
    await app.launchAndWaitUntilReady { $0.outlines["findingsTable.logbook_consistency"] }
    let screen = Self(app: app)
    await screen.assertWindowSettled()
    return screen
  }

  /// The inspector's column of a logbook window, in points from the window's top-left corner,
  /// from below the toolbar to the bottom of the window.
  func inspectorColumn(in window: XCUIElement) -> CGRect {
    let toolbarHeight: CGFloat = 52
    let inspector = findingInspector.frame
    let bounds = window.frame
    return CGRect(
      x: inspector.minX - bounds.minX,
      y: toolbarHeight,
      width: inspector.width,
      height: bounds.height - toolbarHeight
    )
  }

  /// Fails the test unless the app is frontmost and its logbook window is on screen, in front, and
  /// no longer moving.
  private func assertWindowSettled() async {
    #expect(app.state == .runningForeground, "The app isn’t frontmost")
    if await !logbookWindow.waitUntilSettled(timeout: ScaledTimeouts.slowElement) {
      Issue.record("The logbook window never came to rest in front: \(logbookWindow)")
    }
  }

  /// Shows Violations ▸ All Violations.
  func showViolations() async {
    await app.descendant(id: "sidebar.violations").assertExists().click()
    await violationsTable.assertExists()
  }

  /// Fails the test unless an alert reports a failed task, then dismisses it with OK.
  func dismissErrorAlert(sourceLocation: SourceLocation = #_sourceLocation) async {
    await errorAlert.assertExists(
      timeout: ScaledTimeouts.slowElement,
      sourceLocation: sourceLocation
    )
    errorAlert.buttons["OK"].click()
    await errorAlert.assertHidden(sourceLocation: sourceLocation)
  }

  /// Shows Audit & Fix ▸ Data Sources.
  func showDataSources() async -> DataSourcesScreen {
    await app.descendant(id: "sidebar.audit.data_sources").assertExists().click()
    return dataSources
  }

  /// Shows a review queue, by its identifier, such as `unmatched_activity`.
  func showQueue(_ queue: String) async -> ReviewQueueScreen {
    await app.descendant(id: "sidebar.audit.\(queue)").assertExists().click()
    return reviewQueue(queue)
  }

  /// A review queue, by its identifier, whether or not it is showing.
  func reviewQueue(_ queue: String) -> ReviewQueueScreen {
    ReviewQueueScreen(app: app, table: app.outlines["findingsTable.\(queue)"])
  }

  /// Shows the logbook-consistency findings of a category of checks, by its identifier, such as
  /// `times`.
  func showChecks(_ category: String) async -> ReviewQueueScreen {
    await app.descendant(id: "sidebar.checks.\(category)").assertExists().click()
    return ReviewQueueScreen(app: app, table: app.outlines["findingsTable.checks.\(category)"])
  }

  /// Types into the toolbar search field after focusing it with Find.
  func search(_ text: String) async {
    app.typeKey("f", modifierFlags: .command)
    let field = await app.searchFields.firstMatch.assertExists()
    field.typeKey("a", modifierFlags: .command)
    field.typeText(text)
  }

  /// Empties the toolbar search field.
  func clearSearch() async {
    let field = await app.searchFields.firstMatch.assertExists()
    field.click()
    field.typeKey("a", modifierFlags: .command)
    field.typeKey(.delete, modifierFlags: [])
  }

  /// Chooses a segment of the page bar's scope control, such as "Last 90 Days".
  func chooseScope(_ segment: String) async {
    let scope = await app.descendant(id: "pageBar.scope").assertExists()
    await scope.radioButtons[segment].assertExists().click()
  }

  /// Fails the test unless a segment of the scope control is selected.
  func assertScopeSelected(
    _ segment: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) {
    let selected = app.descendant(id: "pageBar.scope").radioButtons[segment].value as? Int
    #expect(selected == 1, sourceLocation: sourceLocation)
  }

  /// Runs the audit from the toolbar and waits for it to start and finish.
  func runAudit(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.buttons["toolbar.runAudit"].assertExists(sourceLocation: sourceLocation).click()
    let activity = app.descendant(id: "toolbar.activity")
    await activity.assertExists("The audit never started", sourceLocation: sourceLocation)
    await activity.assertHidden("The audit never finished", sourceLocation: sourceLocation)
    await app.buttons["toolbar.runAudit"].assertExists(sourceLocation: sourceLocation)
  }

  /// Fails the test unless the page bar's summary reads `expected` once the audit is done.
  func assertSummary(
    _ expected: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let summary = await app.descendant(id: "pageBar.summary").assertExists(
      sourceLocation: sourceLocation
    )
    let matches = NSPredicate(format: "value == %@ OR label == %@", expected, expected)
    if await !summary.waitFor(matches, timeout: ScaledTimeouts.slowElement) {
      let found = await self.summary
      Issue.record(
        "Expected the summary “\(expected)”, found “\(found)”",
        sourceLocation: sourceLocation
      )
    }
  }

  /// Fails the test unless the page bar says a number of rules didn't run, or says nothing when
  /// the number is 0.
  func assertUncheckedRules(
    count: Int,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let button = app.descendant(id: "pageBar.uncheckedRules")
    guard count > 0 else {
      await button.assertHidden(timeout: ScaledTimeouts.slowElement, sourceLocation: sourceLocation)
      await button.assertNeverAppears(sourceLocation: sourceLocation)
      return
    }
    await button.assertExists(timeout: ScaledTimeouts.slowElement, sourceLocation: sourceLocation)
    if await !button.waitFor(NSPredicate(format: "label BEGINSWITH %@", "\(count) ")) {
      Issue.record(
        "Expected \(count) unchecked rules, found “\(button.text)”",
        sourceLocation: sourceLocation
      )
    }
  }

  /// Undoes the last edit with the Edit menu's Undo item, which must name the action.
  func undo(_ action: String, sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.clickMenuItem("Undo \(action)", in: "Edit", sourceLocation: sourceLocation)
  }

  /// Shows or hides the inspector with the toolbar button.
  func toggleInspector() async {
    await app.buttons["toolbar.inspector"].assertExists().click()
  }

  /// Presses a View menu page shortcut, such as `1` for Data Sources.
  func pressPageShortcut(_ key: String) {
    app.typeKey(key, modifierFlags: .command)
  }

  /// Shows or hides the inspector with its menu shortcut.
  func toggleInspectorWithShortcut() {
    app.typeKey("i", modifierFlags: [.command, .option])
  }

  /// Fails the test unless a review queue's table is showing, by the queue's identifier.
  func assertShowsQueue(
    _ queue: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await app.outlines["findingsTable.\(queue)"].assertExists(sourceLocation: sourceLocation)
  }

  /// Fails the test unless the Violations table is showing.
  func assertShowsViolationsTable(sourceLocation: SourceLocation = #_sourceLocation) async {
    await violationsTable.assertExists(sourceLocation: sourceLocation)
  }

  /// Fails the test unless the toolbar's inspector button is enabled or disabled.
  func assertInspectorButton(
    enabled: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let button = await app.buttons["toolbar.inspector"].assertExists(sourceLocation: sourceLocation)
    #expect(button.isEnabled == enabled, sourceLocation: sourceLocation)
  }

  /// Fails the test unless a menu item of the menu bar is enabled or disabled.
  func assertMenuItem(
    _ title: String,
    in menu: String,
    enabled: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let bar = app.menuBars.firstMatch
    bar.menuBarItems[menu].click()
    let item = await bar.menuItems[title].assertExists(sourceLocation: sourceLocation)
    #expect(item.isEnabled == enabled, "\(menu) ▸ \(title)", sourceLocation: sourceLocation)
    app.typeKey(.escape, modifierFlags: [])
  }

  /// Shows Audit & Fix ▸ Approved.
  func showApproved() async -> ApprovedScreen {
    await app.descendant(id: "sidebar.audit.approved").assertExists().click()
    return ApprovedScreen(app: app)
  }

  /// Shows Audit & Fix ▸ Applied History.
  func showAppliedHistory() async -> AppliedHistoryScreen {
    await app.descendant(id: "sidebar.audit.applied_history").assertExists().click()
    return AppliedHistoryScreen(app: app)
  }

  /// Chooses Apply ▸ Back Up Logbook from the menu bar and waits for the backup to be reported
  /// on Data Sources.
  func backUpFromMenu(
    sourceLocation: SourceLocation = #_sourceLocation
  ) async -> DataSourcesScreen {
    await app.clickMenuItem("Back Up Logbook", in: "Apply")
    let dataSources = await showDataSources()
    await dataSources.assertStatus(beginsWith: "Backed up", sourceLocation: sourceLocation)
    return dataSources
  }

  /// Shows a rule's Violations page, by the rule's identifier, such as `no_nVGCurrency`.
  func showRule(_ rule: String) async {
    await app.descendant(id: "sidebar.rule.\(rule)").assertExists().click()
  }

  /// Clicks the button on the page of a rule that didn't run that opens the setting it needs.
  func openSettingsForUncheckedRule() async -> LogbookSettingsScreen {
    await app.descendant(id: "ruleNotRunSettingsButton").assertExists().click()
    return LogbookSettingsScreen(app: app)
  }

  /// Opens the page bar's list of rules that didn't run and clicks the button of one, by the
  /// rule's identifier.
  func openSettingsForUncheckedRuleInPageBar(_ rule: String) async -> LogbookSettingsScreen {
    await app.descendant(id: "pageBar.uncheckedRules").assertExists().click()
    await app.descendant(id: "pageBar.uncheckedRules.\(rule)").assertExists().click()
    return LogbookSettingsScreen(app: app)
  }

  /// Opens Logbook Settings with Audit ▸ Logbook Settings…'s shortcut.
  func openLogbookSettings() async -> LogbookSettingsScreen {
    app.typeKey(",", modifierFlags: [.command, .option])
    let sheet = LogbookSettingsScreen(app: app)
    await sheet.assertShown()
    return sheet
  }

  /// Fails the test unless the page is the not-checked notice with a button titled `action`.
  func assertRuleNotChecked(
    offering action: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await app.descendant(id: "ruleNotRunSettingsButton").assertExists(
      sourceLocation: sourceLocation
    )
    await app.staticTexts["Not Checked"].assertExists(sourceLocation: sourceLocation)
    await app.buttons[action].assertExists(sourceLocation: sourceLocation)
  }

  /// Fails the test unless the rule's page lists flights and isn't the not-checked notice.
  func assertRuleChecked(sourceLocation: SourceLocation = #_sourceLocation) async {
    await violationsTable.assertExists(sourceLocation: sourceLocation)
    await app.descendant(id: "ruleNotRunSettingsButton").assertHidden(
      sourceLocation: sourceLocation
    )
  }

  /// Fails the test unless the page bar notes what the rule can't see.
  func assertShowsLimitations(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.descendant(id: "pageBar.limitations").assertExists(sourceLocation: sourceLocation)
  }

  /// Fails the test unless a search that matches nothing replaced the Violations table.
  func assertShowsNoMatches(sourceLocation: SourceLocation = #_sourceLocation) async {
    await violationsTable.assertHidden(sourceLocation: sourceLocation)
    let noResults = NSPredicate(format: "value BEGINSWITH %@", "No Results")
    let notice = app.staticTexts.matching(noResults).firstMatch
    await notice.assertExists(sourceLocation: sourceLocation)
  }

  /// Selects the table row showing an aircraft registration.
  func selectFlight(withRegistration registration: String) async {
    let cell = violationsTable.staticTexts.matching(
      NSPredicate(format: "value == %@", registration)
    ).firstMatch
    await cell.assertExists()
    cell.click()
  }

  /// Fails the test unless the Violations table shows one row per flight for a number of
  /// flights.
  func assertShowsViolations(
    onFlights count: Int,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await violationsTable.assertExists(sourceLocation: sourceLocation)
    if await !waitUntil(
      timeout: ScaledTimeouts.short,
      { violationsTable.outlineRows.count == count }
    ) {
      let rows = violationsTable.outlineRows.count
      Issue.record(
        "Expected \(count) flights with violations, found \(rows)",
        sourceLocation: sourceLocation
      )
    }
  }

  /// Fails the test unless the inspector links to a regulation.
  func assertInspectorCites(
    _ citation: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await inspector.links[citation].assertExists(sourceLocation: sourceLocation)
  }
}

/// Polls a condition, suspending between checks, until it holds or the timeout passes, and returns
/// whether it held.
@MainActor
func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) async -> Bool {
  let deadline = Date.now.addingTimeInterval(timeout)
  while !condition() {
    if Date.now >= deadline { return false }
    try? await Task.sleep(for: .milliseconds(200))
  }
  return true
}

extension XCUIElement {
  /// The element's value when it is text, else its label.
  var text: String {
    (value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? label
  }
}

extension CGSize {
  /// The launch arguments that open each logbook window at this size.
  var logbookWindowSizeArguments: [String] {
    ["-UITestWindowWidth", "\(Int(width))", "-UITestWindowHeight", "\(Int(height))"]
  }
}
