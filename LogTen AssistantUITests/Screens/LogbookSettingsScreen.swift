import XCTest
import XCUITestKit

/// The Logbook Settings sheet.
@MainActor
struct LogbookSettingsScreen {
  /// How long a table has to settle after scrolling before its rows are checked again.
  private static let scrollSettleTime: TimeInterval = 0.5

  /// The identifiers of the pages, in the order of their tabs.
  private static let pages = ["pilot", "customFields", "aircraft", "rules"]

  let app: XCUIApplication

  private var sheet: XCUIElement { app.sheets.firstMatch }

  /// The Rules page's outline of built-in rules.
  private var rulesTable: XCUIElement { app.descendant(id: "rulesSettings.table") }

  /// The identifier of the selected page, such as `rules`.
  var page: String? {
    Self.pages.first { tab(for: $0).isSelected }
  }

  /// Fails the test unless the sheet is showing.
  func assertShown(file: StaticString = #filePath, line: UInt = #line) {
    sheet.assertExists(file: file, line: line)
  }

  /// Fails the test unless the sheet has closed.
  func assertClosed(file: StaticString = #filePath, line: UInt = #line) {
    sheet.assertHidden(file: file, line: line)
  }

  /// Fails the test unless the sheet shows the Custom Fields picker for a role, by the role's
  /// identifier, such as `night_full_stops`.
  func assertShowsFieldPicker(
    for role: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    app.descendant(id: "customFields.role.\(role)").assertExists(file: file, line: line)
  }

  /// Shows a page by its identifier, such as `rules`.
  @discardableResult
  func choosePage(_ page: String) -> Self {
    tab(for: page).assertExists().click()
    return self
  }

  /// Chooses a field for a role, by the role's identifier and the field's title.
  @discardableResult
  func mapField(role: String, to field: String) -> Self {
    app.descendant(id: "customFields.role.\(role)").assertExists().click()
    app.menuItems[field].assertExists().click()
    return self
  }

  /// Expands a category of consistency checks, by the category's identifier, such as `times`.
  @discardableResult
  func expandChecks(_ category: String) -> Self {
    let id = "rulesSettings.category.\(category)"
    reveal(app.descendant(id: id), in: rulesTable).assertExists()
    let row = rulesTable.outlineRows.containing(.any, identifier: id).firstMatch
    row.disclosureTriangles.firstMatch.assertExists().click()
    return self
  }

  /// Switches a rule or check on or off, by its identifier, such as `no_proficiency_check`.
  @discardableResult
  func setRule(_ rule: String, on isOn: Bool) -> Self {
    let checkbox = reveal(app.descendant(id: "rulesSettings.rule.\(rule)"), in: rulesTable)
    if checkbox.assertExists().isOn != isOn { checkbox.click() }
    return self
  }

  /// Switches the airplane instrument rating on or off.
  @discardableResult
  func setAirplaneInstrumentRating(on isOn: Bool) -> Self {
    setCheckbox(id: "pilot.instrument.airplane", on: isOn)
  }

  /// Fails the test unless a rule's switch is in a state.
  func assertRule(
    _ rule: String,
    isOn: Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let toggle = app.descendant(id: "rulesSettings.rule.\(rule)").assertExists(
      file: file,
      line: line
    )
    XCTAssertEqual(toggle.isOn, isOn, file: file, line: line)
  }

  /// Fails the test unless the aircraft's "Ignore unmatched ADS-B activity" setting is in a state,
  /// found by opening its settings, which it closes again.
  func assertAircraftIgnoresUnmatched(
    _ registration: String,
    isOn: Bool,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let row = app.descendant(id: "aircraftSettings.\(registration)")
    row.assertExists(file: file, line: line)
    row.doubleClick()
    let toggle = app.descendant(id: "aircraftSettings.ignoresUnmatched").assertExists(
      file: file,
      line: line
    )
    XCTAssertEqual(toggle.isOn, isOn, file: file, line: line)
    app.buttons["aircraftSettings.done"].assertExists(file: file, line: line).click()
  }

  /// Fails the test unless Rules ▸ Places & Tolerances lists no place as not an airport that
  /// matches an identifier.
  func assertNonAirportPlaces(
    doNotInclude identifier: String,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    choosePage("rules")
    let section = app.descendant(id: "rulesSettings.section.places_and_tolerances")
    section.assertExists(file: file, line: line)
    section.click()
    let field = app.descendant(id: "rulesSettings.nonAirportPlaces")
    field.assertExists(file: file, line: line)
    XCTAssertFalse(
      "\(field.value ?? "")".contains(identifier),
      "Found “\(identifier)” in “\(field.value ?? "")”",
      file: file,
      line: line
    )
  }

  /// Saves the settings and closes the sheet.
  func done() {
    app.buttons["logbookSettings.done"].assertExists().click()
    assertClosed()
  }

  /// Discards the settings and closes the sheet.
  func cancel() {
    app.buttons["logbookSettings.cancel"].assertExists().click()
    assertClosed()
  }

  private func tab(for page: String) -> XCUIElement {
    app.descendant(id: "logbookSettings.page.\(page)")
  }

  private func setCheckbox(id: String, on isOn: Bool) -> Self {
    let checkbox = reveal(app.descendant(id: id)).assertExists()
    if checkbox.isOn != isOn { checkbox.click() }
    return self
  }

  /// Scrolls the page until the element exists and lies within it.
  private func reveal(_ element: XCUIElement) -> XCUIElement {
    let page = sheet.scrollViews.firstMatch
    for _ in 0..<10 where !(element.exists && page.frame.contains(element.frame)) {
      page.scroll(byDeltaX: 0, deltaY: -300)
    }
    return element
  }

  /// Scrolls a table until the element can be clicked, first giving rows that are still
  /// expanding time to lay out.
  private func reveal(_ element: XCUIElement, in table: XCUIElement) -> XCUIElement {
    guard !element.waitUntilHittable() else { return element }
    for _ in 0..<10 where !element.waitUntilHittable(timeout: Self.scrollSettleTime) {
      table.scroll(byDeltaX: 0, deltaY: -300)
    }
    return element
  }
}
