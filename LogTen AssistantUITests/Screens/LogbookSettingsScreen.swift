import Testing
import XCUIAutomation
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
  func assertShown(sourceLocation: SourceLocation = #_sourceLocation) async {
    await sheet.assertExists(sourceLocation: sourceLocation)
  }

  /// Fails the test unless the sheet has closed.
  func assertClosed(sourceLocation: SourceLocation = #_sourceLocation) async {
    await sheet.assertHidden(sourceLocation: sourceLocation)
  }

  /// Fails the test unless the sheet shows the Custom Fields picker for a role, by the role's
  /// identifier, such as `night_full_stops`.
  func assertShowsFieldPicker(
    for role: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await app.descendant(id: "customFields.role.\(role)").assertExists(
      sourceLocation: sourceLocation
    )
  }

  /// Shows a page by its identifier, such as `rules`.
  @discardableResult
  func choosePage(_ page: String) async -> Self {
    await tab(for: page).assertExists().click()
    return self
  }

  /// Chooses a field for a role, by the role's identifier and the field's title.
  @discardableResult
  func mapField(role: String, to field: String) async -> Self {
    await app.descendant(id: "customFields.role.\(role)").assertExists().click()
    await app.menuItems[field].assertExists().click()
    return self
  }

  /// Expands a category of consistency checks, by the category's identifier, such as `times`.
  @discardableResult
  func expandChecks(_ category: String) async -> Self {
    let id = "rulesSettings.category.\(category)"
    await reveal(app.descendant(id: id), in: rulesTable).assertExists()
    let row = rulesTable.outlineRows.containing(.any, identifier: id).firstMatch
    await row.disclosureTriangles.firstMatch.assertExists().click()
    return self
  }

  /// Switches a rule or check on or off, by its identifier, such as `no_proficiency_check`.
  @discardableResult
  func setRule(_ rule: String, on isOn: Bool) async -> Self {
    let checkbox = await reveal(app.descendant(id: "rulesSettings.rule.\(rule)"), in: rulesTable)
    if await checkbox.assertExists().isOn != isOn { checkbox.click() }
    return self
  }

  /// Switches the airplane instrument rating on or off.
  @discardableResult
  func setAirplaneInstrumentRating(on isOn: Bool) async -> Self {
    await setCheckbox(id: "pilot.instrument.airplane", on: isOn)
  }

  /// Fails the test unless a rule's switch is in a state.
  func assertRule(
    _ rule: String,
    isOn: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let toggle = await app.descendant(id: "rulesSettings.rule.\(rule)").assertExists(
      sourceLocation: sourceLocation
    )
    #expect(toggle.isOn == isOn, sourceLocation: sourceLocation)
  }

  /// Fails the test unless the aircraft's "Ignore unmatched ADS-B activity" setting is in a state,
  /// found by opening its settings, which it closes again.
  func assertAircraftIgnoresUnmatched(
    _ registration: String,
    isOn: Bool,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let row = app.descendant(id: "aircraftSettings.\(registration)")
    await row.assertExists(sourceLocation: sourceLocation)
    row.doubleClick()
    let toggle = await app.descendant(id: "aircraftSettings.ignoresUnmatched").assertExists(
      sourceLocation: sourceLocation
    )
    #expect(toggle.isOn == isOn, sourceLocation: sourceLocation)
    await app.buttons["aircraftSettings.done"].assertExists(sourceLocation: sourceLocation).click()
  }

  /// Fails the test unless Rules ▸ Places & Tolerances lists no place as not an airport that
  /// matches an identifier.
  func assertNonAirportPlaces(
    doNotInclude identifier: String,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    await choosePage("rules")
    let section = app.descendant(id: "rulesSettings.section.places_and_tolerances")
    await section.assertExists(sourceLocation: sourceLocation)
    section.click()
    let field = app.descendant(id: "rulesSettings.nonAirportPlaces")
    await field.assertExists(sourceLocation: sourceLocation)
    #expect(
      !("\(field.value ?? "")".contains(identifier)),
      "Found “\(identifier)” in “\(field.value ?? "")”",
      sourceLocation: sourceLocation
    )
  }

  /// Saves the settings and closes the sheet.
  func done() async {
    await app.buttons["logbookSettings.done"].assertExists().click()
    await assertClosed()
  }

  /// Discards the settings and closes the sheet.
  func cancel() async {
    await app.buttons["logbookSettings.cancel"].assertExists().click()
    await assertClosed()
  }

  private func tab(for page: String) -> XCUIElement {
    app.descendant(id: "logbookSettings.page.\(page)")
  }

  private func setCheckbox(id: String, on isOn: Bool) async -> Self {
    let checkbox = await reveal(app.descendant(id: id)).assertExists()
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
  private func reveal(_ element: XCUIElement, in table: XCUIElement) async -> XCUIElement {
    guard await !element.waitUntilHittable() else { return element }
    for _ in 0..<10 {
      if await element.waitUntilHittable(timeout: Self.scrollSettleTime) { break }
      table.scroll(byDeltaX: 0, deltaY: -300)
    }
    return element
  }
}
