import Foundation
import LogbookModel
import Testing

@testable import LogTen_Assistant

@Suite
struct `Aircraft setup` {
  private let today = Date(timeIntervalSince1970: 1_796_000_000)

  @Test
  func `ignores unmatched activity only for aircraft not flown in the last 12 months`() throws {
    let logbook = try #require(SampleLogbook(named: SampleLogbook.standardName)).logbook

    let settings = LogbookSettings().ignoringUnmatchedActivityOfIdleAircraft(
      in: logbook,
      now: today,
      calendar: Calendar(identifier: .gregorian)
    )

    #expect(settings.aircraft.mapValues(\.ignoresUnmatchedActivity) == ["N2468P": true])
  }

  private func lastFlight(_ registration: String, in logbook: Logbook) -> Date? {
    logbook.flights.filter { $0.aircraft?.registration == registration }.map(\.date).max()
  }

  @Test
  func `lists aircraft by most recent flight, without simulators or repeated registrations`() throws
  {
    var logbook = try #require(SampleLogbook(named: SampleLogbook.standardName)).logbook
    let simulator = Aircraft(
      id: RecordID(rawValue: "aircraft-sim"),
      registration: "ATD1",
      type: AircraftType(
        id: RecordID(rawValue: "type-atd"),
        type: "ATD",
        category: .simulator
      )
    )
    var repeated = try #require(logbook.aircraft.first)
    repeated.id = RecordID(rawValue: "aircraft-repeated")
    logbook.aircraft += [simulator, repeated]

    let rows = SetupAircraftRow.rows(in: logbook)

    #expect(rows.map(\.registration) == ["N529SF", "N4321K", "N2468P"])
    #expect(rows.map(\.type) == ["SF50", "C172", "PA28"])
    #expect(
      rows.map(\.lastFlown)
        == ["N529SF", "N4321K", "N2468P"].map { lastFlight($0, in: logbook) }
    )
  }
}
