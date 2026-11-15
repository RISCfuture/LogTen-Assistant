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
        message: String(localized: "Approach has no type.", bundle: .module),
        evidence: ["approach": approach.evidence]
      )
    }
  }

  private func checkQuantities(of flight: AuditedFlight, into collector: inout FindingCollector) {
    for approach in flight.flight.approaches where approach.count < 1 && approach.isNamed {
      collector.emit(
        .approachQuantityMissing,
        [flight.id],
        message: String(
          localized: "Named approach has no recorded quantity; no currency credit was inferred.",
          bundle: .module
        ),
        evidence: ["approach": approach.evidence]
      )
    }
  }
}

extension Approach {
  /// Whether the approach records a type, place or runway.
  fileprivate var isNamed: Bool { type != nil || place != nil || runway != nil }

  /// The approach as finding evidence.
  fileprivate var evidence: JSONValue {
    [
      "id": .string(id.rawValue),
      "type": type.map { .string($0.rawValue) } ?? .null,
      "place": place.map { .string($0.preferredIdentifier) } ?? .null,
      "comment": runway.map(JSONValue.string) ?? .null,
      "quantity": .integer(Int(count))
    ]
  }
}
