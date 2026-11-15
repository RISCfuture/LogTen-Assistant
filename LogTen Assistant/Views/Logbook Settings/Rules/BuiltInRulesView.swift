import Audit
import LogbookModel
import Regulations
import SwiftUI

/// Every built-in rule in an outline table, grouped as regulations, each category of consistency
/// checks, and the other audit rules, each with a checkbox that switches it on or off.
struct BuiltInRulesView: View {
  @Binding var rules: RuleSettings

  /// Whether to expand the regulations, such as to point out one of them.
  let revealsRegulations: Bool

  @State private var showsOnlyRulesOff = false
  @State private var expandedCategories = Set<ConsistencyCategory>()
  @AppStorage("rulesSettings.regulationsExpanded")
  private var regulationsExpanded = true
  @AppStorage("rulesSettings.otherRulesExpanded")
  private var otherRulesExpanded = false

  private var groups: [RuleGroup] { RuleGroup.all.filter { !$0.switches.isEmpty } }

  private var shownGroups: [RuleGroup] {
    guard showsOnlyRulesOff else { return groups }
    return groups.compactMap { $0.filtered { !$0.isOn(in: rules) } }
  }

  private var allSwitches: [RuleSwitch] { groups.flatMap(\.switches) }

  var body: some View {
    VStack(alignment: .leading) {
      Text("Rules you turn off report nothing the next time the audit runs.")
        .foregroundStyle(.secondary)
      VStack {
        RuleTable(groups: shownGroups, rules: $rules) { group in
          isExpanded(group)
        }
        HStack {
          Toggle("Show only rules that are off", isOn: $showsOnlyRulesOff)
            .accessibilityIdentifier("rulesSettings.showsOnlyRulesOff")
          Spacer()
          Text(
            "\(allSwitches.count { $0.isOn(in: rules) }, format: .number) of \(allSwitches.count, format: .number) on"
          )
          .foregroundStyle(.secondary)
        }
        .font(.callout)
      }
    }
    .padding()
    .onAppear { if revealsRegulations { regulationsExpanded = true } }
  }

  /**
   Creates the table of built-in rules.

   - Parameters:
     - rules: The rule settings the checkboxes edit.
     - revealsRegulations: Whether to expand the regulations, such as to point out one of them.
     - showsOnlyRulesOff: Whether the table starts filtered to the rules that are off.
   */
  init(rules: Binding<RuleSettings>, revealsRegulations: Bool, showsOnlyRulesOff: Bool = false) {
    _rules = rules
    self.revealsRegulations = revealsRegulations
    _showsOnlyRulesOff = State(initialValue: showsOnlyRulesOff)
  }

  /// Whether a group shows its rules: always while filtering, so no match is hidden.
  private func isExpanded(_ group: RuleGroup) -> Binding<Bool> {
    Binding {
      showsOnlyRulesOff || isStoredExpanded(group)
    } set: { isExpanded in
      setStoredExpanded(group, isExpanded)
    }
  }

  private func isStoredExpanded(_ group: RuleGroup) -> Bool {
    switch group.kind {
      case .regulations: regulationsExpanded
      case .checks(let category): expandedCategories.contains(category)
      case .otherAuditRules: otherRulesExpanded
    }
  }

  private func setStoredExpanded(_ group: RuleGroup, _ isExpanded: Bool) {
    switch group.kind {
      case .regulations:
        regulationsExpanded = isExpanded
      case .checks(let category):
        if isExpanded {
          expandedCategories.insert(category)
        } else {
          expandedCategories.remove(category)
        }
      case .otherAuditRules:
        otherRulesExpanded = isExpanded
    }
  }
}

/// The outline of rule groups, each expandable to its rules.
private struct RuleTable: View {
  let groups: [RuleGroup]
  @Binding var rules: RuleSettings
  let isExpanded: (RuleGroup) -> Binding<Bool>

  var body: some View {
    Table(of: RuleRow.self) {
      TableColumn("Rule") { row in RuleNameCell(row: row, rules: $rules) }
        .width(min: 180, ideal: 240)
      TableColumn("Description") { row in RuleDescriptionCell(row: row, rules: rules) }
    } rows: {
      ForEach(groups) { group in
        DisclosureTableRow(RuleRow(group: group), isExpanded: isExpanded(group)) {
          ForEach(group.shownSwitches) { TableRow(RuleRow(switch: $0)) }
        }
      }
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .accessibilityIdentifier("rulesSettings.table")
  }
}

/// A group's title, or a rule's checkbox.
private struct RuleNameCell: View {
  let row: RuleRow
  @Binding var rules: RuleSettings

  var body: some View {
    switch row.content {
      case .group(let group):
        Text(group.title)
          .help(group.title)
          .accessibilityIdentifier(group.accessibilityIdentifier)
      case .rule(let ruleSwitch):
        if let target = ruleSwitch.target {
          RuleToggle(ruleSwitch: ruleSwitch, rules: $rules).spotlightTarget(target)
        } else {
          RuleToggle(ruleSwitch: ruleSwitch, rules: $rules)
        }
    }
  }
}

/// The checkbox that switches a rule on or off, titled with the rule.
private struct RuleToggle: View {
  let ruleSwitch: RuleSwitch
  @Binding var rules: RuleSettings

  var body: some View {
    Toggle(ruleSwitch.title, isOn: $rules.binding(for: ruleSwitch))
      .toggleStyle(.checkbox)
      .help(ruleSwitch.title)
      .accessibilityIdentifier("rulesSettings.rule.\(ruleSwitch.accessibilityName)")
  }
}

/// How many of a group's rules are on, or what a rule looks for.
private struct RuleDescriptionCell: View {
  let row: RuleRow
  let rules: RuleSettings

  var body: some View {
    switch row.content {
      case .group(let group):
        Text(
          "\(group.switches.count { $0.isOn(in: rules) }, format: .number) of \(group.switches.count, format: .number) on"
        )
        .foregroundStyle(.secondary)
      case .rule(let ruleSwitch):
        Text(ruleSwitch.description)
          .foregroundStyle(.secondary)
          .help(ruleSwitch.description)
    }
  }
}

/// A row of the rule table: a group, or one of its rules.
private struct RuleRow: Identifiable {
  /// The row's identity; a regulation's is the setting Logbook Settings points out, so the page
  /// can scroll to it.
  let id: AnyHashable
  let content: Content

  /// Creates the row for a group.
  init(group: RuleGroup) {
    id = AnyHashable(group.kind)
    content = .group(group)
  }

  /// Creates the row for a rule.
  init(switch ruleSwitch: RuleSwitch) {
    id = ruleSwitch.target.map(AnyHashable.init) ?? AnyHashable(ruleSwitch.id)
    content = .rule(ruleSwitch)
  }

  /// What a row shows.
  enum Content {
    case group(RuleGroup)
    case rule(RuleSwitch)
  }
}

/// A group of rules in the table.
private struct RuleGroup: Identifiable {
  /// Every group, in the order the table shows them.
  static var all: [Self] {
    let regulations = RegulationRule.allCases.map(RuleSwitch.init(regulation:))
    let checks = ConsistencyCategory.allCases.map { category in
      Self(
        kind: .checks(category),
        switches: category.rules.filter(\.isImplemented).map(RuleSwitch.init(check:))
      )
    }
    .filter { !$0.switches.isEmpty }
    let otherRules = RuleDisplay.auditRules.map(RuleSwitch.init(auditRule:))
    return [Self(kind: .regulations, switches: regulations)] + checks
      + [Self(kind: .otherAuditRules, switches: otherRules)]
  }

  let kind: Kind

  /// Every rule in the group.
  let switches: [RuleSwitch]

  /// The rules the table lists beneath the group.
  private(set) var shownSwitches: [RuleSwitch]

  var id: Kind { kind }

  /// The group's title.
  var title: String {
    switch kind {
      case .regulations: String(localized: "Regulations")
      case .checks(let category): category.title
      case .otherAuditRules: String(localized: "Other Audit Rules")
    }
  }

  /// The identifier UI tests find the group's row by.
  var accessibilityIdentifier: String {
    switch kind {
      case .regulations: "rulesSettings.regulations"
      case .checks(let category): "rulesSettings.category.\(category.rawValue)"
      case .otherAuditRules: "rulesSettings.otherAuditRules"
    }
  }

  /// Creates a group that lists all its rules.
  init(kind: Kind, switches: [RuleSwitch]) {
    self.kind = kind
    self.switches = switches
    shownSwitches = switches
  }

  /// The group listing only the rules that pass a test, or `nil` if none do.
  func filtered(_ isIncluded: (RuleSwitch) -> Bool) -> Self? {
    var group = self
    group.shownSwitches = switches.filter(isIncluded)
    return group.shownSwitches.isEmpty ? nil : group
  }

  /// The kinds of group.
  enum Kind: Hashable {
    case regulations
    case checks(ConsistencyCategory)
    case otherAuditRules
  }
}

/// A rule the user can switch on or off.
private struct RuleSwitch: Identifiable {
  let id: RuleID
  let title: String
  let description: String
  let isEnabledByDefault: Bool

  /// The rule's name in its checkbox's accessibility identifier.
  let accessibilityName: String

  /// The setting Logbook Settings points out for the rule, if it can point it out.
  let target: SettingsTarget?

  /// Creates the switch for a regulation, described by its citation.
  init(regulation: RegulationRule) {
    id = regulation.id
    title = regulation.title
    description = regulation.citation
    isEnabledByDefault = true
    accessibilityName = regulation.rawValue
    target = .rule(regulation)
  }

  /// Creates the switch for a consistency check, described by what it looks for.
  init(check: ConsistencyRule) {
    id = check.id
    title = check.title
    description = check.summary
    isEnabledByDefault = check.isEnabledByDefault
    accessibilityName = check.rawValue
    target = nil
  }

  /// Creates the switch for another audit rule.
  init(auditRule: RuleID) {
    id = auditRule
    title = RuleDisplay.title(of: auditRule)
    description = ""
    isEnabledByDefault = true
    accessibilityName = auditRule.rawValue
    target = nil
  }

  /// Whether the rule runs under some settings.
  func isOn(in rules: RuleSettings) -> Bool {
    rules.isEnabled(id, byDefault: isEnabledByDefault)
  }
}

extension Binding<RuleSettings> {
  /// Whether a rule runs, as a binding for its checkbox.
  fileprivate func binding(for ruleSwitch: RuleSwitch) -> Binding<Bool> {
    Binding<Bool> {
      ruleSwitch.isOn(in: wrappedValue)
    } set: { isOn in
      wrappedValue.setEnabled(isOn, ruleSwitch.id, byDefault: ruleSwitch.isEnabledByDefault)
    }
  }
}

#Preview("Built-In Rules") {
  @Previewable @State var rules = RuleSettings(
    disabledRules: [RegulationRule.noSICCurrency.id, ConsistencyRule.seatTime.id]
  )
  BuiltInRulesView(rules: $rules, revealsRegulations: false)
    .frame(width: 600, height: 440)
}

#Preview("Only Rules That Are Off") {
  @Previewable @State var rules = RuleSettings(
    disabledRules: [
      RegulationRule.noSICCurrency.id, ConsistencyRule.seatTime.id, ConsistencyRule.futureDate.id,
      ConsistencyRule.incompletePerson.id, RuleID(rawValue: "telemetry_hold_candidates")
    ]
  )
  BuiltInRulesView(rules: $rules, revealsRegulations: false, showsOnlyRulesOff: true)
    .frame(width: 600, height: 440)
}
