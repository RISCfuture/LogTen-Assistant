import FlightSources
import LogbookModel
import SwiftUI

/// Audit ▸ Fetch ADS-B Data…: choose days and aircraft and confirm the download size, then
/// start the download, which carries on in the background on the Data Sources page.
struct FetchADSBSheet: View {
  private static let width = 480.0

  @Environment(\.dismiss)
  private var dismiss
  @State private var model: ADSBFetchModel

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading) {
        VStack(alignment: .leading, spacing: 4) {
          Text("Fetch ADS-B Data")
            .font(.headline)
          Text(
            "Downloads each day’s adsb.lol archive and keeps only the chosen aircraft’s traces."
          )
          .foregroundStyle(.secondary)
        }
        DayChoices(model: model)
          .disabled(model.isChecking)
        AircraftChoices(model: model)
          .disabled(model.isChecking)
        FetchStatus(phase: model.phase)
      }
      .padding()
      Divider()
      FetchButtonBar(model: model, dismiss: { dismiss() })
        .padding()
    }
    .frame(width: Self.width)
    .fixedSize(horizontal: false, vertical: true)
    .onChange(of: model.days) { model.choiceDidChange() }
    .onChange(of: model.selectedRegistrations) { model.choiceDidChange() }
    .onDisappear { model.cancel() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("fetchADSBSheet")
  }

  /// Creates the sheet for a session's aircraft.
  init(session: LogbookSession) {
    _model = State(initialValue: ADSBFetchModel(session: session))
  }

  /// Creates the sheet around a model, for previews.
  init(model: ADSBFetchModel) {
    _model = State(initialValue: model)
  }
}

/// The first and last days to fetch, how many that is, and the limit on them.
private struct DayChoices: View {
  @Bindable var model: ADSBFetchModel

  var body: some View {
    VStack(alignment: .leading) {
      HStack(spacing: 20) {
        DatePicker("From", selection: $model.startDate, displayedComponents: .date)
        DatePicker("To", selection: $model.endDate, displayedComponents: .date)
        LabeledContent("Days") { Text(model.days.count, format: .number) }
          .fixedSize()
      }
      Text("Up to a month at a time. Each day’s archive is several gigabytes.")
        .font(.callout)
        .foregroundStyle(.secondary)
    }
  }
}

/// A checkbox for each aircraft flown on the chosen days, or why there are none.
private struct AircraftChoices: View {
  let model: ADSBFetchModel

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Text("Aircraft Flown")
      if model.aircraft.isEmpty {
        Text(
          "No aircraft with a known ICAO address was flown on these days. Add an address in **Audit ▸ Logbook Settings…**, under **Aircraft**."
        )
        .foregroundStyle(.secondary)
      } else {
        VStack(alignment: .leading) {
          ForEach(model.aircraft, id: \.registration) { aircraft in
            Toggle(isOn: binding(for: aircraft.registration)) {
              HStack {
                Text(aircraft.registration)
                Text(aircraft.address.hex.uppercased())
                  .monospacedDigit()
                  .foregroundStyle(.secondary)
              }
            }
          }
        }
      }
    }
  }

  private func binding(for registration: String) -> Binding<Bool> {
    Binding {
      model.selectedRegistrations.contains(registration)
    } set: { isOn in
      if isOn {
        model.selectedRegistrations.insert(registration)
      } else {
        model.selectedRegistrations.remove(registration)
      }
    }
  }
}

/// What checking the size found.
private struct FetchStatus: View {
  let phase: ADSBFetchModel.Phase

  var body: some View {
    switch phase {
      case .choosing:
        Text("Check the size before downloading.").foregroundStyle(.secondary)
      case .checking(let fraction):
        ProgressView("Finding archives…", value: fraction).progressViewStyle(.linear)
      case .confirming(let estimate):
        if estimate.days.isEmpty {
          Text("Every chosen day is already downloaded.")
            .accessibilityIdentifier("fetchADSB.size")
        } else if let bytes = estimate.bytes {
          Text(
            "\(estimate.days.count) archives, \(bytes, format: .byteCount(style: .file))"
          )
          .accessibilityIdentifier("fetchADSB.size")
        } else {
          Text("\(estimate.days.count) archives, size unknown")
            .accessibilityIdentifier("fetchADSB.size")
        }
      case .failed(let reason):
        Label(reason, systemImage: "exclamationmark.triangle")
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("fetchADSB.error")
    }
  }
}

/// The sheet's buttons: help on the leading edge, then closing or stopping the size check, and
/// checking the size or downloading.
private struct FetchButtonBar: View {
  let model: ADSBFetchModel
  let dismiss: () -> Void

  var body: some View {
    HStack {
      HelpTopicLink(anchor: .adsbData, accessibilityIdentifier: "fetchADSB.help")
      Spacer()
      if model.isChecking {
        Button("Stop") { model.cancel() }
          .keyboardShortcut(.cancelAction)
          .accessibilityIdentifier("fetchADSB.close")
      } else {
        Button("Cancel") { dismiss() }
          .keyboardShortcut(.cancelAction)
          .accessibilityIdentifier("fetchADSB.close")
      }
      FetchDefaultButton(model: model, dismiss: dismiss)
        .keyboardShortcut(.defaultAction)
    }
  }
}

/// Checks the size of the chosen days, then downloads them once the size is known.
private struct FetchDefaultButton: View {
  let model: ADSBFetchModel
  let dismiss: () -> Void

  var body: some View {
    if case .confirming(let estimate) = model.phase {
      Button {
        if model.startDownload() { dismiss() }
      } label: {
        DownloadTitle(bytes: estimate.bytes)
      }
      .disabled(estimate.days.isEmpty)
      .accessibilityIdentifier("fetchADSB.download")
    } else {
      Button("Check Size") { model.checkSize() }
        .disabled(model.isChecking || !model.canCheckSize)
        .accessibilityIdentifier("fetchADSB.checkSize")
    }
  }
}

/// The download button's title, with the size when it's known.
private struct DownloadTitle: View {
  let bytes: Int64?

  var body: some View {
    if let bytes {
      Text("Download \(bytes, format: .byteCount(style: .file))")
    } else {
      Text("Download")
    }
  }
}

extension ADSBFetchModel {
  /// Whether the size is being checked.
  fileprivate var isChecking: Bool {
    if case .checking = phase { true } else { false }
  }
}

extension PreviewHelper {
  /**
   A Fetch ADS-B Data model for the sample logbook.

   - Parameters:
     - session: A loaded session.
     - day: The one day to fetch; `nil` for the logbook's most recent day flown.
     - phase: The phase to show.
   */
  static func adsbFetchModel(
    in session: LogbookSession,
    day: Date? = nil,
    phase: ADSBFetchModel.Phase = .choosing
  ) -> ADSBFetchModel {
    let model = ADSBFetchModel(session: session)
    if let day {
      model.startDate = day
      model.endDate = day
    }
    model.showForPreview(phase)
    return model
  }
}

#Preview("Choosing Days", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  FetchADSBSheet(session: session)
}

#Preview("No Aircraft Flown", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  FetchADSBSheet(model: PreviewHelper.adsbFetchModel(in: session, day: PreviewHelper.adsbDay.start))
}

#Preview("Checking the Size", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  FetchADSBSheet(model: PreviewHelper.adsbFetchModel(in: session, phase: .checking(fraction: 0.4)))
}

#Preview("Check Failed", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  FetchADSBSheet(
    model: PreviewHelper.adsbFetchModel(
      in: session,
      phase: .failed("The adsb.lol release list couldn’t be read.")
    )
  )
}
