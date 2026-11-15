import ApplicationServices

/// LogTen's main window, read and driven through the Accessibility API.
nonisolated struct LogTenWindow {
  private static let messagingTimeoutSeconds: Float = 5
  private static let logbookTab = "Logbook"
  private static let allEntries = "All Entries"
  private static let searchFieldSubrole = "AXSearchField"
  private static let cancelButtonAttribute = "AXCancelButton"

  private let window: AXUIElement

  /// The flight list the window shows, if it shows one.
  var flightList: LogTenFlightList? {
    window.descendants { $0.role == kAXTableRole }
      .map(LogTenFlightList.init(table:))
      .max { $0.titledColumnCount < $1.titledColumnCount }
      .flatMap { $0.titledColumnCount > 0 ? $0 : nil }
  }

  /// Reads LogTen's main window, or returns `nil` if it has none or the app can't be read.
  init?(processIdentifier: pid_t) {
    let app = AXUIElementCreateApplication(processIdentifier)
    AXUIElementSetMessagingTimeout(app, Self.messagingTimeoutSeconds)
    let windows: [AXUIElement] = app.value(of: kAXWindowsAttribute) ?? []
    guard let window = app.element(kAXMainWindowAttribute) ?? windows.first else { return nil }
    self.window = window
  }

  /// Lists every flight: switches to the Logbook tab, selects All Entries and clears the search.
  func showAllFlights() {
    if flightList == nil { showLogbookTab() }
    showAllEntries()
    clearSearch()
  }

  private func showLogbookTab() {
    let buttons = window.descendants { $0.role == kAXToolbarRole }.first?.children ?? []
    (buttons.first { $0.title == Self.logbookTab } ?? buttons.first)?.perform(kAXPressAction)
  }

  private func showAllEntries() {
    guard let sidebar = window.descendants(where: { $0.role == kAXOutlineRole }).first,
      let row = sidebar.rows.first(where: { $0.staticTexts.contains(Self.allEntries) })
    else { return }
    sidebar.set(kAXSelectedRowsAttribute, to: [row] as CFArray)
  }

  private func clearSearch() {
    guard let field = window.descendants(where: { $0.subrole == Self.searchFieldSubrole }).first,
      field.text?.isEmpty == false
    else { return }
    if let cancel = field.element(Self.cancelButtonAttribute) {
      cancel.perform(kAXPressAction)
    } else {
      field.set(kAXValueAttribute, to: "" as CFString)
      field.perform(kAXConfirmAction)
    }
  }
}

/// LogTen's list of flights.
nonisolated struct LogTenFlightList {
  /// The column titles whose cells identify a flight.
  private static let identifyingColumns: Set<String> = [
    "Date", "Aircraft ID", "From", "To", "Out", "In"
  ]
  private static let aircraftColumn = "Aircraft ID"

  private let table: AXUIElement

  /// The column titles, in order; untitled columns are empty.
  private let columnTitles: [String]

  /// The number of columns with a title, which tells the flight list from the totals row below it.
  var titledColumnCount: Int { columnTitles.count { !$0.isEmpty } }

  /// The number of flights listed.
  var rowCount: Int { table.rows.count }

  init(table: AXUIElement) {
    self.table = table
    columnTitles = table.element(kAXHeaderAttribute)?.children.map { $0.title ?? "" } ?? []
  }

  /**
   The texts of some rows' identifying cells, or of all their cells if the columns can't be told
   apart, by row index. Each row takes a round trip to LogTen, so callers read the rows a flight
   is likely in first. A row whose Aircraft ID isn't `registration` is left out unread.
   */
  func rowTexts(at indices: some Sequence<Int>, registration: String?) -> [Int: [String]] {
    let rows = table.rows
    let identifying = columnTitles.indices.filter {
      Self.identifyingColumns.contains(columnTitles[$0])
    }
    let aircraftColumn = columnTitles.firstIndex(of: Self.aircraftColumn)
    var texts = [Int: [String]]()
    for index in indices where rows.indices.contains(index) {
      let cells = rows[index].children
      if let registration, let aircraftColumn, cells.indices.contains(aircraftColumn),
        cells[aircraftColumn].text != registration
      {
        continue
      }
      let wanted = identifying.isEmpty ? Array(cells.indices) : identifying
      texts[index] = wanted.filter(cells.indices.contains).compactMap { cells[$0].text }
    }
    return texts
  }

  /// Selects a row and scrolls it to the middle of the list.
  func select(row index: Int) {
    let rows = table.rows
    guard rows.indices.contains(index) else { return }
    table.set(kAXSelectedRowsAttribute, to: [rows[index]] as CFArray)
    scroll(toRow: index, of: rows.count)
  }

  private func scroll(toRow index: Int, of count: Int) {
    let visibleCount = (table.value(of: kAXVisibleRowsAttribute) as [AXUIElement]?)?.count ?? 0
    guard count > visibleCount,
      let scrollBar = table.element(kAXParentAttribute)?.element(kAXVerticalScrollBarAttribute)
    else { return }
    let top = Double(index) - Double(visibleCount) / 2
    let fraction = min(max(top / Double(count - visibleCount), 0), 1)
    scrollBar.set(kAXValueAttribute, to: fraction as CFNumber)
  }
}
