import AppKit
import ApplicationServices
import LogbookModel
import LogbookStore

/**
 Shows a flight in LogTen: brings LogTen forward and selects the flight in its list.

 LogTen offers no way for another app to open a flight, so this drives its flight list through
 the Accessibility API, which the user must allow LogTen Assistant to use.
 */
enum LogTenFlightRevealer {
  nonisolated private static let windowTimeout = Duration.seconds(15)
  nonisolated private static let pollInterval = Duration.milliseconds(250)
  nonisolated private static let listSettleDelay = Duration.milliseconds(500)
  private static let trustedCheckPromptOption = "AXTrustedCheckOptionPrompt"

  /**
   Brings LogTen forward, launching it if needed, and selects a flight in its list.

   - Parameters:
     - flight: The flight to show.
     - flights: The logbook's flights, to estimate where LogTen lists the flight.
     - timeZone: The pilot's time zone, for the date and times LogTen may show in local time.
   */
  static func reveal(_ flight: Flight, among flights: [Flight], timeZone: TimeZone) async
    -> Outcome
  {
    guard let logTen = await openLogTen() else { return .logTenMissing }
    guard isTrusted() else { return .needsPermission }
    let search = FlightSearch(
      matcher: LogTenRowMatcher(flight: flight, timeZone: timeZone),
      position: LogTenListPosition(of: flight, among: flights)
    )
    let processIdentifier = logTen.processIdentifier
    return await Task.detached { await reveal(search, inProcess: processIdentifier) }.value
  }

  private static func openLogTen() async -> NSRunningApplication? {
    guard
      let url = NSWorkspace.shared.urlForApplication(
        withBundleIdentifier: LogTenModel.bundleIdentifier
      )
    else { return nil }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    return try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
  }

  private static func isTrusted() -> Bool {
    AXIsProcessTrustedWithOptions([trustedCheckPromptOption: true] as CFDictionary)
  }

  nonisolated private static func reveal(_ search: FlightSearch, inProcess id: pid_t) async
    -> Outcome
  {
    guard let window = await window(ofProcess: id) else { return .notFound }
    if window.showLogbookTab() { try? await Task.sleep(for: listSettleDelay) }
    await waitForFlightList(in: window)
    if search.select(in: window) { return .revealed }
    window.showAllFlights()
    try? await Task.sleep(for: listSettleDelay)
    return search.select(in: window) ? .revealed : .notFound
  }

  /// LogTen's main window, waiting while LogTen launches and opens it.
  nonisolated private static func window(ofProcess id: pid_t) async -> LogTenWindow? {
    let clock = ContinuousClock()
    let deadline = clock.now + windowTimeout
    while clock.now < deadline {
      if let window = LogTenWindow(processIdentifier: id) { return window }
      try? await Task.sleep(for: pollInterval)
    }
    return nil
  }

  /// Waits while LogTen opens its logbook, until the window shows a flight list.
  nonisolated private static func waitForFlightList(in window: LogTenWindow) async {
    let clock = ContinuousClock()
    let deadline = clock.now + windowTimeout
    while window.flightList == nil, clock.now < deadline {
      try? await Task.sleep(for: pollInterval)
    }
  }

  /// What showing a flight came to.
  enum Outcome: Sendable {
    /// LogTen shows the flight selected.
    case revealed

    /// LogTen is in front, but LogTen Assistant isn't allowed to use the Accessibility API. The
    /// system has asked the user to allow it.
    case needsPermission

    /// LogTen is in front, but its list doesn't show the flight.
    case notFound

    /// LogTen isn't installed.
    case logTenMissing
  }
}

/// A flight to find in LogTen's list: how to recognize its row, and where to look first.
nonisolated private struct FlightSearch: Sendable {
  let matcher: LogTenRowMatcher
  let position: LogTenListPosition

  /// Selects the flight in the window's list, returning whether it was found.
  func select(in window: LogTenWindow) -> Bool {
    guard let list = window.flightList, let row = row(in: list) else { return false }
    list.select(row: row)
    return true
  }

  /// The flight's row, read where the flight likely is first and then everywhere.
  private func row(in list: LogTenFlightList) -> Int? {
    let likely = position.likelyRows(inListOf: list.rowCount)
    return match(in: list, rows: likely) ?? match(in: list, rows: 0..<list.rowCount)
  }

  private func match(in list: LogTenFlightList, rows: some Sequence<Int>) -> Int? {
    matcher.bestMatch(in: list.rowTexts(at: rows, registration: matcher.registration))
  }
}
