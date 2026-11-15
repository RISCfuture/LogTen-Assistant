import Foundation
import LogbookModel

/// Flags out, off, on and in times entered out of order, with a diagnosis of likely date
/// errors.
struct TimestampOrderCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.timestampOrder] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    for flight in context.flights {
      let known = events(of: flight)
      for (earlier, later) in zip(known, known.dropFirst()) where later.time < earlier.time {
        collector.emit(
          .timestampOrder,
          [flight.id],
          facts: TimestampOrderFacts(
            earlier: earlier.event,
            earlierTime: earlier.time,
            later: later.event,
            laterTime: later.time
          ),
          severity: .discrepancy,
          corrections: swapOptions(earlier, later, in: known, of: flight)
        )
      }
      collector.attachTimeDiagnosis(of: flight, toFindingsOf: rules, context: context)
    }
  }

  /// An option that swaps the two times, offered when doing so puts every time in order.
  private func swapOptions(
    _ earlier: (event: FlightEvent, time: Date),
    _ later: (event: FlightEvent, time: Date),
    in known: [(event: FlightEvent, time: Date)],
    of flight: AuditedFlight
  ) -> [CorrectionOption] {
    let swapped = known.map {
      $0.event == earlier.event ? later.time : $0.event == later.event ? earlier.time : $0.time
    }
    guard zip(swapped, swapped.dropFirst()).allSatisfy({ $0 <= $1 }) else { return [] }
    return [
      CorrectionOption(
        title: String(
          localized: "Swap \(earlier.event.title) and \(later.event.title)",
          bundle: .module
        ),
        detail: String(
          localized: "The \(earlier.event.title) and \(later.event.title) times trade places.",
          bundle: .module
        ),
        changes: [
          flight.change(earlier.event.field, to: .date(later.time)),
          flight.change(later.event.field, to: .date(earlier.time))
        ]
      )
    ]
  }

  private func events(of flight: AuditedFlight) -> [(event: FlightEvent, time: Date)] {
    let events = flight.flight.events
    return zip(FlightEvent.allCases, [events.out, events.off, events.on, events.in]).compactMap {
      event,
      time in time.map { (event, $0) }
    }
  }
}

/// One of the four moments of a flight, in the order they happen.
enum FlightEvent: String, CaseIterable, Codable, Sendable {
  case out
  case off
  case on
  case `in`

  /// The name the event is shown by.
  var title: String {
    switch self {
      case .out: String(localized: "Out", bundle: .module)
      case .off: String(localized: "Off", bundle: .module)
      case .on: String(localized: "On", bundle: .module)
      case .in: String(localized: "In", bundle: .module)
    }
  }

  /// The field that holds the event's time.
  var field: LogTenFieldKey {
    switch self {
      case .out: .flightActualDepartureTime
      case .off: .flightTakeoffTime
      case .on: .flightLandingTime
      case .in: .flightActualArrivalTime
    }
  }
}

/// Flight times entered out of order.
struct TimestampOrderFacts: FindingFacts {
  /// The event that should come first.
  let earlier: FlightEvent

  /// When it is logged.
  let earlierTime: Date

  /// The event that should come after it.
  let later: FlightEvent

  /// When it is logged.
  let laterTime: Date

  var message: String {
    String(localized: "\(later.title) precedes \(earlier.title).", bundle: .module)
  }

  var explanation: String? {
    String(
      localized:
        "Out, off, on and in are the four moments of a flight in order, so none can be earlier than the one before it.",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized:
        "Check the date and clock time of each. If two times were entered in each other’s boxes, swap them.",
      bundle: .module
    )
  }
}
