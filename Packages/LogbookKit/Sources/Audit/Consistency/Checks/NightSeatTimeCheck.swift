import Foundation
import LogbookModel

/**
 Flags night role times that don't fit a flight's night time or their own role's time.

 Night role times share night time the way role times share total time, as ``SeatAccounting``
 describes. When the only fault is a night role time above its role's time, the finding offers
 limiting those night times to their roles' times.
 */
struct NightSeatTimeCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.nightSeatTime] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    for flight in context.flights where !flight.isSimulator {
      let nights = SeatAccounting(nightOf: flight)
      guard !nights.isEmpty else { continue }
      let night = flight.flight.times.night
      let overRole = SeatRole.allCases.filter { nights.minutes($0) > roleMinutes(flight, $0) }
      let exceedsNight = nights.occupied > night
      guard !overRole.isEmpty || exceedsNight else { continue }
      collector.emit(
        .nightSeatTime,
        [flight.id],
        facts: NightSeatTimeFacts(
          nightMinutes: night,
          occupiedMinutes: nights.occupied,
          roles: nightRoles(of: flight, nights)
        ),
        severity: .discrepancy,
        corrections: limitingOptions(flight, nights, night: night, overRole: overRole)
      )
    }
  }

  private func roleMinutes(_ flight: AuditedFlight, _ role: SeatRole) -> UInt {
    UInt(max(0, flight.number(role.attribute) ?? 0))
  }

  private func nightRoles(of flight: AuditedFlight, _ nights: SeatAccounting) -> [NightRole] {
    SeatRole.allCases.filter { nights.minutes($0) > 0 }.map { role in
      NightRole(
        title: role.title,
        nightTitle: role.nightTitle,
        nightMinutes: nights.minutes(role),
        roleMinutes: roleMinutes(flight, role)
      )
    }
  }

  private func limitingOptions(
    _ flight: AuditedFlight,
    _ nights: SeatAccounting,
    night: UInt,
    overRole: [SeatRole]
  ) -> [CorrectionOption] {
    let limited = nights.limited { roleMinutes(flight, $0) }
    guard !overRole.isEmpty, limited.occupied <= night else { return [] }
    let changes = overRole.map { role in
      flight.change(
        AuditedFlight.fieldKey(role.nightFieldName),
        to: .integer(Int(roleMinutes(flight, role)))
      )
    }
    return [
      CorrectionOption(
        title: String(localized: "Limit Night Role Times", bundle: .module),
        detail: String(
          localized:
            "\(FlightTimeText.list(overRole.map(\.nightTitle))) become no longer than the matching role time.",
          bundle: .module
        ),
        changes: changes
      )
    ]
  }
}

/// The night time and the total time an entry logs in one role.
struct NightRole: Codable, Hashable, Sendable {
  /// The name the role is shown by.
  let title: String

  /// The name the role's night time is shown by.
  let nightTitle: String

  /// The role's night time, in minutes.
  let nightMinutes: UInt

  /// The role's time, in minutes.
  let roleMinutes: UInt

  /// Whether the role logs more night time than it logs time.
  var exceedsRole: Bool { nightMinutes > roleMinutes }
}

/// Night role times that exceed the flight's night time or their own role's time.
struct NightSeatTimeFacts: FindingFacts {
  /// The flight's night time, in minutes.
  let nightMinutes: UInt

  /// The minutes the night role times occupy, as ``SeatAccounting`` counts them.
  let occupiedMinutes: UInt

  /// The roles that log night time.
  let roles: [NightRole]

  var message: String { String(localized: "Night seat times need review.", bundle: .module) }

  var explanation: String? {
    if let role = roles.first(where: \.exceedsRole), occupiedMinutes <= nightMinutes {
      return String(
        localized:
          "\(role.nightTitle) is part of \(role.title), so it can’t be longer than the \(role.title) time on the same flight.",
        bundle: .module
      )
    }
    return String(
      localized:
        "Night role times are parts of the flight’s night time of \(FlightTimeText.hours(nightMinutes)). Roles that can’t share a period, such as PIC and SIC, can’t together be longer than it.",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized:
        "Correct the night role time or the role time it belongs to. If night time itself is understated, correct that instead.",
      bundle: .module
    )
  }
}
