import Foundation
import LogbookModel
import Testing

@testable import LogTen_Assistant

struct LogTenRowMatcherTests {
  private static let pacific = TimeZone(identifier: "America/Los_Angeles")!
  private static let out = Date(timeIntervalSince1970: 1_796_069_460)  // 2026-11-30 20:11Z
  private static let flight = Flight(
    id: RecordID(rawValue: "flight"),
    date: Date(timeIntervalSince1970: 1_795_996_800),  // 2026-11-30 00:00Z
    aircraft: Aircraft(id: RecordID(rawValue: "aircraft"), registration: "N300DG"),
    from: Place(id: RecordID(rawValue: "oak"), identifier: "OAK", ICAO: "KOAK"),
    to: Place(id: RecordID(rawValue: "mhr"), identifier: "MHR", ICAO: "KMHR"),
    events: FlightEvents(out: out, in: out.addingTimeInterval(24 * 60))
  )

  private let matcher = LogTenRowMatcher(
    flight: flight,
    timeZone: pacific,
    locale: Locale(identifier: "en_US")
  )

  @Test
  func picksTheRowWithTheFlightsTimesAmongSameDayFlights() {
    let rows = [
      3: ["11/30/26", "N300DG", "OAK", "MHR", "1500", "1530"],
      4: ["11/30/26", "N300DG", "OAK", "MHR", "2011", "2035"],
      5: ["11/30/26", "N300DG", "MHR", "OAK", "2011", "2035"]
    ]
    #expect(matcher.bestMatch(in: rows) == 4)
  }

  @Test
  func matchesPlacesByAnyOfTheirIdentifiers() {
    #expect(matcher.bestMatch(in: [7: ["11/30/26", "N300DG", "KOAK", "KMHR", "", ""]]) == 7)
  }

  @Test(
    "A row of another aircraft, or with none of the flight's date and times, doesn't match",
    arguments: [
      ["11/30/26", "N171MA", "OAK", "MHR", "2011", "2035"],
      ["10/1/26", "N300DG", "OAK", "MHR", "1200", "1300"]
    ]
  )
  func rejectsRow(cells: [String]) {
    #expect(matcher.bestMatch(in: [0: cells]) == nil)
  }
}

struct LogTenListPositionTests {
  @Test
  func readsWhereTheFlightIsNewestFirstThenOldestFirst() {
    let day = 86_400.0
    let flights = (0..<100).map { index in
      Flight(
        id: RecordID(rawValue: "\(index)"),
        date: Date(timeIntervalSince1970: Double(index) * day)
      )
    }
    let position = LogTenListPosition(of: flights[79], among: flights)
    let rows = position.likelyRows(inListOf: 100)
    #expect(rows == Array(10..<31) + Array(69..<90))
  }
}
