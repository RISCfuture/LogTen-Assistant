import Foundation
import LogbookModel

/**
 Flags out-to-in intervals that differ from total time and flights longer than is plausible,
 offering the corrections the time diagnosis finds. An entry whose block time disagrees isn't
 also flagged as implausible while the block-time rule is on.

 Out and in are the reference, so the correction sets total time to the out-to-in time when
 that is plausible and not explained by a date error; out and in themselves change only to undo
 a whole-day or swapped-time error the diagnosis finds. A safety pilot's total time shorter
 than the out-to-in time isn't flagged, since a safety pilot logs only the time the other pilot
 is under the hood.
 */
struct DurationCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.blockDuration, .implausibleDuration] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    for flight in context.flights {
      let elapsed = flight.outToInMinutes
      checkBlockTime(of: flight, elapsed: elapsed, context, into: &collector)
      checkPlausibility(of: flight, elapsed: elapsed, context, into: &collector)
      collector.attachTimeDiagnosis(of: flight, toFindingsOf: rules, context: context)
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
      abs(elapsed - Double(total)) > Double(context.tolerances.timeToleranceMinutes),
      !isSafetyPilotPartialTime(of: flight, elapsed: elapsed, context)
    else { return }
    collector.emit(
      .blockDuration,
      [flight.id],
      facts: BlockDurationFacts(elapsedMinutes: elapsed, loggedMinutes: total),
      severity: .questionable,
      corrections: elapsedOptions(of: flight, context)
        + (context.timeDiagnosis(of: flight)?.dateErrorCandidates ?? [])
        .compactMap(flight.dateCorrection)
    )
  }

  /// Whether a safety pilot logged less than a plausible out-to-in time.
  private func isSafetyPilotPartialTime(
    of flight: AuditedFlight,
    elapsed: Double,
    _ context: ConsistencyContext
  ) -> Bool {
    Double(flight.flight.times.total) < elapsed
      && elapsed <= Double(context.maximumMinutes(for: flight))
      && context.isActingAsSafetyPilot(flight)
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

  /// An option that sets total time to the out-to-in interval, when that interval is reliable
  /// rather than the product of a date error.
  private func elapsedOptions(of flight: AuditedFlight, _ context: ConsistencyContext)
    -> [CorrectionOption]
  {
    guard let block = context.reliableBlockMinutes(of: flight) else { return [] }
    return [
      flight.outToInOption(minutes: Int(block), tolerance: context.tolerances.timeToleranceMinutes)
    ]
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
        "The time between out and in is \(FlightTimeText.hours(elapsedMinutes, comparedWith: Double(loggedMinutes))), but total time is \(FlightTimeText.hours(Double(loggedMinutes), comparedWith: elapsedMinutes)).",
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
