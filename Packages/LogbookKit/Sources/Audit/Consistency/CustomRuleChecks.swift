import Foundation
import LogbookModel

/// Evaluates the logbook's user-defined rules on every flight.
struct CustomRuleChecks {
  let rules: [CustomRule]
  let logbook: Logbook

  func check(_ flights: [AuditedFlight], into collector: inout FindingCollector) {
    for rule in rules {
      let field = AuditedFlight.name(of: rule.field)
      let other = rule.other.map(AuditedFlight.name)
      for flight in flights where fails(rule, flight[field], other.flatMap { flight[$0] }) {
        collector.emit(
          rule.findingRule,
          [flight.id],
          facts: CustomRuleFacts(
            kind: rule.kind,
            fieldTitle: logbook.title(of: rule.field),
            value: flight[field],
            otherTitle: rule.other.map(logbook.title),
            otherValue: other.flatMap { flight[$0] }
          ),
          severity: rule.severity
        )
      }
    }
  }

  private func fails(_ rule: CustomRule, _ value: FieldValue?, _ other: FieldValue?) -> Bool {
    switch rule.kind {
      case .subset:
        guard let value = value?.numeric, let other = other?.numeric else { return false }
        return value > other
      case .nonnegative:
        return (value?.numeric ?? 0) < 0
      case .requires:
        return value?.isSet == true && other?.isSet != true
    }
  }
}

/// A flight that fails a rule the pilot defined.
struct CustomRuleFacts: FindingFacts {
  /// What the rule checks.
  let kind: CustomRule.Kind

  /// The title of the field the rule checks.
  let fieldTitle: String

  /// The field's value, if it is set.
  let value: FieldValue?

  /// The title of the field it is checked against, if the rule has one.
  let otherTitle: String?

  /// That field's value, if it is set.
  let otherValue: FieldValue?

  var message: String {
    let other = otherTitle ?? ""
    return switch kind {
      case .subset: String(localized: "\(fieldTitle) exceeds \(other).", bundle: .module)
      case .nonnegative: String(localized: "\(fieldTitle) is negative.", bundle: .module)
      case .requires: String(localized: "\(fieldTitle) is set but \(other) isn’t.", bundle: .module)
    }
  }
}

extension FieldValue {
  /// The value as a number, treating Booleans as 0 or 1 as SQLite stores them.
  fileprivate var numeric: Double? {
    switch self {
      case .integer(let value): Double(value)
      case .number(let value): value
      case .boolean(let value): value ? 1 : 0
      default: nil
    }
  }
}
