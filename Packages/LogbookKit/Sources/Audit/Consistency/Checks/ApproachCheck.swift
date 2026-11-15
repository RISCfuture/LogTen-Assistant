import Foundation
import LogbookModel

/// Flags counted approaches with no type, and named approaches without a count.
struct ApproachCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.approachTypeMissing, .approachQuantityMissing] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    for flight in context.flights {
      checkTypes(of: flight, into: &collector)
      checkQuantities(of: flight, into: &collector)
    }
  }

  private func checkTypes(of flight: AuditedFlight, into collector: inout FindingCollector) {
    for approach in flight.flight.approaches where approach.count >= 1 && approach.type == nil {
      collector.emit(
        .approachTypeMissing,
        [flight.id],
        facts: ApproachTypeMissingFacts(approach: approach.id),
        corrections: approach.isNamed ? [] : [removalOption(of: approach, on: flight)]
      )
    }
  }

  private func removalOption(of approach: Approach, on flight: AuditedFlight) -> CorrectionOption {
    CorrectionOption(
      title: String(localized: "Remove the Approach", bundle: .module),
      detail: String(
        localized: "The approach records no type, airport or runway, so it is deleted.",
        bundle: .module
      ),
      changes: [
        FieldChange(
          flightKey: flight.flight.flightKey,
          recordID: approach.id,
          field: .approachQuantity,
          old: .integer(Int(approach.count)),
          new: .integer(0)
        )
      ]
    )
  }

  private func checkQuantities(of flight: AuditedFlight, into collector: inout FindingCollector) {
    for approach in flight.flight.approaches where approach.count < 1 && approach.isNamed {
      collector.emit(
        .approachQuantityMissing,
        [flight.id],
        facts: ApproachQuantityMissingFacts(approach: approach.id)
      )
    }
  }
}

extension Approach {
  /// Whether the approach records a type, place or runway.
  fileprivate var isNamed: Bool { type != nil || place != nil || runway != nil }
}

/// A counted approach that records no type.
struct ApproachTypeMissingFacts: FindingFacts {
  /// The approach record.
  let approach: RecordID

  var message: String { String(localized: "Approach has no type.", bundle: .module) }
}

/// A named approach that records no count.
struct ApproachQuantityMissingFacts: FindingFacts {
  /// The approach record.
  let approach: RecordID

  var message: String {
    String(
      localized: "Named approach has no recorded quantity; no currency credit was inferred.",
      bundle: .module
    )
  }
}
