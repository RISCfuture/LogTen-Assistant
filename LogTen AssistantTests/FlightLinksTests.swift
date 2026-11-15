import Foundation
import LogbookModel
import Testing

@testable import LogTen_Assistant

struct FlightLinksTests {
  private static let address = ICAOAddress(hex: "a3f2c1")

  @Test
  func tracksTheUTCDayOfDepartureForAFlightCrossingUTCMidnight() {
    let evening = Date(timeIntervalSince1970: 1_796_000_000)  // 2026-11-30 00:53Z, Nov 29 PST
    let flight = Flight.sample(
      registration: "N300DG",
      date: evening.addingTimeInterval(-12 * 3600),
      out: evening
    )
    let links = FlightLinks(flight: flight, icaoAddress: Self.address, flyStoURLs: [])
    #expect(
      links.adsbTrack == URL(string: "https://globe.adsb.lol/?icao=a3f2c1&showTrace=2026-11-30")
    )
  }

  @Test
  func leavesOutTheTrackWithoutAnICAOAddress() {
    let links = FlightLinks(
      flight: .sample(registration: "N300DG"),
      icaoAddress: nil,
      flyStoURLs: []
    )
    #expect(links.adsbTrack == nil)
  }

  @Test
  func keepsEachFlyStoLinkOnceAndNoOthers() {
    let log = URL(string: "https://www.flysto.net/logs/123")!
    let links = FlightLinks(
      flight: .sample(registration: "N300DG"),
      icaoAddress: nil,
      flyStoURLs: [log, URL(string: "https://example.com/logs/123")!, log]
    )
    #expect(links.flySto == [log])
  }
}

extension Flight {
  fileprivate static func sample(
    registration: String,
    date: Date = Date(timeIntervalSince1970: 1_796_000_000),
    out: Date? = nil
  ) -> Flight {
    Flight(
      id: RecordID(rawValue: "flight"),
      date: date,
      aircraft: Aircraft(id: RecordID(rawValue: "aircraft"), registration: registration),
      events: FlightEvents(out: out)
    )
  }
}
