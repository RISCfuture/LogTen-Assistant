import Foundation
import LogbookModel

/// Flags custom time fields that exceed total time, each compared with total time on its own.
struct CustomTimeBoundsCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.customTimeBounds] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    let toleranceMinutes = context.tolerances.timeToleranceMinutes
    for flight in context.flights where !flight.isSimulator {
      guard let total = flight.number("totaltime") else { continue }
      for key in context.options.boundedCustomTimeFields {
        guard let logged = flight.number(AuditedFlight.name(of: key)),
          logged > total + Double(toleranceMinutes)
        else {
          continue
        }
        let label = context.logbook.customField(for: key)?.title ?? key.rawValue
        let finding = collector.emit(
          .customTimeBounds,
          [flight.id],
          facts: CustomTimeBoundsFacts(
            field: key,
            label: label,
            loggedMinutes: logged,
            totalMinutes: total
          ),
          severity: .discrepancy
        )
        collector.attach(followUp(label: label, logged: logged, total: total), to: finding.id)
      }
    }
  }

  private func followUp(label: String, logged: Double, total: Double) -> FindingAnalysis {
    FindingAnalysis(
      summary: String(
        localized:
          "Review \(label): \(logged, format: .number.grouping(.never)) minutes versus total \(total, format: .number.grouping(.never)) minutes.",
        bundle: .module
      ),
      notes: [
        String(
          localized:
            "Each configured field is checked on its own; overlapping categories aren’t added together.",
          bundle: .module
        ),
        String(
          localized:
            "Confirm which value is wrong before changing credit. An exact replacement isn’t inferred.",
          bundle: .module
        )
      ]
    )
  }
}

/// A custom time field that exceeds the entry's total time.
struct CustomTimeBoundsFacts: FindingFacts {
  /// The custom field.
  let field: LogTenFieldKey

  /// The field's title.
  let label: String

  /// The minutes logged in the field.
  let loggedMinutes: Double

  /// The entry's total time, in minutes.
  let totalMinutes: Double

  var message: String { String(localized: "\(label) exceeds total time.", bundle: .module) }
}
