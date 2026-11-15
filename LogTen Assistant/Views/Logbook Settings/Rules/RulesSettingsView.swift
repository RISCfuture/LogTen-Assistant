import LogbookModel
import Regulations
import SwiftUI

/// Logbook Settings ▸ Rules: which rules run, custom rules, currency events confirmed outside the
/// logbook, places that aren't airports, and tolerances, each chosen from a list on the leading
/// side.
struct RulesSettingsView: View {
  @Binding var rules: RuleSettings
  let customFields: [CustomFieldDefinition]

  /// Whether to expand the regulations, such as to point out one of them.
  var revealsRegulations = false

  @State private var section: RulesSettingsSection? = .builtIn

  var body: some View {
    HSplitView {
      List(RulesSettingsSection.allCases, selection: $section) { section in
        Text(section.title)
          .accessibilityIdentifier("rulesSettings.section.\(section.rawValue)")
      }
      .listStyle(.sidebar)
      .frame(minWidth: 130, idealWidth: 140, maxWidth: 200)
      .accessibilityIdentifier("rulesSettings.sections")
      RulesSettingsDetail(
        section: section ?? .builtIn,
        rules: $rules,
        customFields: customFields,
        revealsRegulations: revealsRegulations
      )
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
}

/// A part of the Rules page, listed on its leading side.
enum RulesSettingsSection: String, CaseIterable, Identifiable {
  /// The regulations, consistency checks and other audit rules, each switched on or off.
  case builtIn = "built_in"
  /// The user's own consistency rules.
  case custom
  /// Currency events the pilot confirms outside the logbook.
  case confirmedEvents = "confirmed_events"
  /// Places that aren't airports, and how far values may differ and still agree.
  case placesAndTolerances = "places_and_tolerances"

  var id: Self { self }

  /// The section's name in the list.
  var title: LocalizedStringResource {
    switch self {
      case .builtIn: "Built-In Rules"
      case .custom: "Custom Rules"
      case .confirmedEvents: "Currency Events"
      case .placesAndTolerances: "Places & Tolerances"
    }
  }
}

/// The selected section's settings.
private struct RulesSettingsDetail: View {
  let section: RulesSettingsSection
  @Binding var rules: RuleSettings
  let customFields: [CustomFieldDefinition]
  let revealsRegulations: Bool

  var body: some View {
    switch section {
      case .builtIn:
        BuiltInRulesView(rules: $rules, revealsRegulations: revealsRegulations)
      case .custom:
        CustomRulesView(rules: $rules.customRules, customFields: customFields)
      case .confirmedEvents:
        ConfirmedEventsView(events: $rules.confirmedCurrencyEvents)
      case .placesAndTolerances:
        PlacesAndTolerancesForm(rules: $rules)
    }
  }
}

#Preview("In Logbook Settings", traits: .sampleSession { $0.logbookSettingsPage = .rules }) {
  @Environment(LogbookSession.self)
  @Previewable var session
  LogbookSettingsSheet(session: session)
}

#Preview(
  "Regulation Pointed Out",
  traits: .sampleSession { session in
    session.spotlitSettings = [.rule(.noNVGCurrency)]
    session.logbookSettingsPage = .rules
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  LogbookSettingsSheet(session: session)
}
