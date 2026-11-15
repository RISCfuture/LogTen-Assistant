import Foundation
import LogbookModel

/**
 Flags night, instrument, role, solo and instruction times above total time, instrument times that
 together are longer than total time, and cross-country night time above cross-country or night
 time, outside simulators.

 Actual and simulated instrument time are separate periods, so their sum is bounded by total
 time too, though each alone may not be. Where a time is above its limit, the finding offers
 limiting it to the limit. When a time above total time matches a reliable out-to-in time that
 total time doesn't, the first option sets total time to the out-to-in time instead, since out
 and in are more reliable than a total typed by hand.
 */
struct TimeSubsetCheck: ConsistencyCheck {
  private static let totalTimeSubsets = [
    "night", "actualinstrument", "simulatedinstrument", "pic", "sic", "p1us", "solo",
    "dualreceived", "dualgiven"
  ]
  private static let instrumentTimes = ["actualinstrument", "simulatedinstrument"]
  private static let crossCountryNight = "crosscountrynight"

  var rules: [ConsistencyRule] { [.timeSubset] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    for flight in context.flights where !flight.isSimulator {
      checkTotalTimeSubsets(of: flight, context, &collector)
      checkCrossCountryNight(of: flight, context, &collector)
    }
  }

  private func checkTotalTimeSubsets(
    of flight: AuditedFlight,
    _ context: ConsistencyContext,
    _ collector: inout FindingCollector
  ) {
    guard let total = flight.number("totaltime"), total != 0 else { return }
    for name in Self.totalTimeSubsets {
      guard let time = flight.number(name), time != 0, time > total else { continue }
      emit(flight, context, exceeding: name, limit: "totaltime", into: &collector)
    }
    let instruments = Self.instrumentTimes.compactMap { flight.number($0) }.reduce(0, +)
    let eachFits = Self.instrumentTimes.allSatisfy { (flight.number($0) ?? 0) <= total }
    guard eachFits, instruments > total else { return }
    collector.emit(
      .timeSubset,
      [flight.id],
      facts: InstrumentTimesFacts(
        actualMinutes: flight.number("actualinstrument") ?? 0,
        simulatedMinutes: flight.number("simulatedinstrument") ?? 0,
        totalMinutes: total
      ),
      severity: .discrepancy
    )
  }

  private func checkCrossCountryNight(
    of flight: AuditedFlight,
    _ context: ConsistencyContext,
    _ collector: inout FindingCollector
  ) {
    guard let time = flight.number(Self.crossCountryNight), time != 0 else { return }
    for limit in ["crosscountry", "night"] where time > (flight.number(limit) ?? 0) {
      emit(flight, context, exceeding: Self.crossCountryNight, limit: limit, into: &collector)
    }
  }

  private func emit(
    _ flight: AuditedFlight,
    _ context: ConsistencyContext,
    exceeding name: String,
    limit: String,
    into collector: inout FindingCollector
  ) {
    collector.emit(
      .timeSubset,
      [flight.id],
      facts: TimeSubsetFacts(
        title: context.title(of: name, in: flight),
        minutes: flight.number(name) ?? 0,
        limitTitle: context.title(of: limit, in: flight),
        limitMinutes: flight.number(limit) ?? 0,
        isLimitedByTotalTime: limit == "totaltime"
      ),
      severity: .discrepancy,
      corrections: outToInOptions(flight, context, name: name, limit: limit)
        + limitingOptions(flight, context, name: name, limit: limit)
    )
  }

  /// An option setting total time to the out-to-in time, when a time above total time matches
  /// the out-to-in time and total time doesn't.
  private func outToInOptions(
    _ flight: AuditedFlight,
    _ context: ConsistencyContext,
    name: String,
    limit: String
  ) -> [CorrectionOption] {
    guard limit == "totaltime", let time = flight.number(name),
      context.matchesBlockRatherThanTotal(time, of: flight),
      let block = context.reliableBlockMinutes(of: flight)
    else { return [] }
    return [
      flight.outToInOption(minutes: Int(block), tolerance: context.tolerances.timeToleranceMinutes)
    ]
  }

  private func limitingOptions(
    _ flight: AuditedFlight,
    _ context: ConsistencyContext,
    name: String,
    limit: String
  ) -> [CorrectionOption] {
    guard let key = flight.keys[name], let value = flight.number(limit) else { return [] }
    let title = context.title(of: name, in: flight)
    return [
      CorrectionOption(
        title: String(
          localized: "Limit \(title) to \(context.title(of: limit, in: flight))",
          bundle: .module
        ),
        detail: String(
          localized: "\(title) becomes \(FlightTimeText.hours(Double(value))).",
          bundle: .module
        ),
        changes: [flight.change(key, to: .integer(Int(value)))]
      )
    ]
  }
}

/// A time that is part of another time but exceeds it.
struct TimeSubsetFacts: FindingFacts {
  /// The title of the time that must not exceed the other.
  let title: String

  /// The time logged, in minutes.
  let minutes: Double

  /// The title of the time that contains it.
  let limitTitle: String

  /// The limiting time logged, in minutes.
  let limitMinutes: Double

  /// Whether the limiting time is total time.
  let isLimitedByTotalTime: Bool

  var message: String {
    isLimitedByTotalTime
      ? String(localized: "\(title) exceeds total time.", bundle: .module)
      : String(localized: "\(title) exceeds \(limitTitle).", bundle: .module)
  }

  var explanation: String? {
    String(
      localized:
        "\(title) of \(FlightTimeText.hours(minutes, comparedWith: limitMinutes)) is part of \(limitTitle) of \(FlightTimeText.hours(limitMinutes, comparedWith: minutes)), so it can’t be longer.",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized: "Lower the time to fit, or correct \(limitTitle) if it is understated.",
      bundle: .module
    )
  }
}

/// Actual and simulated instrument time that together exceed total time.
struct InstrumentTimesFacts: FindingFacts {
  /// The actual instrument time logged, in minutes.
  let actualMinutes: Double

  /// The simulated instrument time logged, in minutes.
  let simulatedMinutes: Double

  /// The total time logged, in minutes.
  let totalMinutes: Double

  var message: String {
    String(localized: "Instrument times together exceed total time.", bundle: .module)
  }

  var explanation: String? {
    String(
      localized:
        "Actual and simulated instrument time are separate periods, so together they can’t be longer than the flight.",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized: "Correct the instrument times, or the total time if it is understated.",
      bundle: .module
    )
  }
}
