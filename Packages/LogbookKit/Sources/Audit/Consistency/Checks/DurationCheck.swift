import Foundation
import LogbookModel

/// Flags out-to-in intervals that differ from total time and flights longer than is plausible,
/// offering the corrections the time diagnosis finds. An entry whose block time disagrees isn't
/// also flagged as implausible while the block-time rule is on.
struct DurationCheck: ConsistencyCheck {
  private static let secondsPerMinute = 60.0

  var rules: [ConsistencyRule] { [.blockDuration, .implausibleDuration] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    for flight in context.flights {
      let elapsed = elapsedMinutes(of: flight)
      checkBlockTime(of: flight, elapsed: elapsed, context, into: &collector)
      checkPlausibility(of: flight, elapsed: elapsed, context, into: &collector)
      collector.attachTimeDiagnosis(of: flight, toFindingsOf: rules, context: context)
    }
  }

  private func elapsedMinutes(of flight: AuditedFlight) -> Double? {
    flight.flight.events.out.flatMap { out in
      flight.flight.events.in.map { out.distance(to: $0) / Self.secondsPerMinute }
    }
  }

  private func checkBlockTime(
    of flight: AuditedFlight,
    elapsed: Double?,
    _ context: ConsistencyContext,
    into collector: inout FindingCollector
  ) {
    let total = flight.flight.times.total
    guard let elapsed, elapsed >= 0, total > 0,
      abs(elapsed - Double(total)) > Double(context.tolerances.timeToleranceMinutes)
    else { return }
    let maximum = context.maximumMinutes(for: flight)
    let diagnosis = TimeDiagnosis(
      toleranceMinutes: context.tolerances.timeToleranceMinutes,
      maximumMinutes: maximum
    )
    .analysis(of: flight)
    collector.emit(
      .blockDuration,
      [flight.id],
      facts: BlockDurationFacts(elapsedMinutes: elapsed, loggedMinutes: total),
      severity: .questionable,
      corrections: diagnosis?.isPartialCredit == true
        ? []
        : elapsedOptions(of: flight, elapsed: elapsed, maximum: maximum)
          + (diagnosis?.dateErrorCandidates ?? []).compactMap { dateOption($0, of: flight) }
    )
  }

  private func checkPlausibility(
    of flight: AuditedFlight,
    elapsed: Double?,
    _ context: ConsistencyContext,
    into collector: inout FindingCollector
  ) {
    let total = flight.flight.times.total
    let maximum = context.maximumMinutes(for: flight)
    let hasBlockFinding =
      ConsistencyRule.blockDuration.isEnabled(in: context.settings.rules)
      && !collector.findings(of: .blockDuration, involving: flight.id).isEmpty
    guard !flight.isSimulator, max(elapsed ?? 0, Double(total)) > Double(maximum),
      !hasBlockFinding
    else { return }
    collector.emit(
      .implausibleDuration,
      [flight.id],
      facts: ImplausibleDurationFacts(
        elapsedMinutes: elapsed,
        loggedMinutes: total,
        thresholdMinutes: maximum
      ),
      severity: .questionable
    )
  }

  /// An option that sets total time to the out-to-in interval, when that interval is plausible.
  private func elapsedOptions(of flight: AuditedFlight, elapsed: Double, maximum: UInt)
    -> [CorrectionOption]
  {
    guard elapsed > 0, elapsed <= Double(maximum) else { return [] }
    let minutes = Int(elapsed.rounded())
    let update = flight.settingTotalTime(to: minutes)
    return [
      CorrectionOption(
        title: String(localized: "Use the Out-to-In Time", bundle: .module),
        detail: totalDetail(minutes: minutes, limited: update.limitedTitles),
        changes: update.changes
      )
    ]
  }

  private func totalDetail(minutes: Int, limited: [String]) -> String {
    let detail = String(
      localized:
        "Total time becomes \(FlightTimeText.hours(Double(minutes))), the time from out to in.",
      bundle: .module
    )
    guard !limited.isEmpty else { return detail }
    let limits = String(
      localized:
        "Also limited to the new total, as LogTen would do: \(FlightTimeText.list(limited)).",
      bundle: .module
    )
    return detail + " " + limits
  }

  /**
   An option that moves out and in to an alternative that fits total time: off moves with out
   and on with in, so the times stay in order. A swap is offered only for an entry with no off
   or on time, since which of those to swap isn't known.
   */
  private func dateOption(_ candidate: DateErrorCandidate, of flight: AuditedFlight)
    -> CorrectionOption?
  {
    let events = flight.flight.events
    if candidate.swapsOutAndIn, events.off != nil || events.on != nil { return nil }
    let shift = { (date: Date?, days: Int) in
      date.map { Calendar.gmt.date(byAdding: .day, value: days, to: $0) ?? $0 }
    }
    var changes = [
      flight.change(.flightActualDepartureTime, to: .date(candidate.out)),
      flight.change(.flightActualArrivalTime, to: .date(candidate.in))
    ]
    if candidate.outDayShift != 0, let off = shift(events.off, candidate.outDayShift) {
      changes.append(flight.change(.flightTakeoffTime, to: .date(off)))
    }
    if candidate.inDayShift != 0, let on = shift(events.on, candidate.inDayShift) {
      changes.append(flight.change(.flightLandingTime, to: .date(on)))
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

/// An entry whose out-to-in interval differs from its total time.
struct BlockDurationFacts: FindingFacts {
  /// The minutes from out to in.
  let elapsedMinutes: Double

  /// The total time logged, in minutes.
  let loggedMinutes: UInt

  var message: String {
    String(localized: "The out-to-in interval differs from the logged total time.", bundle: .module)
  }

  var explanation: String? {
    String(
      localized:
        "The time between out and in is \(FlightTimeText.hours(elapsedMinutes)), but total time is \(FlightTimeText.hours(loggedMinutes)).",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized:
        "Check the times and the total. If you logged only part of the flight, such as time as a safety pilot, keep it as logged.",
      bundle: .module
    )
  }

  /// Whether the pilot logged less than the aircraft flew, as an instructor's student does.
  var isPartialFlight: Bool { Double(loggedMinutes) < elapsedMinutes }
}

/// An entry longer than its aircraft is expected to fly in one entry.
struct ImplausibleDurationFacts: FindingFacts {
  /// The minutes from out to in, if the entry has both.
  let elapsedMinutes: Double?

  /// The total time logged, in minutes.
  let loggedMinutes: UInt

  /// The longest the aircraft is expected to fly in one entry, in minutes.
  let thresholdMinutes: UInt

  private var longestMinutes: Double { max(elapsedMinutes ?? 0, Double(loggedMinutes)) }

  var message: String {
    String(
      localized: "The flight is longer than the configured review threshold.",
      bundle: .module
    )
  }

  var explanation: String? {
    String(
      localized:
        "A flight of \(FlightTimeText.hours(longestMinutes)) hours is longer than the \(FlightTimeText.hours(thresholdMinutes)) this aircraft is expected to fly in one entry, which usually means a date, a time or the total was mistyped.",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized:
        "Correct the total or the times. If one entry really holds this long a flight, keep it as logged.",
      bundle: .module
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
