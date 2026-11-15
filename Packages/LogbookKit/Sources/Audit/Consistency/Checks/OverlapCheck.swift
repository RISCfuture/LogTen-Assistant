import Foundation
import LogbookModel

/**
 Finds entries whose out-to-in intervals overlap.

 When one of the two entries has an out or in time a whole number of days off, which the time
 diagnosis finds by fitting out to in to total time, and moving that time removes the overlap,
 the finding names the error and offers moving the time.
 */
struct OverlapCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.flightOverlap] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    let timed = context.flights.compactMap(TimedFlight.init).sorted {
      ($0.out, $0.flight.id) < ($1.out, $1.flight.id)
    }
    for (index, first) in timed.enumerated() {
      for second in timed[(index + 1)...] {
        if second.out >= first.in { break }
        let dateError = dateError(removingOverlapOf: first, and: second, context)
        collector.emit(
          .flightOverlap,
          [first.flight.id, second.flight.id],
          facts: OverlapFacts(
            firstOut: first.out,
            firstIn: first.in,
            secondOut: second.out,
            secondIn: second.in,
            dateError: dateError?.facts
          ),
          severity: .questionable,
          corrections: dateError.map { [$0.correction] } ?? []
        )
      }
    }
  }

  /// The first day-offset error in either entry whose correction removes the overlap.
  private func dateError(
    removingOverlapOf first: TimedFlight,
    and second: TimedFlight,
    _ context: ConsistencyContext
  ) -> (facts: OverlapDateError, correction: CorrectionOption)? {
    [(first, second, OverlapDateError.Entry.earlier), (second, first, .later)].lazy
      .compactMap { flight, other, entry in
        dayShift(of: flight, clearing: other, context).flatMap { candidate in
          flight.flight.dateCorrection(candidate).map {
            (
              OverlapDateError(entry: entry, candidate: candidate, loggedMinutes: flight.minutes),
              $0
            )
          }
        }
      }
      .first
  }

  /// A diagnosed day shift of one endpoint of a flight that moves it clear of another.
  private func dayShift(
    of flight: TimedFlight,
    clearing other: TimedFlight,
    _ context: ConsistencyContext
  ) -> DateErrorCandidate? {
    context.timeDiagnosis(of: flight.flight)?.dateErrorCandidates.first { candidate in
      candidate.movesOneEndpoint && (candidate.in <= other.out || candidate.out >= other.in)
    }
  }
}

/// A flight with both out and in times.
private struct TimedFlight {
  private static let secondsPerMinute = 60.0

  let flight: AuditedFlight
  let out: Date
  let `in`: Date

  /// The minutes from out to in.
  var minutes: Double { out.distance(to: `in`) / Self.secondsPerMinute }

  init?(_ flight: AuditedFlight) {
    guard let out = flight.flight.events.out, let `in` = flight.flight.events.in else {
      return nil
    }
    self.flight = flight
    self.out = out
    self.in = `in`
  }
}

extension DateErrorCandidate {
  /// Whether the alternative moves only one of out and in, by whole days.
  fileprivate var movesOneEndpoint: Bool {
    !swapsOutAndIn && (outDayShift == 0) != (inDayShift == 0)
  }
}

/// Entries whose out-to-in intervals overlap.
struct OverlapFacts: FindingFacts {
  /// The out time of the entry that starts first.
  let firstOut: Date

  /// The in time of the entry that starts first.
  let firstIn: Date

  /// The out time of the entry that starts second.
  let secondOut: Date

  /// The in time of the entry that starts second.
  let secondIn: Date

  /// A day-offset error in one entry whose correction removes the overlap, if there is one.
  let dateError: OverlapDateError?

  var message: String {
    dateError?.message
      ?? String(localized: "The flights’ out-to-in intervals overlap.", bundle: .module)
  }

  var explanation: String? {
    String(
      localized:
        "One flight’s out time is before the other’s in time, so either a time or date was mistyped or the entries record the same flight.",
      bundle: .module
    )
  }

  var recommendation: String? {
    guard dateError == nil else {
      return String(
        localized:
          "Check the date against recordings or adjacent flights before moving the time.",
        bundle: .module
      )
    }
    return String(
      localized:
        "Check the out and in times and dates of both entries. If both are right, keep them as logged.",
      bundle: .module
    )
  }
}

/// An out or in time a whole number of days off, which moving removes an overlap.
struct OverlapDateError: Encodable, Hashable, Sendable {
  /// The entry with the error.
  let entry: Entry

  /// The time that is off.
  let endpoint: Endpoint

  /// How many days the time moves to correct it: negative to move it earlier.
  let dayShift: Int

  /// The logged minutes from out to in.
  let loggedMinutes: Double

  /// A sentence naming the error and its correction, such as “The later entry’s In time looks a
  /// day late (out to in is 24.8 hours); moving it a day earlier removes the overlap.”
  var message: String {
    let span = FlightTimeText.span(UInt(max(0, loggedMinutes.rounded())))
    return dayShift < 0
      ? String(
        localized:
          "\(entryTitle)’s \(endpointTitle) time looks \(days) late (out to in is \(span)); moving it \(days) earlier removes the overlap.",
        bundle: .module
      )
      : String(
        localized:
          "\(entryTitle)’s \(endpointTitle) time looks \(days) early (out to in is \(span)); moving it \(days) later removes the overlap.",
        bundle: .module
      )
  }

  private var entryTitle: String {
    switch entry {
      case .earlier: String(localized: "The earlier entry", bundle: .module)
      case .later: String(localized: "The later entry", bundle: .module)
    }
  }

  private var endpointTitle: String {
    switch endpoint {
      case .out: String(localized: "Out", bundle: .module)
      case .in: String(localized: "In", bundle: .module)
    }
  }

  private var days: String {
    abs(dayShift) == 1
      ? String(localized: "a day", bundle: .module)
      : String(localized: "\(abs(dayShift)) days", bundle: .module)
  }

  init(entry: Entry, candidate: DateErrorCandidate, loggedMinutes: Double) {
    self.entry = entry
    endpoint = candidate.outDayShift == 0 ? .in : .out
    dayShift = endpoint == .in ? candidate.inDayShift : candidate.outDayShift
    self.loggedMinutes = loggedMinutes
  }

  /// Which of the two overlapping entries, ordered by out time, has the error.
  enum Entry: String, Encodable, Sendable {
    case earlier
    case later
  }

  /// Which time is off.
  enum Endpoint: String, Encodable, Sendable {
    case out
    case `in`
  }
}
