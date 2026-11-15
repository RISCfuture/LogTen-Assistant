import Foundation
import LogbookModel

/// Finds entries whose out-to-in intervals overlap, noting when a duration finding with date
/// alternatives may explain the overlap.
struct OverlapCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.flightOverlap] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    let timed = context.flights.compactMap { flight -> (AuditedFlight, Date, Date)? in
      guard let out = flight.flight.events.out, let `in` = flight.flight.events.in else {
        return nil
      }
      return (flight, out, `in`)
    }
    .sorted { ($0.1, $0.0.id) < ($1.1, $1.0.id) }

    let recordsWithCandidates = recordsWithDateErrorCandidates(in: collector)
    for (index, (first, firstOut, firstIn)) in timed.enumerated() {
      for (second, secondOut, secondIn) in timed[(index + 1)...] {
        if secondOut >= firstIn { break }
        let finding = collector.emit(
          .flightOverlap,
          [first.id, second.id],
          facts: OverlapFacts(
            firstOut: firstOut,
            firstIn: firstIn,
            secondOut: secondOut,
            secondIn: secondIn
          ),
          severity: .questionable
        )
        guard finding.recordIDs.contains(where: recordsWithCandidates.contains) else { continue }
        collector.attach(
          FindingAnalysis(
            summary: String(
              localized:
                "This overlap may be a consequence of a date error. Review the linked duration finding before changing either flight.",
              bundle: .module
            )
          ),
          to: finding.id
        )
      }
    }
  }

  private func recordsWithDateErrorCandidates(in collector: FindingCollector) -> Set<RecordID> {
    let findings = collector.findings.filter {
      $0.rule == ConsistencyRule.blockDuration.id
        || $0.rule == ConsistencyRule.implausibleDuration.id
    }
    return Set(
      findings.filter { collector.analysis(of: $0.id)?.dateErrorCandidates.isEmpty == false }
        .flatMap(\.recordIDs)
    )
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

  var message: String {
    String(
      localized: "The logged flight intervals overlap; verify pilot attribution.",
      bundle: .module
    )
  }
}
