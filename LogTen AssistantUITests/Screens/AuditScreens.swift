import XCTest
import XCUITestKit

/// Audit & Fix ▸ Data Sources.
@MainActor
struct DataSourcesScreen {
  let app: XCUIApplication

  /// The status line the last data task left.
  var status: String {
    app.descendant(id: "dataSources.status").assertExists().text
  }

  /// Syncs FlySto with the Sync Now button on the page and waits for the sync, and the audit
  /// after it, to finish.
  @discardableResult
  func syncFlyStoFromPage(file: StaticString = #filePath, line: UInt = #line) -> Self {
    startFlyStoSync(file: file, line: line)
    assertStatus(beginsWith: "Synced", file: file, line: line)
    app.descendant(id: "toolbar.activity").assertHidden(file: file, line: line)
    return self
  }

  /// Clicks the Sync Now button on the page without waiting for the sync to succeed.
  func startFlyStoSync(file: StaticString = #filePath, line: UInt = #line) {
    let button = app.buttons["dataSources.syncFlySto"].assertExists(file: file, line: line)
    if !button.waitFor(NSPredicate(format: "isEnabled == true"), timeout: ScaledTimeouts.short) {
      XCTFail("The Sync Now button never became enabled", file: file, line: line)
    }
    button.click()
  }

  /// Fails the test unless the Sync Now button is enabled.
  func assertCanSyncFlySto(file: StaticString = #filePath, line: UInt = #line) {
    let button = app.buttons["dataSources.syncFlySto"].assertExists(file: file, line: line)
    let isEnabled = NSPredicate(format: "isEnabled == true")
    if !button.waitFor(isEnabled, timeout: ScaledTimeouts.slowElement) {
      XCTFail("The Sync Now button never became enabled", file: file, line: line)
    }
  }

  /// Fails the test unless the status line comes to begin with some text.
  func assertStatus(
    beginsWith prefix: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let status = app.descendant(id: "dataSources.status").assertExists(file: file, line: line)
    let matches = NSPredicate(format: "value BEGINSWITH %@ OR label BEGINSWITH %@", prefix, prefix)
    if !status.waitFor(matches, timeout: ScaledTimeouts.slowElement) {
      XCTFail(
        "Expected a status beginning “\(prefix)”, found “\(self.status)”",
        file: file,
        line: line
      )
    }
  }

  /// Fails the test unless the page is showing.
  func assertShown(file: StaticString = #filePath, line: UInt = #line) {
    app.descendant(id: "dataSources").assertExists(file: file, line: line)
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
    app.descendant(id: "findingInspector.decision").assertExists().text
  }

  /// The title the decision bar's fix button shows.
  var fixButtonTitle: String { app.buttons["decide.fix"].assertExists().label }

  /// The title the decision bar's Keep as Logged button shows.
  var keepButtonTitle: String { app.buttons["decide.keep"].assertExists().label }

  /// The text the note field holds.
  var note: String {
    app.textFields["findingInspector.note"].assertExists().value as? String ?? ""
  }

  /// Selects the finding on an aircraft's flight.
  func selectFinding(onAircraft registration: String) -> Self {
    let cell = table.staticTexts.matching(NSPredicate(format: "value == %@", registration))
      .firstMatch
    cell.assertExists().click()
    return self
  }

  /// Chooses one of the selected finding's correction options from the inspector's pop-up
  /// menu, by its position.
  @discardableResult
  func chooseCorrection(_ index: Int) -> Self {
    app.popUpButtons["findingInspector.correctionOptions"].assertExists().click()
    app.menuItems["findingInspector.correctionOption.\(index)"].assertExists().click()
    return self
  }

  /// Fails the test unless the inspector's account of how several selected findings would be
  /// fixed includes a line.
  func assertFixBreakdown(
    includes text: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    app.staticTexts
      .matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text))
      .firstMatch
      .assertExists(file: file, line: line)
  }

  /// Clicks the decision bar's fix button: Mark for Correction, Fix in LogTen, Mark to Fix, or
  /// Mark as Unreviewed once the selection is marked.
  @discardableResult
  func fix() -> Self {
    app.buttons["decide.fix"].assertExists().click()
    return self
  }

  /// Clicks the decision bar's Keep as Logged button, or Mark as Unreviewed once the selection
  /// is kept.
  @discardableResult
  func keep() -> Self {
    app.buttons["decide.keep"].assertExists().click()
    return self
  }

  /// Selects a finding by its position in the table.
  @discardableResult
  func selectRow(_ index: Int) -> Self {
    rows.element(boundBy: index).staticTexts.firstMatch.assertExists().click()
    return self
  }

  /// Adds a row to the selection, or removes it, with a Command-click.
  @discardableResult
  func toggleRow(_ index: Int) -> Self {
    XCUIElement.perform(withKeyModifiers: .command) {
      rows.element(boundBy: index).staticTexts.firstMatch.assertExists().click()
    }
    return self
  }

  /// Fails the test unless the decision badge on the row at a position comes to read a name,
  /// such as "Kept as Logged".
  func assertDecisionBadge(
    ofRow index: Int,
    is name: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let row = rows.element(boundBy: index)
    let badge = row.images["findingsTable.decision"].assertExists(file: file, line: line)
    if !badge.waitFor(NSPredicate(format: "label == %@", name)) {
      XCTFail(
        "Expected row \(index) to read “\(name)”, found “\(badge.label)”",
        file: file,
        line: line
      )
    }
  }

  /// Fails the test unless the table is on screen.
  func assertShowsTable(file: StaticString = #filePath, line: UInt = #line) {
    table.assertExists(file: file, line: line)
  }

  /// Fails the test unless the table has been replaced by an empty state.
  func assertShowsNoTable(file: StaticString = #filePath, line: UInt = #line) {
    table.assertHidden(file: file, line: line)
  }

  /// Clicks Show Data Sources on the empty state a comparison queue without evidence shows.
  func showDataSourcesFromEmptyState() -> DataSourcesScreen {
    app.buttons["emptyQueue.dataSources"].assertExists().click()
    return DataSourcesScreen(app: app)
  }

  /// Fails the test unless the empty state offering Data Sources is showing.
  func assertOffersDataSources(file: StaticString = #filePath, line: UInt = #line) {
    app.buttons["emptyQueue.dataSources"].assertExists(file: file, line: line)
  }

  /// Clicks Show All Flights on the empty state a recent scope leaves.
  func showAllFlights() {
    app.buttons["emptyQueue.showAllFlights"].assertExists().click()
  }

  /// Records a decision from the More Decisions menu, such as `needs_evidence`.
  @discardableResult
  func decideFromMoreMenu(_ decision: String) -> Self {
    app.descendant(id: "findingInspector.moreDecisions").assertExists().click()
    app.menuItems["decide.\(decision)"].assertExists().click()
    return self
  }

  /// Types a note into the inspector and commits it.
  @discardableResult
  func typeNote(_ text: String) -> Self {
    let note = app.textFields["findingInspector.note"].assertExists()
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
  func fixWithSpace(file: StaticString = #filePath, line: UInt = #line) -> Self {
    awaitKeyboardFocus(file: file, line: line)
    app.typeKey(" ", modifierFlags: [])
    return self
  }

  /// Shows the inspector with Return.
  @discardableResult
  func showInspectorWithReturn(file: StaticString = #filePath, line: UInt = #line) -> Self {
    awaitKeyboardFocus(file: file, line: line)
    app.typeKey(.return, modifierFlags: [])
    return self
  }

  /// Waits for the table to take keyboard focus, which the table's key handlers need.
  private func awaitKeyboardFocus(file: StaticString, line: UInt) {
    if !table.waitFor(NSPredicate(format: "hasKeyboardFocus == true")) {
      XCTFail("The findings table never took keyboard focus", file: file, line: line)
    }
  }

  /// Fails the test unless the finding inspector is on screen or hidden.
  func assertInspector(
    isShown: Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let inspector = app.descendant(id: "findingInspector")
    if isShown {
      inspector.assertExists(file: file, line: line)
    } else {
      inspector.assertHidden(file: file, line: line)
    }
  }

  /// Fails the test unless the inspector proposes changing a field.
  func assertProposesChange(
    to field: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    app.descendant(id: "proposedChange.\(field)").assertExists(file: file, line: line)
  }
}

/// Audit & Fix ▸ Approved.
@MainActor
struct ApprovedScreen {
  let app: XCUIApplication

  /// Opens the Apply sheet and waits for its plan.
  func applyApprovedFixes() -> ApplyReviewScreen {
    app.buttons["approved.apply"].assertExists().click()
    app.buttons["apply.continue"].assertExists()
    return ApplyReviewScreen(app: app)
  }

  /// Opens the Apply sheet with the toolbar button and waits for its plan.
  func applyApprovedFixesFromToolbar() -> ApplyReviewScreen {
    app.buttons["toolbar.applyApproved"].assertExists().click()
    app.buttons["apply.continue"].assertExists()
    return ApplyReviewScreen(app: app)
  }

  /// Opens the Apply sheet with the toolbar button when only hand fixes are marked, and waits
  /// for its Fix in LogTen list.
  func fixInLogTenFromToolbar() -> FixInLogTenScreen {
    app.buttons["toolbar.applyApproved"].assertExists().click()
    app.buttons["apply.checkAgain"].assertExists()
    return FixInLogTenScreen(app: app)
  }

  /// Fails the test unless the page is the empty state with no way to apply.
  func assertNothingApproved(file: StaticString = #filePath, line: UInt = #line) {
    app.staticTexts["No Approved Fixes"].assertExists(file: file, line: line)
    app.buttons["approved.apply"].assertHidden(file: file, line: line)
  }

  /// Fails the test unless the toolbar's Apply Fixes button is enabled or disabled.
  func assertToolbarApply(
    isEnabled: Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let button = app.buttons["toolbar.applyApproved"].assertExists(file: file, line: line)
    XCTAssertEqual(button.isEnabled, isEnabled, file: file, line: line)
  }

  /// Fails the test unless every approved row carries the badge for a fix recorded before.
  func assertRowsMarkedRecorded(file: StaticString = #filePath, line: UInt = #line) {
    let table = app.outlines["findingsTable.approved"].assertExists(file: file, line: line)
    for index in 0..<table.outlineRows.count {
      let row = table.outlineRows.element(boundBy: index)
      row.images["findingsTable.recorded"].assertExists(file: file, line: line)
    }
  }

  /// Selects the approved row at a position and withdraws its approval from the inspector's
  /// More Decisions menu.
  func withdrawApproval(ofRow index: Int) {
    ReviewQueueScreen(app: app, table: app.outlines["findingsTable.approved"])
      .selectRow(index)
      .decideFromMoreMenu("unreviewed")
  }

  /// Fails the test unless the page notes that approved fixes were recorded but not sent.
  func assertNotesRecordedFixes(file: StaticString = #filePath, line: UInt = #line) {
    app.descendant(id: "approved.recordedNote").assertExists(file: file, line: line)
  }
}

/// The Apply sheet's first step, reviewing the planned changes.
@MainActor
struct ApplyReviewScreen {
  let app: XCUIApplication

  /// Continues to the backup step.
  func continueToBackUp() -> ApplyBackUpScreen {
    app.buttons["apply.continue"].assertExists().click()
    app.buttons["apply.backUp"].assertExists()
    return ApplyBackUpScreen(app: app)
  }

  /// Makes both backups and applies the batches.
  func backUpAndApply() -> ApplyBatchesScreen {
    continueToBackUp().backUp().confirmLogTenBackup().continueToApply().apply()
  }

  /// Closes the sheet with Cancel.
  func cancel() {
    app.buttons["apply.close"].assertExists().click()
    app.buttons["apply.continue"].assertHidden()
  }

  /// Fails the test unless the plan notes fixes recorded before and shows when each operation
  /// was recorded.
  func assertShowsRecordedBefore(file: StaticString = #filePath, line: UInt = #line) {
    app.descendant(id: "apply.recordedNote").assertExists(file: file, line: line)
    app.descendant(id: "apply.operation.recorded").assertExists(file: file, line: line)
  }
}

/// The Apply sheet's second step, making the backups.
@MainActor
struct ApplyBackUpScreen {
  let app: XCUIApplication

  /// Backs up the logbook and waits for the backup to be listed.
  @discardableResult
  func backUp() -> Self {
    app.buttons["apply.backUp"].assertExists().click()
    app.descendant(id: "apply.backupDone").assertExists()
    return self
  }

  /// Switches on the acknowledgement of a backup made in LogTen.
  @discardableResult
  func confirmLogTenBackup() -> Self {
    app.descendant(id: "apply.confirmsLogTenBackup").assertExists().click()
    return self
  }

  /// Fails the test unless the Continue button is enabled or disabled.
  func assertContinue(isEnabled: Bool, file: StaticString = #filePath, line: UInt = #line) {
    let button = app.buttons["apply.continue"].assertExists(file: file, line: line)
    XCTAssertEqual(button.isEnabled, isEnabled, file: file, line: line)
  }

  /// Fails the test unless Continue asks before going on with one backup, then cancels.
  func assertAsksBeforeContinuingWithOneBackup(
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    app.buttons["apply.continue"].assertExists(file: file, line: line).click()
    app.buttons["apply.oneBackup.cancel"].assertExists(file: file, line: line).click()
    app.buttons["apply.oneBackup.cancel"].assertHidden(file: file, line: line)
  }

  /// Continues to the last step, where the batches are applied.
  func continueToApply() -> ApplyBatchesScreen {
    app.buttons["apply.continue"].assertExists().click()
    app.buttons["apply.apply"].assertExists()
    return ApplyBatchesScreen(app: app)
  }
}

/// The Apply sheet's last step, applying the batches.
@MainActor
struct ApplyBatchesScreen {
  let app: XCUIApplication

  /// The title of the button that applies or records the batches.
  var applyTitle: String {
    app.buttons["apply.apply"].assertExists().label
  }

  /// Applies or records the batches.
  func apply() -> Self {
    app.buttons["apply.apply"].assertExists().click()
    return self
  }

  /// Closes the sheet with Cancel.
  func cancel() {
    app.buttons["apply.close"].assertExists().click()
    app.buttons["apply.apply"].assertHidden()
  }

  /// Fails the test unless the apply button is enabled or disabled.
  func assertApply(isEnabled: Bool, file: StaticString = #filePath, line: UInt = #line) {
    let button = app.buttons["apply.apply"].assertExists(file: file, line: line)
    XCTAssertEqual(button.isEnabled, isEnabled, file: file, line: line)
  }

  /// Closes the sheet on Applied History once applying has finished.
  func showAppliedHistory() -> AppliedHistoryScreen {
    app.buttons["apply.showHistory"].assertExists(timeout: ScaledTimeouts.slowElement).click()
    return AppliedHistoryScreen(app: app)
  }

  /// Fails the test unless a batch, by its position, comes to show a status, such as "Verified".
  @discardableResult
  func assertBatch(
    _ index: Int,
    shows status: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) -> Self {
    let batch = app.descendant(id: "apply.batch.\(index)").assertExists(file: file, line: line)
    let matches = NSPredicate(format: "value == %@ OR label == %@", status, status)
    if !batch.waitFor(matches, timeout: ScaledTimeouts.slowElement) {
      let found = batch.text
      XCTFail(
        "Expected batch \(index) to show “\(status)”, found “\(found)”",
        file: file,
        line: line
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
    app.descendant(id: "pageBar.summary").assertExists().text
  }

  /// Fails the test unless the page is the empty state.
  func assertNothingApplied(file: StaticString = #filePath, line: UInt = #line) {
    app.staticTexts["Nothing Applied"].assertExists(file: file, line: line)
  }

  /// Selects the batch at a position in the table, newest first.
  @discardableResult
  func selectBatch(_ index: Int) -> Self {
    let rows = app.outlines["appliedHistory"].assertExists().outlineRows
    rows.element(boundBy: index).staticTexts.firstMatch.assertExists().click()
    return self
  }

  /// Fails the test unless the table lists a number of batches.
  func assertBatchCount(_ count: Int, file: StaticString = #filePath, line: UInt = #line) {
    let rows = app.outlines["appliedHistory"].assertExists(file: file, line: line).outlineRows
    let deadline = Date.now.addingTimeInterval(ScaledTimeouts.slowElement)
    while rows.count != count, Date.now < deadline {
      RunLoop.current.run(until: .now.addingTimeInterval(0.2))
    }
    if rows.count != count {
      XCTFail("Expected \(count) batches, found \(rows.count)", file: file, line: line)
    }
  }

  /// Fails the test unless the selected batch's status reads `expected`.
  func assertSelectedStatus(
    _ expected: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let status = app.descendant(id: "appliedHistory.status").assertExists(file: file, line: line)
    let matches = NSPredicate(format: "value == %@ OR label == %@", expected, expected)
    if !status.waitFor(matches, timeout: ScaledTimeouts.slowElement) {
      XCTFail("Expected the status “\(expected)”, found “\(status.text)”", file: file, line: line)
    }
  }

  /// Fails the test unless the inspector's Revert Batch button is enabled or disabled.
  func assertRevert(isEnabled: Bool, file: StaticString = #filePath, line: UInt = #line) {
    let button = app.buttons["appliedHistory.revert"].assertExists(file: file, line: line)
    XCTAssertEqual(button.isEnabled, isEnabled, file: file, line: line)
  }

  /// Reverts the selected batch from the inspector, acknowledging the backup made in LogTen.
  func revertSelectedBatch() {
    app.buttons["appliedHistory.revert"].assertExists().click()
    app.descendant(id: "revert.confirmsLogTenBackup").assertExists().click()
    app.buttons["revert.confirm"].assertExists().click()
    app.buttons["revert.confirm"].assertHidden(timeout: ScaledTimeouts.slowElement)
  }

  /// Fails the test unless an applied batch changes a field, selecting each batch in turn.
  func assertAppliedChange(
    to field: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let rows = app.outlines["appliedHistory"].assertExists(file: file, line: line).outlineRows
    let change = app.descendant(id: "proposedChange.\(field)")
    let isApplied = (0..<rows.count).contains { index in
      rows.element(boundBy: index).staticTexts.firstMatch.assertExists().click()
      return change.waitForExistence(timeout: ScaledTimeouts.short)
    }
    if !isApplied { XCTFail("No applied batch changes \(field)", file: file, line: line) }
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
    app.descendant(id: "apply.clearedSummary").assertExists(timeout: ScaledTimeouts.slowElement)
      .text
  }

  /// Audits the logbook again with Check Again.
  @discardableResult
  func checkAgain() -> Self {
    app.buttons["apply.checkAgain"].assertExists().click()
    return self
  }

  /// Fails the test unless a listed finding reads as still flagged.
  func assertStillFlagged(file: StaticString = #filePath, line: UInt = #line) {
    app.descendant(id: "apply.handFix.stillFlagged").assertExists(file: file, line: line)
  }

  /// Closes the sheet with Done.
  func done() {
    app.buttons["apply.close"].assertExists().click()
    app.buttons["apply.checkAgain"].assertHidden()
  }
}
