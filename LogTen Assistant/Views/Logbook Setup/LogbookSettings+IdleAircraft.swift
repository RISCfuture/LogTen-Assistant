import Foundation
import LogbookModel

nonisolated extension LogbookSettings {
  private static let idleMonths = 12

  /**
   Settings that ignore unmatched ADS-B activity for the aircraft that haven't been flown lately,
   which are probably shared with other pilots.

   - Parameters:
     - logbook: The logbook whose aircraft and flights decide which are idle.
     - now: The date the last 12 months end on.
     - calendar: The calendar that counts the months.
   - Returns: These settings, with the option switched on for each aircraft whose most recent
     entry is more than 12 months before `now`, or that has no entry.
   */
  func ignoringUnmatchedActivityOfIdleAircraft(
    in logbook: Logbook,
    now: Date = .now,
    calendar: Calendar = .current
  ) -> Self {
    guard let cutoff = calendar.date(byAdding: .month, value: -Self.idleMonths, to: now) else {
      return self
    }
    let lastFlown = logbook.lastFlownByRegistration
    let idle = logbook.aircraft.filter {
      lastFlown[$0.registration, default: .distantPast] < cutoff
    }
    var settings = self
    for aircraft in idle {
      settings.aircraft[aircraft.registration, default: AircraftSettings()]
        .ignoresUnmatchedActivity = true
    }
    return settings
  }
}

nonisolated extension Logbook {
  /// The date of the most recent entry in each aircraft, by registration.
  var lastFlownByRegistration: [String: Date] {
    Dictionary(
      flights.compactMap { flight in flight.aircraft.map { ($0.registration, flight.date) } },
      uniquingKeysWith: max
    )
  }
}
