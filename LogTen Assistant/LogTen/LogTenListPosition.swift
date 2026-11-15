import LogbookModel

/**
 Where LogTen's flight list likely shows a flight, so that its rows can be read first.

 LogTen lists every flight by date, newest first unless the pilot re-sorts it, so a flight sits
 after the flights from later days, among those from its own day. A margin allows for flights
 LogTen lists that the logbook model doesn't, and the reverse.
 */
nonisolated struct LogTenListPosition {
  private static let margin = 10

  /// The rows the flight likely occupies in a list sorted newest first.
  private let newestFirst: Range<Int>

  /// Locates a flight among the logbook's flights.
  init(of flight: Flight, among flights: [Flight]) {
    let later = flights.count { $0.date > flight.date }
    let sameDay = flights.count { $0.date == flight.date }
    newestFirst = max(later - Self.margin, 0)..<(later + sameDay + Self.margin)
  }

  /// The rows to read first in a list of `count` rows: where the flight would be with the newest
  /// flights first, then where it would be with the oldest first.
  func likelyRows(inListOf count: Int) -> [Int] {
    let all = 0..<count
    let newest = newestFirst.clamped(to: all)
    let oldest = (count - newest.upperBound)..<(count - newest.lowerBound)
    return Array(newest) + oldest.clamped(to: all).filter { !newest.contains($0) }
  }
}
