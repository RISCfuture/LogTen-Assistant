import LogbookModel
import SwiftUI

/// Settings for one logbook (⌥⌘,), edited as a draft and saved when the user clicks Done.
struct LogbookSettingsSheet: View {
  let session: LogbookSession

  @Environment(\.dismiss)
  private var dismiss
  @State private var draft: LogbookSettings
  @State private var page: LogbookSettingsPage
  @ScaledMetric private var width = 760.0
  @ScaledMetric private var height = 540.0

  var body: some View {
    VStack(spacing: 0) {
      LogbookSettingsTabBar(selection: $page)
        .padding(.vertical)
      Divider()
      PageContent(page: page, draft: $draft, session: session)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .spotlighting(page == session.logbookSettingsPage ? session.spotlitSettings : [])
      Divider()
      ButtonBar {
        dismiss()
      } save: {
        save()
      }
      .padding()
    }
    .frame(width: width, height: height)
  }

  /// Creates the sheet for a session's settings, opened on the page the session names.
  init(session: LogbookSession) {
    self.session = session
    _draft = State(initialValue: session.settings)
    _page = State(initialValue: session.logbookSettingsPage ?? .pilot)
  }

  private func save() {
    let settings = draft
    dismiss()
    Task { await session.apply(settings) }
  }
}

/// The sheet's buttons: help on the leading edge, then Cancel and Done.
private struct ButtonBar: View {
  let cancel: () -> Void
  let save: () -> Void

  var body: some View {
    HStack {
      HelpTopicLink(anchor: .logbookSettings, accessibilityIdentifier: "logbookSettings.help")
      Spacer()
      Button("Cancel") { cancel() }
        .keyboardShortcut(.cancelAction)
        .accessibilityIdentifier("logbookSettings.cancel")
      Button("Done") { save() }
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier("logbookSettings.done")
    }
  }
}

/// The page of the draft that the tab bar selects.
struct PageContent: View {
  let page: LogbookSettingsPage
  @Binding var draft: LogbookSettings
  let session: LogbookSession

  var body: some View {
    switch page {
      case .pilot:
        PilotSettingsView(pilot: $draft.pilot, people: session.people)
      case .customFields:
        CustomFieldsSettingsView(
          mapping: $draft.fieldMapping,
          customFields: session.logbook?.customFields ?? []
        )
      case .aircraft:
        AircraftSettingsView(
          aircraft: $draft.aircraft,
          logbookAircraft: session.logbook?.aircraft ?? [],
          defaultMaximumFlightMinutes: draft.rules.tolerances.maximumFlightMinutes
        )
      case .rules:
        RulesSettingsView(
          rules: $draft.rules,
          customFields: session.logbook?.customFields ?? [],
          revealsRegulations: session.spotlitSettings.contains { $0.rule != nil }
        )
    }
  }
}

#Preview("Pilot", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  LogbookSettingsSheet(session: session)
}
