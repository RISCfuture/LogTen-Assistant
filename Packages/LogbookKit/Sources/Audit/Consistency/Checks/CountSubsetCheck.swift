import Foundation
import LogbookModel

/// Flags landing and takeoff counts above the counts that contain them, and night full stops
/// logged without total full stops.
struct CountSubsetCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.missingFullStops, .nightFullStopsSubset, .countSubset] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    let nightFullStops = context.mapping[.nightFullStops].map(AuditedFlight.name)
    let pairs = countSubsets(nightFullStops: nightFullStops)
    for flight in context.flights {
      for (child, parent) in pairs {
        check(child, parent, nightFullStops: nightFullStops, of: flight, context, &collector)
      }
    }
  }

  /// The count pairs whose first member must not exceed the second, by lowercased attribute
  /// name. Pairs that need an unmapped role are left out.
  private func countSubsets(nightFullStops: String?) -> [(child: String, parent: String)] {
    let nightPairs = nightFullStops.map { [($0, "fullstops"), ($0, "nightlandings")] } ?? []
    return nightPairs + [
      ("fullstops", "totallandings"), ("nightlandings", "totallandings"),
      ("daylandings", "totallandings"), ("nighttakeoffs", "totaltakeoffs"),
      ("daytakeoffs", "totaltakeoffs")
    ]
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
    let isNightFullStops = child == nightFullStops && parent == "fullstops"
    let total = flight.number(parent)
    if isNightFullStops && (total ?? 0) == 0 {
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
