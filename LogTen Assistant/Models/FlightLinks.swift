import FlightSources
import Foundation
import LogbookModel

/// Web pages that show a flight elsewhere: its FlySto logs and its ADS-B track on adsb.lol.
nonisolated struct FlightLinks {
  private static let adsbGlobe = URL(string: "https://globe.adsb.lol/")!

  /// The flight's logs on FlySto.
  let flySto: [URL]

  /// The aircraft's ADS-B track on adsb.lol for the UTC day of the flight's departure.
  let adsbTrack: URL?

  /**
   Collects a flight's links.

   - Parameters:
     - flight: The flight.
     - icaoAddress: The aircraft's ICAO address, which adsb.lol finds it by.
     - flyStoURLs: Links to the flight's FlySto logs; links elsewhere are ignored.
   */
  init(flight: Flight, icaoAddress: ICAOAddress?, flyStoURLs: [URL]) {
    flySto = Set(flyStoURLs.compactMap(\.flyStoLink)).sorted {
      $0.absoluteString < $1.absoluteString
    }
    let departure = flight.events.out ?? flight.events.off ?? flight.date
    adsbTrack = icaoAddress.map { Self.adsbTrack(of: $0, on: ADSBArchiveDay(departure)) }
  }

  private static func adsbTrack(of address: ICAOAddress, on day: ADSBArchiveDay) -> URL {
    adsbGlobe.appending(queryItems: [
      URLQueryItem(name: "icao", value: address.hex),
      URLQueryItem(name: "showTrace", value: day.description)
    ])
  }
}
