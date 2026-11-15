import Foundation
import LogbookModel

/// Flags full stops above landings, night full stops above full stops or night landings, night
/// full stops logged without total full stops, and landings logged without the full stops the
/// pilot usually records.
struct CountSubsetCheck: ConsistencyCheck {
  private static let totalLandings = "totallandings"
  private static let fullStops = "fullstops"

  var rules: [ConsistencyRule] {
    [.missingFullStops, .nightFullStopsSubset, .countSubset, .fullStopsNotLogged]
  }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    let nightFullStops = context.mapping[.nightFullStops].map(AuditedFlight.name)
    let pairs = countSubsets(nightFullStops: nightFullStops)
    let logsFullStops = FlightHabit(
      over: context.flights,
      similarity: .aircraftType,
      when: { $0.flight.counts.landings > 0 },
      records: { $0.flight.counts.fullStops > 0 }
    )
    for flight in context.flights {
      for (child, parent) in pairs {
        check(child, parent, nightFullStops: nightFullStops, of: flight, context, &collector)
      }
      if logsFullStops.isUsual(for: flight) {
        checkFullStopsLogged(flight, context, &collector)
      }
    }
  }

  private func checkFullStopsLogged(
    _ flight: AuditedFlight,
    _ context: ConsistencyContext,
    _ collector: inout FindingCollector
  ) {
    let counts = flight.flight.counts
    guard counts.landings > 0, counts.fullStops == 0 else { return }
    collector.emit(
      .fullStopsNotLogged,
      [flight.id],
      facts: FullStopsNotLoggedFacts(landings: counts.landings),
      corrections: fullStopCorrections(for: flight, context)
    )
  }

  /// A single landing is certainly a full stop, and a night one a night full stop. Several
  /// landings give no way to tell which were full stops, so nothing is offered.
  private func fullStopCorrections(
    for flight: AuditedFlight,
    _ context: ConsistencyContext
  ) -> [CorrectionOption] {
    let counts = flight.flight.counts
    guard counts.landings == 1 else { return [] }
    return [
      CorrectionOption(
        title: String(localized: "Log the Landing as a Full Stop", bundle: .module),
        detail: String(
          localized: "Full Stops becomes 1; a flight’s only landing is a full stop.",
          bundle: .module
        ),
        changes: [flight.change(.flightFullStops, to: .integer(1))],
        optionalEdits: nightFullStopsEdit(for: flight, context).map { [$0] } ?? []
      )
    ]
  }

  private func nightFullStopsEdit(
    for flight: AuditedFlight,
    _ context: ConsistencyContext
  ) -> OptionalEdit? {
    guard flight.flight.counts.nightLandings == 1,
      let nightFullStops = context.mapping[.nightFullStops],
      !flight.hasPositive(AuditedFlight.name(of: nightFullStops))
    else { return nil }
    return OptionalEdit(
      title: String(localized: "Also Set Night Full Stops to 1", bundle: .module),
      changes: [flight.change(nightFullStops, to: .integer(1))]
    )
  }

  /// The count pairs whose first member must not exceed the second, by lowercased attribute
  /// name. Pairs that need an unmapped role are left out.
  private func countSubsets(nightFullStops: String?) -> [(child: String, parent: String)] {
    let nightPairs = nightFullStops.map { [($0, Self.fullStops), ($0, "nightlandings")] } ?? []
    return nightPairs + [(Self.fullStops, Self.totalLandings)]
  }

  /// The landings LogTen totals from the day and night counts.
  private func totalLandings(of flight: AuditedFlight) -> Double {
    Double(flight.flight.counts.landings)
  }

  private func check(
    _ child: String,
    _ parent: String,
    nightFullStops: String?,
    of flight: AuditedFlight,
    _ context: ConsistencyContext,
    _ collector: inout FindingCollector
  ) {
    guard let count = flight.number(child), count > 0 else { return }
    let isNightFullStops = child == nightFullStops
    let total = parent == Self.totalLandings ? totalLandings(of: flight) : flight.number(parent)
    if isNightFullStops && parent == Self.fullStops && (total ?? 0) == 0 {
      collector.emit(
        .missingFullStops,
        [flight.id],
        facts: MissingFullStopsFacts(nightFullStops: count),
        severity: .questionable
      )
    } else if let total, count > total {
      let childTitle = context.title(of: child, in: flight)
      let parentTitle = context.title(of: parent, in: flight)
      collector.emit(
        isNightFullStops ? .nightFullStopsSubset : .countSubset,
        [flight.id],
        facts: CountSubsetFacts(
          childTitle: childTitle,
          childCount: count,
          parentTitle: parentTitle,
          parentCount: total
        ),
        severity: .discrepancy
      )
    }
  }
}

/// An entry that logs night full stops but no total full stops.
struct MissingFullStopsFacts: FindingFacts {
  /// The night full stops logged.
  let nightFullStops: Double

  var message: String {
    String(
      localized: "Night full stops are recorded but total full stops are missing.",
      bundle: .module
    )
  }
}

/// Landings logged without full stops, where the pilot usually logs them.
struct FullStopsNotLoggedFacts: FindingFacts {
  /// The landings logged.
  let landings: UInt

  var message: String {
    String(localized: "Landings are logged, but full stops are not.", bundle: .module)
  }

  var explanation: String? {
    String(
      localized:
        "Full stops count toward night and passenger-carrying currency. You usually log them on similar flights, so leaving them out is worth a look.",
      bundle: .module
    )
  }
}

/// A takeoff or landing count that exceeds the count that contains it.
struct CountSubsetFacts: FindingFacts {
  /// The title of the count that must not exceed the other.
  let childTitle: String

  /// The count logged for it.
  let childCount: Double

  /// The title of the count that contains it.
  let parentTitle: String

  /// The count logged for it.
  let parentCount: Double

  var message: String {
    String(localized: "\(childTitle) exceeds \(parentTitle).", bundle: .module)
  }
}
