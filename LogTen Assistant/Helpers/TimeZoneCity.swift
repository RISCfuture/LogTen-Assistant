import Foundation

/// A city that names a time zone, such as Los Angeles for `America/Los_Angeles`, by which a
/// time zone can be found as in System Settings ▸ Date & Time.
nonisolated struct TimeZoneCity: Identifiable, Hashable, Sendable {
  /// Every city that names one of the system's time zones, by name.
  static let all: [Self] = {
    var seen = Set<String>()
    return TimeZone.knownTimeZoneIdentifiers.compactMap(Self.init(identifier:))
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
      .filter { seen.insert($0.name.lowercased()).inserted }
  }()

  /// The time zone's identifier.
  let id: String

  /// The city's name, such as “Los Angeles”.
  let name: String

  /// The time zone's name, such as “Pacific Time”.
  let zoneName: String

  /// The time zone the city names.
  var timeZone: TimeZone? { TimeZone(identifier: id) }

  /// Creates the city that names a time zone.
  init?(identifier: String) {
    guard let zone = TimeZone(identifier: identifier),
      let city = identifier.split(separator: "/").last
    else { return nil }
    id = identifier
    name = String(city).replacing("_", with: " ")
    zoneName = zone.localizedName(for: .generic, locale: .current) ?? identifier
  }

  /// Creates the city that names a time zone.
  init?(_ timeZone: TimeZone) {
    self.init(identifier: timeZone.identifier)
  }

  /**
   The cities whose name, or whose time zone's name, contains text, those whose name starts with
   it first.

   - Parameters:
     - query: The text typed.
     - limit: The most cities to return.
   */
  static func matching(_ query: String, limit: Int = 10) -> [Self] {
    let query = query.trimmingCharacters(in: .whitespaces)
    guard !query.isEmpty else { return [] }
    let matches = all.filter {
      $0.name.localizedStandardContains(query) || $0.zoneName.localizedStandardContains(query)
    }
    let startsWithQuery = { (city: Self) in
      city.name.range(of: query, options: [.anchored, .caseInsensitive, .diacriticInsensitive])
        != nil
    }
    let ranked = matches.filter(startsWithQuery) + matches.filter { !startsWithQuery($0) }
    return Array(ranked.prefix(limit))
  }

  /// The city with a name, ignoring case.
  static func named(_ name: String) -> Self? {
    let name = name.trimmingCharacters(in: .whitespaces)
    return all.first { $0.name.compare(name, options: .caseInsensitive) == .orderedSame }
  }
}
