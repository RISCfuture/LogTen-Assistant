import Foundation
import LogbookModel

/**
 Flags role times that don't fit a flight's total time, and total time the roles don't account
 for.

 The check counts the minutes the roles occupy as ``SeatAccounting`` describes, so a PIC who
 also logs dual received for the same period isn't flagged, while PIC and SIC that each fill
 the flight are. When the roles overbook the flight and only PIC and SIC are involved, the
 finding offers clearing either one, together with its night time, as alternatives. Total time
 the roles leave uncovered is flagged unless the gap vanishes at tenths of an hour. A gap
 within the time tolerance with one role logged offers raising that role to total time, which
 repairs a total raised by a time correction that left the role behind; a larger gap offers
 lowering total time to the logged roles, because time flown as neither a required crewmember
 nor while giving or receiving instruction isn't pilot time; an entry with no role offers
 logging total time as PIC. When the roles instead match a reliable out-to-in time that total
 time doesn't, the first option sets total time to the out-to-in time, since out and in are
 more reliable than a total typed by hand. A safety pilot's total time isn't expected to be
 covered by role time, since a safety pilot logs PIC or SIC only while the other pilot is under
 the hood, so it isn't flagged as unaccounted for. A role, solo or dual given that alone exceeds
 total time is left to the time-consistency rule. Entries with no total time are left to the
 missing-total rule unless they log landings, which that rule accepts.
 */
struct SeatTimeCheck: ConsistencyCheck {
  private static let minutesPerTenthOfAnHour: UInt = 6

  var rules: [ConsistencyRule] { [.seatTime] }

  /// The minutes in tenths of an hour, as LogTen displays them.
  private static func tenths(_ minutes: UInt) -> UInt {
    (minutes + minutesPerTenthOfAnHour / 2) / minutesPerTenthOfAnHour
  }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    for flight in context.flights where !flight.isSimulator {
      let seats = SeatAccounting(flight)
      let total = flight.flight.times.total
      if total == 0 {
        checkMissingTotal(of: flight, seats, into: &collector)
      } else if seats.commandLevel <= total,
        SeatRole.allCases.allSatisfy({ seats.minutes($0) <= total })
      {
        if seats.occupied > total {
          reportOverbooked(flight, seats, total: total, context, into: &collector)
        } else if seats.occupied < total,
          Self.tenths(seats.occupied) != Self.tenths(total),
          !context.isActingAsSafetyPilot(flight)
        {
          reportUnaccounted(flight, seats, total: total, context, into: &collector)
        }
      }
    }
  }

  private func checkMissingTotal(
    of flight: AuditedFlight,
    _ seats: SeatAccounting,
    into collector: inout FindingCollector
  ) {
    let counts = flight.flight.counts
    guard !seats.isEmpty, counts.takeoffs + counts.landings > 0 else { return }
    collector.emit(
      .seatTime,
      [flight.id],
      facts: MissingSeatTotalFacts(roles: loggedRoles(seats)),
      severity: .discrepancy
    )
  }

  private func reportOverbooked(
    _ flight: AuditedFlight,
    _ seats: SeatAccounting,
    total: UInt,
    _ context: ConsistencyContext,
    into collector: inout FindingCollector
  ) {
    collector.emit(
      .seatTime,
      [flight.id],
      facts: OverbookedRolesFacts(
        totalMinutes: total,
        occupiedMinutes: seats.occupied,
        roles: loggedRoles(seats)
      ),
      severity: .discrepancy,
      corrections: outToInOptions(flight, seats, context)
        + clearingOptions(flight, seats, total: total)
    )
  }

  private func reportUnaccounted(
    _ flight: AuditedFlight,
    _ seats: SeatAccounting,
    total: UInt,
    _ context: ConsistencyContext,
    into collector: inout FindingCollector
  ) {
    collector.emit(
      .seatTime,
      [flight.id],
      facts: UnaccountedTotalFacts(
        totalMinutes: total,
        occupiedMinutes: seats.occupied,
        roles: loggedRoles(seats)
      ),
      severity: .questionable,
      corrections: outToInOptions(flight, seats, context)
        + unaccountedOptions(flight, seats, total: total, context)
    )
  }

  /// An option setting total time to the out-to-in time, when the roles match that time and
  /// total time doesn't.
  private func outToInOptions(
    _ flight: AuditedFlight,
    _ seats: SeatAccounting,
    _ context: ConsistencyContext
  ) -> [CorrectionOption] {
    guard !seats.isEmpty, context.matchesBlockRatherThanTotal(Double(seats.occupied), of: flight),
      let block = context.reliableBlockMinutes(of: flight)
    else { return [] }
    return [
      flight.outToInOption(minutes: Int(block), tolerance: context.tolerances.timeToleranceMinutes)
    ]
  }

  /// Options for total time the roles leave uncovered, besides setting it to the out-to-in time.
  /// Lowering total time to the roles isn't offered when the roles match the out-to-in time,
  /// since setting total time to that time does the same with out and in to support it.
  private func unaccountedOptions(
    _ flight: AuditedFlight,
    _ seats: SeatAccounting,
    total: UInt,
    _ context: ConsistencyContext
  ) -> [CorrectionOption] {
    let tolerance = context.tolerances.timeToleranceMinutes
    if seats.isEmpty { return [settingOption(flight, role: .pic, to: total, titled: .logTotal)] }
    if seats.loggedRoles.count == 1, total - seats.occupied <= tolerance {
      return [settingOption(flight, role: seats.loggedRoles[0], to: total, titled: .raise)]
    }
    guard total - seats.occupied > tolerance,
      !context.matchesBlockRatherThanTotal(Double(seats.occupied), of: flight)
    else { return [] }
    return [loweringOption(flight, seats, tolerance: tolerance)]
  }

  private func settingOption(
    _ flight: AuditedFlight,
    role: SeatRole,
    to total: UInt,
    titled kind: RoleOptionKind
  ) -> CorrectionOption {
    CorrectionOption(
      title: kind.title(role),
      detail: String(
        localized: "\(role.title) becomes \(FlightTimeText.hours(total)), the flight’s total time.",
        bundle: .module
      ),
      changes: [flight.change(AuditedFlight.fieldKey(role.fieldName), to: .integer(Int(total)))]
    )
  }

  private func loweringOption(_ flight: AuditedFlight, _ seats: SeatAccounting, tolerance: UInt)
    -> CorrectionOption
  {
    let roles = FlightTimeText.list(seats.loggedRoles.map(\.title))
    return flight.settingTotalTime(to: Int(seats.occupied), tolerance: tolerance).option(
      title: String(localized: "Lower Total Time to \(roles)", bundle: .module),
      detail: String(
        localized:
          "Total time becomes \(FlightTimeText.hours(seats.occupied)), the time logged as \(roles).",
        bundle: .module
      )
    )
  }

  private func loggedRoles(_ seats: SeatAccounting) -> [LoggedRole] {
    seats.loggedRoles.map { LoggedRole(role: $0, minutes: seats.minutes($0)) }
  }

  /// Options that clear PIC or SIC, offered when only those two are logged and clearing either
  /// one makes the flight fit.
  private func clearingOptions(
    _ flight: AuditedFlight,
    _ seats: SeatAccounting,
    total: UInt
  ) -> [CorrectionOption] {
    guard seats.loggedRoles.contains(.pic), seats.loggedRoles.contains(.sic),
      !seats.loggedRoles.contains(.p1us)
    else { return [] }
    return [(SeatRole.sic, SeatRole.pic), (.pic, .sic)].compactMap { cleared, kept in
      guard seats.removing(cleared).occupied <= total else { return nil }
      return clearingOption(flight, seats, clearing: cleared, keeping: kept)
    }
  }

  private func clearingOption(
    _ flight: AuditedFlight,
    _ seats: SeatAccounting,
    clearing role: SeatRole,
    keeping kept: SeatRole
  ) -> CorrectionOption {
    let changes = flight.clearing([role.fieldName, role.nightFieldName])
    let cleared =
      [role.title + " " + FlightTimeText.hours(seats.minutes(role))]
      + changes.dropFirst().map { _ in
        role.nightTitle + " " + FlightTimeText.hours(flight.nightMinutes(of: role))
      }
    return CorrectionOption(
      title: String(localized: "Clear \(role.title)", bundle: .module),
      detail: String(
        localized:
          "Cleared: \(FlightTimeText.list(cleared)). \(kept.title) stays at \(FlightTimeText.hours(seats.minutes(kept))).",
        bundle: .module
      ),
      changes: changes
    )
  }

  private enum RoleOptionKind {
    case raise
    case logTotal

    func title(_ role: SeatRole) -> String {
      switch self {
        case .raise: String(localized: "Raise \(role.title) to Total Time", bundle: .module)
        case .logTotal: String(localized: "Log Total Time as \(role.title)", bundle: .module)
      }
    }
  }
}

/// The minutes an entry logs in one seat or training role.
struct LoggedRole: Encodable, Hashable, Sendable {
  let role: SeatRole
  let minutes: UInt
}

/// An entry that logs role times, takeoffs or landings but no total time.
struct MissingSeatTotalFacts: FindingFacts {
  /// The roles that log time.
  let roles: [LoggedRole]

  var message: String { String(localized: "Total time is missing.", bundle: .module) }

  var explanation: String? {
    String(
      localized:
        "Role times describe parts of a flight’s total time, so a flight that logs them needs a total to measure them against.",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized:
        "Enter the flight’s total time, then review the role times against it. Where two roles describe the same period, that period belongs only once in the total.",
      bundle: .module
    )
  }
}

/// An entry whose role times together exceed its total time.
struct OverbookedRolesFacts: FindingFacts {
  /// The total time logged, in minutes.
  let totalMinutes: UInt

  /// The minutes the roles occupy, as ``SeatAccounting`` counts them.
  let occupiedMinutes: UInt

  /// The roles that log time.
  let roles: [LoggedRole]

  private var logged: [String] {
    roles.map {
      String(localized: "\($0.role.title) \(FlightTimeText.hours($0.minutes))", bundle: .module)
    }
  }

  var message: String {
    String(
      localized:
        "\(FlightTimeText.list(logged)) are logged. The role times exceed total time \(FlightTimeText.hours(totalMinutes)) by \(FlightTimeText.span(occupiedMinutes - totalMinutes)).",
      bundle: .module
    )
  }

  var explanation: String? {
    let loggedRoles = roles.map(\.role)
    guard loggedRoles.contains(.pic), loggedRoles.contains(.sic) else {
      return String(
        localized:
          "\(FlightTimeText.list(logged)) can’t share the same minutes, so together they have to fit within total time \(FlightTimeText.hours(totalMinutes)).",
        bundle: .module
      )
    }
    return String(
      localized:
        "PIC and SIC aren’t normally expected on the same flight. If one entry holds separate periods in those roles, their durations still have to fit within total time.",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized:
        "Clear a role entered in error when a correction is offered. If both roles are intentional, correct their separate durations or an understated total time. Check Crew as well if its listed position isn’t the one you meant to record.",
      bundle: .module
    )
  }
}

/// An entry whose total time is longer than its role times account for.
struct UnaccountedTotalFacts: FindingFacts {
  /// The total time logged, in minutes.
  let totalMinutes: UInt

  /// The minutes the roles occupy, as ``SeatAccounting`` counts them.
  let occupiedMinutes: UInt

  /// The roles that log time.
  let roles: [LoggedRole]

  var message: String {
    String(localized: "Total time is not fully accounted for by role.", bundle: .module)
  }

  var explanation: String? {
    guard occupiedMinutes > 0 else {
      return String(
        localized:
          "No role time is logged, so none of the \(FlightTimeText.span(totalMinutes)) of total time has a role.",
        bundle: .module
      )
    }
    return String(
      localized:
        "Total time of \(FlightTimeText.span(totalMinutes)) includes \(FlightTimeText.span(totalMinutes - occupiedMinutes)) that no role time covers, so that part of the flight has no role.",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized:
        "Add the role that covers the rest of the flight, such as PIC or dual received, or correct the total if it was entered in error. Time flown as neither a required crewmember nor while giving or receiving instruction isn’t pilot time (14 CFR 1.1, 61.51(b)), so it doesn’t belong in total time. If the flight is intentionally logged without a role, keep it as logged.",
      bundle: .module
    )
  }
}

extension AuditedFlight {
  /// The minutes a role logs as night time.
  func nightMinutes(of role: SeatRole) -> UInt {
    UInt(max(0, number(role.nightAttribute) ?? 0))
  }
}
