import Foundation
import LogbookModel

/**
 Finds a flight among the rows of LogTen's flight list by the text of their cells.

 A row is a candidate when it shows the flight's registration and, in any of the spellings LogTen
 may use, its From and To places. Among candidates, the row that also shows the most of the
 flight's date and out and in times wins, the earliest row on a tie. LogTen can show the date and
 times in UTC or local time, so each is expected in both.
 */
nonisolated struct LogTenRowMatcher: Sendable {
  /// The flight's registration, which LogTen lists in its Aircraft ID column.
  let registration: String?

  /// Groups of spellings; a row must show at least one spelling from each group.
  private let required: [Set<String>]

  /// The date and times as LogTen may show them.
  private let corroborating: Set<String>

  /**
   Creates a matcher for a flight.

   - Parameters:
     - flight: The flight to find.
     - timeZone: The pilot's time zone, for the local date and for local times at places with no
       recorded time zone.
     - locale: The locale LogTen formats dates in.
   */
  init(flight: Flight, timeZone: TimeZone, locale: Locale = .current) {
    registration = flight.aircraft?.registration
    required = [
      flight.aircraft.map { [$0.registration] },
      flight.from.map(Self.spellings(of:)),
      flight.to.map(Self.spellings(of:))
    ]
    .compactMap(\.self)
    corroborating = Self.dates(of: flight, timeZone: timeZone, locale: locale)
      .union(Self.times(of: flight, timeZone: timeZone))
  }

  private static func spellings(of place: Place) -> Set<String> {
    Set([place.identifier, place.ICAO, place.FAAID, place.IATA].compactMap(\.self))
  }

  private static func dates(of flight: Flight, timeZone: TimeZone, locale: Locale) -> Set<String> {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.dateStyle = .short
    formatter.timeStyle = .none
    let moments = [flight.date, flight.events.out].compactMap(\.self)
    return Set(
      [TimeZone.gmt, timeZone].flatMap { zone in
        formatter.timeZone = zone
        return moments.map(formatter.string(from:))
      }
    )
  }

  private static func times(of flight: Flight, timeZone: TimeZone) -> Set<String> {
    let departureZone = flight.from.flatMap(zone(of:)) ?? timeZone
    let arrivalZone = flight.to.flatMap(zone(of:)) ?? timeZone
    let readings: [(Date?, TimeZone)] = [
      (flight.events.out, .gmt), (flight.events.out, departureZone),
      (flight.events.in, .gmt), (flight.events.in, arrivalZone)
    ]
    return Set(readings.compactMap { date, zone in date.map { clockTime($0, in: zone) } })
  }

  private static func zone(of place: Place) -> TimeZone? {
    place.timeZoneIdentifier.flatMap(TimeZone.init(identifier:))
  }

  /// A time as LogTen's list shows it, such as `2011`.
  private static func clockTime(_ date: Date, in zone: TimeZone) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let components = calendar.dateComponents([.hour, .minute], from: date)
    return [components.hour, components.minute]
      .map { ($0 ?? 0).formatted(.number.grouping(.never).precision(.integerLength(2))) }
      .joined()
  }

  /// The index of the row that best matches the flight, given rows' cell texts by index, or `nil`
  /// if none shows its registration, places and at least one of its date and times.
  func bestMatch(in rows: [Int: [String]]) -> Int? {
    guard !required.isEmpty else { return nil }
    return rows.compactMap { index, cells in score(Set(cells)).map { (index: index, score: $0) } }
      .max { ($0.score, $1.index) < ($1.score, $0.index) }?
      .index
  }

  private func score(_ cells: Set<String>) -> Int? {
    guard required.allSatisfy({ !$0.isDisjoint(with: cells) }) else { return nil }
    let score = corroborating.intersection(cells).count
    return score > 0 ? score : nil
  }
}
