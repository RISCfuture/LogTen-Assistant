import Foundation
import LogbookModel

/// Finds aircraft, places and aircraft types that share an identifier.
struct DuplicateReferenceCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.duplicateReference] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    let logbook = context.logbook
    let types = Dictionary(
      (logbook.aircraft.compactMap(\.type) + logbook.flights.compactMap(\.aircraft?.type))
        .map { ($0.id, $0) }
    ) { first, _ in first }
    report(.aircraft, logbook.aircraft.map { ($0.id, $0.registration) }, into: &collector)
    report(.place, logbook.places.map { ($0.id, $0.ICAO ?? "") }, into: &collector)
    report(.aircraftType, types.values.map { ($0.id, $0.type) }, into: &collector)
  }

  private func report(
    _ kind: DuplicateReferenceFacts.Kind,
    _ records: [(RecordID, String)],
    into collector: inout FindingCollector
  ) {
    var byIdentifier = [String: [RecordID]]()
    for (id, identifier) in records {
      let normalized = identifier.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
      guard !normalized.isEmpty else { continue }
      byIdentifier[normalized, default: []].append(id)
    }
    for (identifier, ids) in byIdentifier where ids.count > 1 {
      let sorted = ids.sorted()
      collector.emit(
        .duplicateReference,
        sorted,
        facts: DuplicateReferenceFacts(kind: kind, identifier: identifier)
      )
    }
  }
}

/// Several records of one kind that share an identifier.
struct DuplicateReferenceFacts: FindingFacts {
  /// The kind of record.
  let kind: Kind

  /// The identifier they share, trimmed and uppercased.
  let identifier: String

  var message: String {
    String(localized: "Several \(kind.title) records use \(identifier).", bundle: .module)
  }

  var explanation: String? {
    String(
      localized:
        "Records that share an identifier split one thing’s flights and totals across several entries.",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized:
        "Merge the records in LogTen so every flight points to one. If they are different things that happen to share an identifier, keep them as logged.",
      bundle: .module
    )
  }

  /// A kind of reference record.
  enum Kind: Codable, Hashable, Sendable {
    case aircraft
    case place
    case aircraftType

    fileprivate var title: String {
      switch self {
        case .aircraft: String(localized: "aircraft", bundle: .module)
        case .place: String(localized: "place", bundle: .module)
        case .aircraftType: String(localized: "aircraft type", bundle: .module)
      }
    }
  }
}
