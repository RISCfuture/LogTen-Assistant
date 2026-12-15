import Testing
import XCUIAutomation
import XCUITestKit

/// Audit & Fix ▸ Data Sources.
@MainActor
struct DataSourcesScreen {
  let app: XCUIApplication

  /// The status line the last data task left.
  var status: String {
    get async {
      await app.descendant(id: "dataSources.status").assertExists().text
    }
  }

  /// Syncs FlySto with the Sync Now button on the page and waits for the sync, and the audit
  /// after it, to finish.
  @discardableResult
  func syncFlyStoFromPage(sourceLocation: SourceLocation = #_sourceLocation) async -> Self {
    await startFlyStoSync(sourceLocation: sourceLocation)
    await assertStatus(beginsWith: "Synced", sourceLocation: sourceLocation)
    await app.descendant(id: "toolbar.activity").assertHidden(sourceLocation: sourceLocation)
    return self
  }

  /// Clicks the Sync Now button on the page without waiting for the sync to succeed.
  func startFlyStoSync(sourceLocation: SourceLocation = #_sourceLocation) async {
    let button = await app.buttons["dataSources.syncFlySto"].assertExists(
      sourceLocation: sourceLocation
    )
    if await !button.waitFor(
      NSPredicate(format: "isEnabled == true"),
      timeout: ScaledTimeouts.short
    ) {
      Issue.record("The Sync Now button never became enabled", sourceLocation: sourceLocation)
    }
    button.click()
  }

  /// Fails the test unless the Sync Now button is enabled.
  func assertCanSyncFlySto(sourceLocation: SourceLocation = #_sourceLocation) async {
    let button = await app.buttons["dataSources.syncFlySto"].assertExists(
      sourceLocation: sourceLocation
    )
    let isEnabled = NSPredicate(format: "isEnabled == true")
    if await !button.waitFor(isEnabled, timeout: ScaledTimeouts.slowElement) {
      Issue.record("The Sync Now button never became enabled", sourceLocation: sourceLocation)
    }
  }

  /// Fails the test unless the status line comes to begin with some text.
  func assertStatus(
    beginsWith prefix: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let status = await app.descendant(id: "dataSources.status").assertExists(
      sourceLocation: sourceLocation
    )
    let matches = NSPredicate(format: "value BEGINSWITH %@ OR label BEGINSWITH %@", prefix, prefix)
    if await !status.waitFor(matches, timeout: ScaledTimeouts.slowElement) {
      let found = await self.status
      Issue.record(
        "Expected a status beginning “\(prefix)”, found “\(found)”",
        sourceLocation: sourceLocation
      )
    }
  }

  /// Fails the test unless the page is showing.
  func assertShown(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.descendant(id: "dataSources").assertExists(sourceLocation: sourceLocation)
  }
}

/// A review queue's table of findings and the finding inspector.
@MainActor
struct ReviewQueueScreen {
  let app: XCUIApplication
  let table: XCUIElement

  /// The queue's finding rows, in table order.
  private var rows: XCUIElementQuery { table.outlineRows }

  /// The number of findings the table lists.
  var rowCount: Int { rows.count }

  /// The position of the selected row, if one is.
  var selectedRowIndex: Int? {
    (0..<rows.count).first { rows.element(boundBy: $0).isSelected }
  }

  /// The inspector's statement of the decision.
  var decisionText: String {
    get async {
      await app.descendant(id: "findingInspector.decision").assertExists().text
    }
  }

  /// The title the decision bar's fix button shows.
  var fixButtonTitle: String {
    get async { await app.buttons["decide.fix"].assertExists().label }
  }

  /// The title the decision bar's Keep as Logged button shows.
  var keepButtonTitle: String {
    get async { await app.buttons["decide.keep"].assertExists().label }
  }

  /// The text the note field holds.
  var note: String {
    get async {
      await app.textFields["findingInspector.note"].assertExists().value as? String ?? ""
    }
  }

  /// Selects the finding on an aircraft's flight.
  func selectFinding(onAircraft registration: String) async -> Self {
    let cell = table.staticTexts.matching(NSPredicate(format: "value == %@", registration))
      .firstMatch
    await cell.assertExists().click()
    return self
  }

  /// Chooses one of the selected finding's correction options from the inspector's menu, by its
  /// position.
  @discardableResult
  func chooseCorrection(_ index: Int) async -> Self {
    let options = await app.menuButtons["findingInspector.correctionOptions"].assertExists()
    options.click()
    let option = options.menuItems.matching(identifier: "menuAction:").element(boundBy: index)
    await option.assertExists().click()
    return self
  }

  /// Fails the test unless the inspector's account of how several selected findings would be
  /// fixed includes a line.
  func assertFixBreakdown(
    includes text: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await app.staticTexts
      .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text))
      .firstMatch
      .assertExists(sourceLocation: sourceLocation)
  }

  /// Clicks the decision bar's fix button: Mark for Correction, Fix in LogTen, Mark to Fix, or
  /// Mark as Unreviewed once the selection is marked.
  @discardableResult
  func fix() async -> Self {
    await app.buttons["decide.fix"].assertExists().click()
    return self
  }

  /// Clicks the decision bar's Keep as Logged button, or Mark as Unreviewed once the selection
  /// is kept.
  @discardableResult
  func keep() async -> Self {
    await app.buttons["decide.keep"].assertExists().click()
    return self
  }

  /// Selects a finding by its position in the table.
  @discardableResult
  func selectRow(_ index: Int) async -> Self {
    await rows.element(boundBy: index).staticTexts.firstMatch.assertExists().click()
    return self
  }

  /// Adds a row to the selection, or removes it, with a Command-click.
  @discardableResult
  func toggleRow(_ index: Int) async -> Self {
    let row = await rows.element(boundBy: index).staticTexts.firstMatch.assertExists()
    XCUIElement.perform(withKeyModifiers: .command) { row.click() }
    return self
  }

  /// Fails the test unless the decision badge on the row at a position comes to read a name,
  /// such as "Kept as Logged".
  func assertDecisionBadge(
    ofRow index: Int,
    is name: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let row = rows.element(boundBy: index)
    let badge = await row.images["findingsTable.decision"].assertExists(
      sourceLocation: sourceLocation
    )
    if await !badge.waitFor(NSPredicate(format: "label == %@", name)) {
      Issue.record(
        "Expected row \(index) to read “\(name)”, found “\(badge.label)”",
        sourceLocation: sourceLocation
      )
    }
  }

  /// Fails the test unless the table is on screen.
  func assertShowsTable(sourceLocation: SourceLocation = #_sourceLocation) async {
    await table.assertExists(sourceLocation: sourceLocation)
  }

  /// Fails the test unless the table has been replaced by an empty state.
  func assertShowsNoTable(sourceLocation: SourceLocation = #_sourceLocation) async {
    await table.assertHidden(sourceLocation: sourceLocation)
  }

  /// Clicks Show Data Sources on the empty state a comparison queue without evidence shows.
  func showDataSourcesFromEmptyState() async -> DataSourcesScreen {
    await app.buttons["emptyQueue.dataSources"].assertExists().click()
    return DataSourcesScreen(app: app)
  }

  /// Fails the test unless the empty state offering Data Sources is showing.
  func assertOffersDataSources(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.buttons["emptyQueue.dataSources"].assertExists(sourceLocation: sourceLocation)
  }

  /// Clicks Show All Flights on the empty state a recent scope leaves.
  func showAllFlights() async {
    await app.buttons["emptyQueue.showAllFlights"].assertExists().click()
  }

  /// Records a decision from the More Decisions menu, such as `needs_evidence`.
  @discardableResult
  func decideFromMoreMenu(_ decision: String) async -> Self {
    await app.descendant(id: "findingInspector.moreDecisions").assertExists().click()
    await app.menuItems["decide.\(decision)"].assertExists().click()
    return self
  }

  /// Types a note into the inspector and commits it.
  @discardableResult
  func typeNote(_ text: String) async -> Self {
    let note = await app.textFields["findingInspector.note"].assertExists()
    note.click()
    note.typeText(text)
    note.typeKey(.return, modifierFlags: [])
    return self
  }

  /// Selects the next unreviewed finding with the Review menu's shortcut.
  @discardableResult
  func nextUnreviewed() -> Self {
    app.typeKey("]", modifierFlags: .command)
    return self
  }

  /// Selects the previous unreviewed finding with the Review menu's shortcut.
  @discardableResult
  func previousUnreviewed() -> Self {
    app.typeKey("[", modifierFlags: .command)
    return self
  }

  /// Does what the decision bar's fix button shows, with Space.
  @discardableResult
  func fixWithSpace(sourceLocation: SourceLocation = #_sourceLocation) async -> Self {
    await awaitKeyboardFocus(sourceLocation: sourceLocation)
    app.typeKey(" ", modifierFlags: [])
    return self
  }

  /// Shows the inspector with Return.
  @discardableResult
  func showInspectorWithReturn(sourceLocation: SourceLocation = #_sourceLocation) async -> Self {
    await awaitKeyboardFocus(sourceLocation: sourceLocation)
    app.typeKey(.return, modifierFlags: [])
    return self
  }

  /// Waits for the table to take keyboard focus, which the table's key handlers need.
  private func awaitKeyboardFocus(sourceLocation: SourceLocation) async {
    if await !table.waitFor(NSPredicate(format: "hasKeyboardFocus == true")) {
      Issue.record("The findings table never took keyboard focus", sourceLocation: sourceLocation)
    }
  }

  /// Fails the test unless the finding inspector is on screen or hidden.
  func assertInspector(
    isShown: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let inspector = app.descendant(id: "findingInspector")
    if isShown {
      await inspector.assertExists(sourceLocation: sourceLocation)
    } else {
      await inspector.assertHidden(sourceLocation: sourceLocation)
    }
  }

  /// Fails the test unless the inspector proposes changing a field.
  func assertProposesChange(
    to field: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await app.descendant(id: "proposedChange.\(field)").assertExists(sourceLocation: sourceLocation)
  }
}

/// Audit & Fix ▸ Approved.
@MainActor
struct ApprovedScreen {
  let app: XCUIApplication

  /// Opens the Apply sheet and waits for its plan.
  func applyApprovedFixes() async -> ApplyReviewScreen {
    await app.buttons["approved.apply"].assertExists().click()
    await app.buttons["apply.continue"].assertExists()
    return ApplyReviewScreen(app: app)
  }

  /// Opens the Apply sheet with the toolbar button and waits for its plan.
  func applyApprovedFixesFromToolbar() async -> ApplyReviewScreen {
    await app.buttons["toolbar.applyApproved"].assertExists().click()
    await app.buttons["apply.continue"].assertExists()
    return ApplyReviewScreen(app: app)
  }

  /// Opens the Apply sheet with the toolbar button when only hand fixes are marked, and waits
  /// for its Fix in LogTen list.
  func fixInLogTenFromToolbar() async -> FixInLogTenScreen {
    await app.buttons["toolbar.applyApproved"].assertExists().click()
    await app.buttons["apply.checkAgain"].assertExists()
    return FixInLogTenScreen(app: app)
  }

  /// Fails the test unless the page is the empty state with no way to apply.
  func assertNothingApproved(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.staticTexts["No Approved Fixes"].assertExists(sourceLocation: sourceLocation)
    await app.buttons["approved.apply"].assertHidden(sourceLocation: sourceLocation)
  }

  /// Fails the test unless the toolbar's Apply Fixes button is enabled or disabled.
  func assertToolbarApply(
    isEnabled: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let button = await app.buttons["toolbar.applyApproved"].assertExists(
      sourceLocation: sourceLocation
    )
    #expect(button.isEnabled == isEnabled, sourceLocation: sourceLocation)
  }

  /// Fails the test unless every approved row carries the badge for a fix recorded before.
  func assertRowsMarkedRecorded(sourceLocation: SourceLocation = #_sourceLocation) async {
    let table = await app.outlines["findingsTable.approved"].assertExists(
      sourceLocation: sourceLocation
    )
    for index in 0..<table.outlineRows.count {
      let row = table.outlineRows.element(boundBy: index)
      await row.images["findingsTable.recorded"].assertExists(sourceLocation: sourceLocation)
    }
  }

  /// Selects the approved row at a position and withdraws its approval from the inspector's
  /// More Decisions menu.
  func withdrawApproval(ofRow index: Int) async {
    await ReviewQueueScreen(app: app, table: app.outlines["findingsTable.approved"])
      .selectRow(index)
      .decideFromMoreMenu("unreviewed")
  }

  /// Fails the test unless the page notes that approved fixes were recorded but not sent.
  func assertNotesRecordedFixes(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.descendant(id: "approved.recordedNote").assertExists(sourceLocation: sourceLocation)
  }
}

/// The Apply sheet's first step, reviewing the planned changes.
@MainActor
struct ApplyReviewScreen {
  let app: XCUIApplication

  /// Continues to the backup step.
  func continueToBackUp() async -> ApplyBackUpScreen {
    await app.buttons["apply.continue"].assertExists().click()
    await app.buttons["apply.backUp"].assertExists()
    return ApplyBackUpScreen(app: app)
  }

  /// Makes both backups and applies the batches.
  func backUpAndApply() async -> ApplyBatchesScreen {
    await continueToBackUp().backUp().confirmLogTenBackup().continueToApply().apply()
  }

  /// Closes the sheet with Cancel.
  func cancel() async {
    await app.buttons["apply.close"].assertExists().click()
    await app.buttons["apply.continue"].assertHidden()
  }

  /// Fails the test unless the plan notes fixes recorded before and shows when each operation
  /// was recorded.
  func assertShowsRecordedBefore(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.descendant(id: "apply.recordedNote").assertExists(sourceLocation: sourceLocation)
    await app.descendant(id: "apply.operation.recorded").assertExists(
      sourceLocation: sourceLocation
    )
  }
}

/// The Apply sheet's second step, making the backups.
@MainActor
struct ApplyBackUpScreen {
  let app: XCUIApplication

  /// Backs up the logbook and waits for the backup to be listed.
  @discardableResult
  func backUp() async -> Self {
    await app.buttons["apply.backUp"].assertExists().click()
    await app.descendant(id: "apply.backupDone").assertExists()
    return self
  }

  /// Switches on the acknowledgement of a backup made in LogTen.
  @discardableResult
  func confirmLogTenBackup() async -> Self {
    await app.descendant(id: "apply.confirmsLogTenBackup").assertExists().click()
    return self
  }

  /// Fails the test unless the Continue button is enabled or disabled.
  func assertContinue(isEnabled: Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
    let button = await app.buttons["apply.continue"].assertExists(sourceLocation: sourceLocation)
    #expect(button.isEnabled == isEnabled, sourceLocation: sourceLocation)
  }

  /// Fails the test unless Continue asks before going on with one backup, then cancels.
  func assertAsksBeforeContinuingWithOneBackup(
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await app.buttons["apply.continue"].assertExists(sourceLocation: sourceLocation).click()
    await app.buttons["apply.oneBackup.cancel"].assertExists(sourceLocation: sourceLocation).click()
    await app.buttons["apply.oneBackup.cancel"].assertHidden(sourceLocation: sourceLocation)
  }

  /// Continues to the last step, where the batches are applied.
  func continueToApply() async -> ApplyBatchesScreen {
    await app.buttons["apply.continue"].assertExists().click()
    await app.buttons["apply.apply"].assertExists()
    return ApplyBatchesScreen(app: app)
  }
}

/// The Apply sheet's last step, applying the batches.
@MainActor
struct ApplyBatchesScreen {
  let app: XCUIApplication

  /// The title of the button that applies or records the batches.
  var applyTitle: String {
    get async {
      await app.buttons["apply.apply"].assertExists().label
    }
  }

  /// Applies or records the batches.
  func apply() async -> Self {
    await app.buttons["apply.apply"].assertExists().click()
    return self
  }

  /// Closes the sheet with Cancel.
  func cancel() async {
    await app.buttons["apply.close"].assertExists().click()
    await app.buttons["apply.apply"].assertHidden()
  }

  /// Fails the test unless the apply button is enabled or disabled.
  func assertApply(isEnabled: Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
    let button = await app.buttons["apply.apply"].assertExists(sourceLocation: sourceLocation)
    #expect(button.isEnabled == isEnabled, sourceLocation: sourceLocation)
  }

  /// Closes the sheet on Applied History once applying has finished.
  func showAppliedHistory() async -> AppliedHistoryScreen {
    await app.buttons["apply.showHistory"].assertExists(timeout: ScaledTimeouts.slowElement).click()
    return AppliedHistoryScreen(app: app)
  }

  /// Fails the test unless a batch, by its position, comes to show a status, such as "Verified".
  @discardableResult
  func assertBatch(
    _ index: Int,
    shows status: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async -> Self {
    let batch = await app.descendant(id: "apply.batch.\(index)").assertExists(
      sourceLocation: sourceLocation
    )
    let matches = NSPredicate(format: "value == %@ OR label == %@", status, status)
    if await !batch.waitFor(matches, timeout: ScaledTimeouts.slowElement) {
      let found = batch.text
      Issue.record(
        "Expected batch \(index) to show “\(status)”, found “\(found)”",
        sourceLocation: sourceLocation
      )
    }
    return self
  }
}

/// Audit & Fix ▸ Applied History and its inspector.
@MainActor
struct AppliedHistoryScreen {
  let app: XCUIApplication

  /// The page bar's summary, such as "Nothing applied".
  var summary: String {
    get async {
      await app.descendant(id: "pageBar.summary").assertExists().text
    }
  }

  /// Fails the test unless the page is the empty state.
  func assertNothingApplied(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.staticTexts["Nothing Applied"].assertExists(sourceLocation: sourceLocation)
  }

  /// Selects the batch at a position in the table, newest first.
  @discardableResult
  func selectBatch(_ index: Int) async -> Self {
    let rows = await app.outlines["appliedHistory"].assertExists().outlineRows
    await rows.element(boundBy: index).staticTexts.firstMatch.assertExists().click()
    return self
  }

  /// Fails the test unless the table lists a number of batches.
  func assertBatchCount(_ count: Int, sourceLocation: SourceLocation = #_sourceLocation) async {
    let rows = await app.outlines["appliedHistory"].assertExists(sourceLocation: sourceLocation)
      .outlineRows
    _ = await waitUntil(timeout: ScaledTimeouts.slowElement) { rows.count == count }
    if rows.count != count {
      Issue.record("Expected \(count) batches, found \(rows.count)", sourceLocation: sourceLocation)
    }
  }

  /// Fails the test unless the selected batch's status reads `expected`.
  func assertSelectedStatus(
    _ expected: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let status = await app.descendant(id: "appliedHistory.status").assertExists(
      sourceLocation: sourceLocation
    )
    let matches = NSPredicate(format: "value == %@ OR label == %@", expected, expected)
    if await !status.waitFor(matches, timeout: ScaledTimeouts.slowElement) {
      Issue.record(
        "Expected the status “\(expected)”, found “\(status.text)”",
        sourceLocation: sourceLocation
      )
    }
  }

  /// Fails the test unless the inspector's Revert Batch button is enabled or disabled.
  func assertRevert(isEnabled: Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
    let button = await app.buttons["appliedHistory.revert"].assertExists(
      sourceLocation: sourceLocation
    )
    #expect(button.isEnabled == isEnabled, sourceLocation: sourceLocation)
  }

  /// Reverts the selected batch from the inspector, acknowledging the backup made in LogTen.
  func revertSelectedBatch() async {
    await app.buttons["appliedHistory.revert"].assertExists().click()
    await app.descendant(id: "revert.confirmsLogTenBackup").assertExists().click()
    await app.buttons["revert.confirm"].assertExists().click()
    await app.buttons["revert.confirm"].assertHidden(timeout: ScaledTimeouts.slowElement)
  }

  /// Fails the test unless an applied batch changes a field, selecting each batch in turn.
  func assertAppliedChange(
    to field: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let rows = await app.outlines["appliedHistory"].assertExists(sourceLocation: sourceLocation)
      .outlineRows
    let change = app.descendant(id: "proposedChange.\(field)")
    var isApplied = false
    for index in 0..<rows.count {
      await rows.element(boundBy: index).staticTexts.firstMatch.assertExists().click()
      if await change.wait(timeout: ScaledTimeouts.short) {
        isApplied = true
        break
      }
    }
    if !isApplied {
      Issue.record("No applied batch changes \(field)", sourceLocation: sourceLocation)
    }
  }
}

/// The Apply sheet's Fix in LogTen step: the findings to fix by hand, by entry.
@MainActor
struct FixInLogTenScreen {
  let app: XCUIApplication

  /// The notes the listed findings show.
  var notes: [String] {
    app.staticTexts.matching(identifier: "apply.handFix.note").allElementsBoundByIndex.map(\.text)
  }

  /// The count of findings cleared that the last check reported, such as “1 of 2 findings
  /// cleared.”
  var clearedSummary: String {
    get async {
      await app.descendant(id: "apply.clearedSummary").assertExists(
        timeout: ScaledTimeouts.slowElement
      )
      .text
    }
  }

  /// Audits the logbook again with Check Again.
  @discardableResult
  func checkAgain() async -> Self {
    await app.buttons["apply.checkAgain"].assertExists().click()
    return self
  }

  /// Fails the test unless a listed finding reads as still flagged.
  func assertStillFlagged(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.descendant(id: "apply.handFix.stillFlagged").assertExists(
      sourceLocation: sourceLocation
    )
  }

  /// Closes the sheet with Done.
  func done() async {
    await app.buttons["apply.close"].assertExists().click()
    await app.buttons["apply.checkAgain"].assertHidden()
  }
}
