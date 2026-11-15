import Foundation
import LogbookModel

/// Explains a disagreement between a flight's out-to-in interval and its logged total time by
/// enumerating the day-offset and swapped-time alternatives that would fit it.
struct TimeDiagnosis {
  private static let dayShifts = -2...2
  private static let minutesPerDay: UInt = 1440
  private static let minutesPerHour = 60.0
  private static let secondsPerDay = 86_400.0
  private static let secondsPerMinute = 60.0
  /// Remarks that say the pilot logged only part of a flight, such as “acted as safety pilot”.
  /// Naming someone else as safety pilot, as in “Safety pilot: J. Doe”, doesn't match.
  static var partialCreditPattern: Regex<Substring> {
    /\b(?:as|acting as)\s+(?:a\s+|the\s+)?safety pilot\b|\bpartial (?:flight|credit)\b/
      .ignoresCase()
  }

  let toleranceMinutes: UInt
  let maximumMinutes: UInt

  /// The analysis of a flight's times, or `nil` if it lacks out or in times or total time.
  func analysis(of flight: AuditedFlight) -> FindingAnalysis? {
    let total = flight.flight.times.total
    guard let start = flight.flight.events.out, let end = flight.flight.events.in,
      let elapsed = flight.outToInMinutes, total > 0
    else { return nil }
    var analysis = FindingAnalysis()
    analysis.isPartialCredit = isPartialCredit(flight, total: total, elapsed: elapsed)
    if analysis.isPartialCredit {
      analysis.summary = String(
        localized:
          "The remarks describe partial-flight credit. The aircraft’s elapsed time need not equal the time this pilot logged; confirm attribution before changing either.",
        bundle: .module
      )
    }
    if agrees(elapsed: elapsed, total: total) { return analysis }

    let target = total > maximumMinutes ? total % Self.minutesPerDay : total
    guard target > 0 else { return analysis }
    let candidates = cheapest(candidates(start: start, end: end, target: Double(target)))
    if !candidates.isEmpty {
      analysis.dateErrorCandidates = candidates
      analysis.summary = candidateSummary(totalContainsWholeDays: total > maximumMinutes)
    } else if isNearWholeHours(elapsed: elapsed, total: total) {
      analysis.summary = String(
        localized:
          "The discrepancy is close to a whole number of hours. A time-zone entry error is possible, but which time is wrong isn’t established.",
        bundle: .module
      )
    }
    return analysis
  }

  private func isPartialCredit(_ flight: AuditedFlight, total: UInt, elapsed: Double) -> Bool {
    guard let remarks = flight.flight.remarks, remarks.contains(Self.partialCreditPattern) else {
      return false
    }
    return Double(total) < elapsed && elapsed <= Double(maximumMinutes)
  }

  private func agrees(elapsed: Double, total: UInt) -> Bool {
    abs(elapsed - Double(total)) <= Double(toleranceMinutes) && elapsed <= Double(maximumMinutes)
  }

  private func candidates(start: Date, end: Date, target: Double) -> [DateErrorCandidate] {
    var candidates = [DateErrorCandidate]()
    for swapped in [false, true] {
      let (first, second) = swapped ? (end, start) : (start, end)
      for outShift in Self.dayShifts {
        for inShift in Self.dayShifts where swapped || outShift != inShift {
          let out = first.addingTimeInterval(Double(outShift) * Self.secondsPerDay)
          let `in` = second.addingTimeInterval(Double(inShift) * Self.secondsPerDay)
          let minutes = out.distance(to: `in`) / Self.secondsPerMinute
          guard minutes > 0, minutes <= Double(maximumMinutes),
            abs(minutes - target) <= Double(toleranceMinutes)
          else { continue }
          candidates.append(
            DateErrorCandidate(
              out: out,
              in: `in`,
              minutes: (minutes * 100).rounded() / 100,
              swapsOutAndIn: swapped,
              outDayShift: outShift,
              inDayShift: inShift
            )
          )
        }
      }
    }
    return candidates
  }

  private func cheapest(_ candidates: [DateErrorCandidate]) -> [DateErrorCandidate] {
    guard let cost = candidates.map(\.cost).min() else { return [] }
    return candidates.filter { $0.cost == cost }
  }

  private func candidateSummary(totalContainsWholeDays: Bool) -> String {
    let summary = String(
      localized:
        "Day-offset or swapped-time alternatives fit the logged duration. They are possibilities, not confirmed corrections; check recordings and adjacent flights.",
      bundle: .module
    )
    guard totalContainsWholeDays else { return summary }
    return summary + " "
      + String(
        localized:
          "Total time also contains whole days; review every credited time after confirming the dates.",
        bundle: .module
      )
  }

  private func isNearWholeHours(elapsed: Double, total: UInt) -> Bool {
    let difference = elapsed - Double(total)
    let hours = difference / Self.minutesPerHour
    return abs(difference) > Double(toleranceMinutes)
      && abs(hours - hours.rounded(.toNearestOrEven)) <= Double(toleranceMinutes)
        / Self.minutesPerHour
  }
}

extension FindingCollector {
  /// Attaches a flight's time diagnosis, if it has one, to its findings of some rules.
  mutating func attachTimeDiagnosis(
    of flight: AuditedFlight,
    toFindingsOf rules: [ConsistencyRule],
    context: ConsistencyContext
  ) {
    guard let analysis = context.timeDiagnosis(of: flight) else { return }
    for rule in rules {
      for finding in findings(of: rule, involving: flight.id) { attach(analysis, to: finding.id) }
    }
  }
}

extension AuditedFlight {
  private static let secondsPerMinute = 60.0

  /// The minutes from out to in, if the entry has both times.
  var outToInMinutes: Double? {
    flight.events.out.flatMap { out in
      flight.events.in.map { out.distance(to: $0) / Self.secondsPerMinute }
    }
  }
}

extension ConsistencyContext {
  /// The diagnosis of a flight's times, or `nil` if it lacks out or in times or total time.
  func timeDiagnosis(of flight: AuditedFlight) -> FindingAnalysis? {
    TimeDiagnosis(
      toleranceMinutes: tolerances.timeToleranceMinutes,
      maximumMinutes: maximumMinutes(for: flight)
    )
    .analysis(of: flight)
  }

  /**
   A flight's out-to-in time in whole minutes when it is the reference the logged times are
   held to: present, positive, no longer than the aircraft's plausible maximum, and not
   explained by a day-offset or swapped-time error.

   Out and in are recorded as clock times, so they are more reliable than totals typed in by
   hand; times are corrected to match them, never the other way round.
   */
  func reliableBlockMinutes(of flight: AuditedFlight) -> UInt? {
    guard let elapsed = flight.outToInMinutes, elapsed > 0,
      elapsed <= Double(maximumMinutes(for: flight)),
      timeDiagnosis(of: flight)?.dateErrorCandidates.isEmpty != false
    else { return nil }
    return UInt(elapsed.rounded())
  }

  /// Whether a time is within the tolerance of a flight's reliable out-to-in time, which
  /// differs from its total time.
  func matchesBlockRatherThanTotal(_ minutes: Double, of flight: AuditedFlight) -> Bool {
    guard let block = reliableBlockMinutes(of: flight), block != flight.flight.times.total else {
      return false
    }
    return abs(minutes - Double(block)) <= Double(tolerances.timeToleranceMinutes)
  }

  /**
   Whether the pilot logged a flight as its safety pilot: the person in the role mapped to safety
   pilot is the logbook's owner, or, with no one else in that role, the remarks say the pilot
   acted as safety pilot or logged partial-flight credit.

   A safety pilot logs PIC or SIC only for the time the other pilot is under the hood (14 CFR
   61.51(e)(1)(iii), 91.109(c)), so total and role times shorter than the out-to-in time are
   expected.
   */
  func isActingAsSafetyPilot(_ flight: AuditedFlight) -> Bool {
    let owner = settings.pilot.ownerPersonID
    if let safetyPilot = flight.flight.person(for: .safetyPilot, in: mapping) {
      return owner != nil && safetyPilot.id == owner
    }
    return flight.flight.remarks?.contains(TimeDiagnosis.partialCreditPattern) == true
  }
}

extension AuditedFlight {
  /**
   An option that moves out and in to a day-offset or swapped alternative: off moves with out
   and on with in, so the times stay in order. A swap is offered only for an entry with no off
   or on time, since which of those to swap isn't known.
   */
  func dateCorrection(_ candidate: DateErrorCandidate) -> CorrectionOption? {
    let events = flight.events
    if candidate.swapsOutAndIn, events.off != nil || events.on != nil { return nil }
    let shift = { (date: Date?, days: Int) in
      date.map { Calendar.gmt.date(byAdding: .day, value: days, to: $0) ?? $0 }
    }
    var changes = [
      change(.flightActualDepartureTime, to: .date(candidate.out)),
      change(.flightActualArrivalTime, to: .date(candidate.in))
    ]
    if candidate.outDayShift != 0, let off = shift(events.off, candidate.outDayShift) {
      changes.append(change(.flightTakeoffTime, to: .date(off)))
    }
    if candidate.inDayShift != 0, let on = shift(events.on, candidate.inDayShift) {
      changes.append(change(.flightLandingTime, to: .date(on)))
    }
    return CorrectionOption(
      title: candidate.title,
      detail: String(
        localized:
          "Out to in becomes \(FlightTimeText.hours(candidate.minutes)), matching total time.",
        bundle: .module
      ),
      changes: changes.filter { $0.old != $0.new }
    )
  }
}

extension DateErrorCandidate {
  /// A short imperative naming what the alternative changes, such as “Move In a Day Later”.
  fileprivate var title: String {
    if swapsOutAndIn, outDayShift == 0, inDayShift == 0 {
      return String(localized: "Swap Out and In", bundle: .module)
    }
    switch (outDayShift, inDayShift) {
      case (0, let days) where !swapsOutAndIn:
        return days > 0
          ? String(localized: "Move In \(days) Days Later", bundle: .module)
          : String(localized: "Move In \(-days) Days Earlier", bundle: .module)
      case (let days, 0) where !swapsOutAndIn:
        return days > 0
          ? String(localized: "Move Out \(days) Days Later", bundle: .module)
          : String(localized: "Move Out \(-days) Days Earlier", bundle: .module)
      default:
        return String(localized: "Use Other Out and In Dates", bundle: .module)
    }
  }
}

extension Calendar {
  /// The Gregorian calendar in UTC, in which the logbook's times are stored.
  fileprivate static let gmt: Self = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }()
}
