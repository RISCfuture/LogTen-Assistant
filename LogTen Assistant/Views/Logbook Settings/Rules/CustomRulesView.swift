import LogbookModel
import SwiftUI

/// The user's own consistency rules in a table, each edited in place, with buttons that add and
/// remove them.
struct CustomRulesView: View {
  @Binding var rules: [CustomRule]
  let customFields: [CustomFieldDefinition]

  @State private var selection = Set<RuleID>()

  var body: some View {
    VStack(alignment: .leading) {
      Text("Checks of your own that compare one field of each flight with another.")
        .foregroundStyle(.secondary)
      VStack(alignment: .leading) {
        CustomRuleTable(rules: $rules, customFields: customFields, selection: $selection)
          .onDeleteCommand { removeSelected() }
        AddRemoveButtons(
          addTitle: "Add Rule",
          removeTitle: "Remove Rule",
          identifier: "rulesSettings.customRules",
          canRemove: !selection.isEmpty
        ) {
          add()
        } remove: {
          removeSelected()
        }
      }
    }
    .padding()
  }

  private func add() {
    let rule = CustomRule(
      id: RuleID(rawValue: "rule-\(UUID().uuidString.prefix(8).lowercased())"),
      kind: .subset,
      field: .flightNight,
      other: .flightTotalTime
    )
    rules.append(rule)
    selection = [rule.id]
  }

  private func removeSelected() {
    rules.removeAll { selection.contains($0.id) }
    selection = []
  }
}

/// The custom rules, one per row: the field, what it must do, the field it's compared with, and
/// the severity of what it finds.
private struct CustomRuleTable: View {
  private static let builtInFields: [LogTenFieldKey] = [
    .flightTotalTime, .flightPIC, .flightSIC, .flightNight, .flightCrossCountry,
    .flightActualInstrument, .flightSimulatedInstrument, .flightDualGiven, .flightDualReceived,
    .flightSolo, .flightDayTakeoffs, .flightNightTakeoffs, .flightDayLandings,
    .flightNightLandings, .flightFullStops, .flightHolds
  ]

  @Binding var rules: [CustomRule]
  let customFields: [CustomFieldDefinition]
  @Binding var selection: Set<RuleID>

  private var fields: [LogTenFieldKey] {
    Self.builtInFields + customFields.map(\.key).filter { $0.entity == .flight }
  }

  var body: some View {
    Table(rules, selection: $selection) {
      TableColumn("Field") { rule in
        Picker("Field", selection: binding(for: rule).field) {
          FieldOptions(fields: fields, customFields: customFields)
        }
        .labelsHidden()
      }
      .width(min: 120, ideal: 165)
      TableColumn("Must") { rule in
        Picker("Must", selection: binding(for: rule).kind) {
          ForEach(CustomRule.Kind.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .labelsHidden()
      }
      .width(min: 110, ideal: 135)
      TableColumn("Other Field") { rule in
        if rule.kind != .nonnegative {
          Picker("Other Field", selection: otherField(of: rule)) {
            FieldOptions(fields: fields, customFields: customFields)
          }
          .labelsHidden()
        }
      }
      .width(min: 120, ideal: 165)
      TableColumn("Severity") { rule in
        Picker("Severity", selection: binding(for: rule).severity) {
          ForEach(Severity.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .labelsHidden()
      }
      .width(min: 100, ideal: 120)
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .accessibilityIdentifier("rulesSettings.customRules")
  }

  private func binding(for rule: CustomRule) -> Binding<CustomRule> {
    Binding {
      rules.first { $0.id == rule.id } ?? rule
    } set: { edited in
      guard let index = rules.firstIndex(where: { $0.id == rule.id }) else { return }
      rules[index] = edited
    }
  }

  private func otherField(of rule: CustomRule) -> Binding<LogTenFieldKey> {
    let rule = binding(for: rule)
    return Binding {
      rule.wrappedValue.other ?? .flightTotalTime
    } set: {
      rule.wrappedValue.other = $0
    }
  }
}

/// The fields a custom rule can check, as picker options.
private struct FieldOptions: View {
  let fields: [LogTenFieldKey]
  let customFields: [CustomFieldDefinition]

  var body: some View {
    ForEach(fields, id: \.self) { field in
      Text(LogbookFormat.fieldTitle(field, customFields: customFields)).tag(field)
    }
  }
}

nonisolated extension CustomRule.Kind {
  var title: String {
    switch self {
      case .subset: String(localized: "not exceed")
      case .nonnegative: String(localized: "not be negative")
      case .requires: String(localized: "require")
    }
  }
}

extension PreviewHelper {
  /// Custom rules comparing the sample logbook's fields, of each kind.
  static var customRules: [CustomRule] {
    [
      CustomRule(
        id: RuleID(rawValue: "rule-night"),
        kind: .subset,
        field: .flightNight,
        other: .flightTotalTime
      ),
      CustomRule(
        id: RuleID(rawValue: "rule-holds"),
        kind: .nonnegative,
        field: .flightHolds,
        severity: .questionable
      ),
      CustomRule(
        id: RuleID(rawValue: "rule-instrument"),
        kind: .requires,
        field: .flightActualInstrument,
        other: .flightCrossCountry,
        severity: .discrepancy
      )
    ]
  }
}

#Preview("Custom Rules", traits: .sampleSession()) {
  @Previewable @State var rules = PreviewHelper.customRules
  @Environment(LogbookSession.self)
  @Previewable var session
  CustomRulesView(rules: $rules, customFields: session.logbook?.customFields ?? [])
    .frame(width: 600, height: 440)
}

#Preview("Empty", traits: .sampleSession()) {
  @Previewable @State var rules = [CustomRule]()
  @Environment(LogbookSession.self)
  @Previewable var session
  CustomRulesView(rules: $rules, customFields: session.logbook?.customFields ?? [])
    .frame(width: 600, height: 440)
}
