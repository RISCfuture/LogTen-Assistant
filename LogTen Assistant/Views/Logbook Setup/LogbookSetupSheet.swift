import LogbookModel
import References
import SwiftUI

/**
 Logbook Setup: the sheet a logbook with no saved settings shows before its first audit.

 It walks through the pilot, custom fields, aircraft, places and data sources on one draft of
 the settings. Start Audit saves the draft and audits. Skip Setup saves the suggested settings
 as they were and audits. The sheet can't be dismissed any other way, and it never returns for
 the logbook, because both ways save settings.
 */
struct LogbookSetupSheet: View {
  let session: LogbookSession

  @State private var draft: LogbookSettings
  @State private var step = LogbookSetupStep.pilot
  @State private var places = SetupPlaces()
  @State private var isConfirmingSkip = false
  @ScaledMetric private var width = 680.0
  @ScaledMetric private var height = 580.0

  private var isBusy: Bool { session.activity != nil }

  var body: some View {
    VStack(spacing: 0) {
      SetupHeader(title: session.reference.title, step: step)
      StepContent(step: step, draft: $draft, places: places, session: session)
      Divider()
      SetupButtonBar(
        step: $step,
        isBusy: isBusy,
        isConfirmingSkip: $isConfirmingSkip,
        finish: { Task { await session.finishSetup(draft) } }
      )
      .padding()
    }
    .frame(width: width, height: height)
    .interactiveDismissDisabled()
    .task(id: session.airportCycle) {
      places.update(
        from: session.logbook?.places ?? [],
        index: await session.savedAirportIndex(),
        nonAirportPlaces: &draft.rules.nonAirportPlaces
      )
    }
    .alert("Skip Setup?", isPresented: $isConfirmingSkip) {
      Button("Skip Setup") { Task { await session.finishSetup(session.settings) } }
        .accessibilityIdentifier("logbookSetup.skip.confirm")
      Button("Cancel", role: .cancel) {}
        .accessibilityIdentifier("logbookSetup.skip.cancel")
    } message: {
      Text(
        "The audit will use default settings: no instructor ratings or certificate details, no places marked as not airports, and ADS-B activity in every aircraft treated as yours. It can report many findings that don’t apply. You can change the settings later in Audit ▸ Logbook Settings (⌥⌘,)."
      )
    }
  }

  /// Creates the sheet for a session waiting for setup, starting from the settings the session
  /// suggests.
  init(session: LogbookSession) {
    self.session = session
    let suggested = session.settings
    _draft = State(
      initialValue: session.logbook.map {
        suggested.ignoringUnmatchedActivityOfIdleAircraft(in: $0)
      }
        ?? suggested
    )
  }
}

/// The headline, the step indicator and what the step asks for.
private struct SetupHeader: View {
  let title: String
  let step: LogbookSetupStep

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      VStack(alignment: .leading) {
        Text("Set Up \(title)")
          .font(.headline)
          .accessibilityAddTraits(.isHeader)
        WizardStepIndicator(current: step, accessibilityIdentifier: "logbookSetup.stepIndicator")
      }
      Text(step.explanation)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding()
  }
}

/// The sheet's buttons: help on the leading edge, then skipping, going back, and moving
/// forward, which starts the audit on the last step.
private struct SetupButtonBar: View {
  @Binding var step: LogbookSetupStep
  let isBusy: Bool
  @Binding var isConfirmingSkip: Bool
  let finish: () -> Void

  var body: some View {
    HStack {
      HelpTopicLink(anchor: .firstTimeSetup, accessibilityIdentifier: "logbookSetup.help")
      Spacer()
      Button("Skip Setup…") { isConfirmingSkip = true }
        .disabled(isBusy)
        .accessibilityIdentifier("logbookSetup.skip")
      if let previous = step.previous {
        Button("Back") { step = previous }
          .accessibilityIdentifier("logbookSetup.back")
      }
      if let next = step.next {
        Button("Continue") { step = next }
          .keyboardShortcut(.defaultAction)
          .accessibilityIdentifier("logbookSetup.continue")
      } else {
        Button("Start Audit", action: finish)
          .keyboardShortcut(.defaultAction)
          .disabled(isBusy)
          .accessibilityIdentifier("logbookSetup.finish")
      }
    }
  }
}

/// The form for a step, on the shared draft.
private struct StepContent: View {
  let step: LogbookSetupStep
  @Binding var draft: LogbookSettings
  let places: SetupPlaces
  let session: LogbookSession

  var body: some View {
    switch step {
      case .pilot:
        PageContent(page: .pilot, draft: $draft, session: session)
      case .customFields:
        PageContent(page: .customFields, draft: $draft, session: session)
      case .aircraft:
        SetupAircraftView(
          rows: session.logbook.map(SetupAircraftRow.rows(in:)) ?? [],
          aircraft: $draft.aircraft
        )
      case .places:
        SetupPlacesView(
          places: places,
          nonAirportPlaces: $draft.rules.nonAirportPlaces
        )
      case .dataSources:
        SetupDataSourcesView(session: session)
    }
  }
}

#Preview("Pilot", traits: .sampleSession { $0.phase = .awaitingSetup }) {
  @Environment(LogbookSession.self)
  @Previewable var session
  LogbookSetupSheet(session: session)
}
