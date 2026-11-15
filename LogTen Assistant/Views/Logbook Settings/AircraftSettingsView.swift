import LogbookModel
import SwiftUI
import Tracks

/// Logbook Settings ▸ Aircraft: what the app knows about each aircraft that the logbook doesn't,
/// as a table of the logbook's aircraft whose selected row opens its settings in a sheet.
struct AircraftSettingsView: View {
  @Binding var aircraft: [String: AircraftSettings]
  let logbookAircraft: [Aircraft]

  /// The Rules ▸ Tolerances value that an aircraft's own longest plausible flight overrides.
  let defaultMaximumFlightMinutes: UInt

  @State private var selection: String?
  @State private var editedAircraft: EditedAircraft?

  private var rows: [AircraftRow] {
    let byRegistration = Dictionary(
      logbookAircraft.map { ($0.registration, $0) },
      uniquingKeysWith: { first, _ in first }
    )
    return byRegistration.keys.sorted().map { registration in
      AircraftRow(
        registration: registration,
        type: byRegistration[registration]?.type?.type,
        settings: aircraft[registration]
      )
    }
  }

  var body: some View {
    VStack(alignment: .leading) {
      Text(
        "Settings for what the logbook doesn’t record about an aircraft, such as its other registrations, its ICAO address and the checks it needs. Double-click an aircraft to change them."
      )
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      AircraftTable(rows: rows, selection: $selection) { edit($0) }
      HStack {
        Spacer()
        Button("Edit…") { selection.map(edit) }
          .disabled(selection == nil)
          .accessibilityIdentifier("aircraftSettings.edit")
      }
    }
    .padding()
    .task { selection = selection ?? rows.first?.id }
    .sheet(item: $editedAircraft) { edited in
      AircraftSheet(
        registration: edited.registration,
        defaultMaximumFlightMinutes: defaultMaximumFlightMinutes,
        settings: binding(for: edited.registration)
      )
    }
  }

  private func edit(_ registration: String) {
    editedAircraft = EditedAircraft(registration: registration)
  }

  private func binding(for registration: String) -> Binding<AircraftSettings> {
    Binding {
      aircraft[registration] ?? AircraftSettings()
    } set: { settings in
      aircraft[registration] = settings == AircraftSettings() ? nil : settings
    }
  }
}

/// The aircraft whose settings sheet is open.
private struct EditedAircraft: Identifiable {
  let registration: String

  var id: String { registration }
}

/// The logbook's aircraft, each with its type and whether its settings differ from the defaults.
/// Double-clicking a row edits it.
private struct AircraftTable: View {
  let rows: [AircraftRow]
  @Binding var selection: String?
  let edit: (String) -> Void

  var body: some View {
    Table(rows, selection: $selection) {
      TableColumn("Registration") { row in
        Text(row.registration)
          .monospacedDigit()
          .accessibilityIdentifier("aircraftSettings.\(row.registration)")
      }
      .width(min: 90, ideal: 120, max: 160)
      TableColumn("Type") { row in
        Text(row.type ?? "").monospacedDigit()
      }
      .width(min: 70, ideal: 100, max: 160)
      TableColumn("Settings") { row in
        Group {
          if row.isCustomized {
            Text("Customized")
          } else {
            Text("Default")
          }
        }
        .foregroundStyle(.secondary)
      }
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .contextMenu(forSelectionType: String.self) { registrations in
      if let registration = registrations.first {
        Button("Edit…") { edit(registration) }
      }
    } primaryAction: { registrations in
      if let registration = registrations.first { edit(registration) }
    }
    .accessibilityIdentifier("aircraftSettings.list")
  }
}

/// An aircraft in the table.
private struct AircraftRow: Identifiable {
  let registration: String

  /// LogTen's type identifier, such as `SR22T`.
  let type: String?

  /// Whether the aircraft has settings of its own.
  let isCustomized: Bool

  var id: String { registration }

  /// Creates the row for an aircraft, its type, and the settings saved for it, if any.
  init(registration: String, type: String?, settings: AircraftSettings?) {
    self.registration = registration
    self.type = type
    isCustomized = settings != nil
  }
}

/// One aircraft's settings in a sheet, changed as they're edited.
private struct AircraftSheet: View {
  let registration: String
  let defaultMaximumFlightMinutes: UInt
  @Binding var settings: AircraftSettings

  @Environment(\.dismiss)
  private var dismiss

  var body: some View {
    VStack(spacing: 0) {
      Text("\(registration) Settings")
        .font(.headline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding([.top, .horizontal])
      AircraftForm(
        defaultMaximumFlightMinutes: defaultMaximumFlightMinutes,
        settings: $settings
      )
      Divider()
      HStack {
        Spacer()
        Button("Done") { dismiss() }
          .keyboardShortcut(.defaultAction)
          .accessibilityIdentifier("aircraftSettings.done")
      }
      .padding()
    }
    .frame(width: 540, height: 600)
  }
}

/// One aircraft's settings.
private struct AircraftForm: View {
  private static let minutesPerHour = 60.0

  private static let globalDefaults = TrackDetectionSettings()

  let defaultMaximumFlightMinutes: UInt
  @Binding var settings: AircraftSettings

  @AppStorage(AppSettingsKey.trackAirborneKts)
  private var globalAirborneKts = globalDefaults.airborneKts
  @AppStorage(AppSettingsKey.trackGroundKts)
  private var globalGroundKts = globalDefaults.groundKts
  @AppStorage(AppSettingsKey.trackConfirmSeconds)
  private var globalConfirmSeconds = globalDefaults.confirmSeconds
  @AppStorage(AppSettingsKey.trackStopSeconds)
  private var globalStopSeconds = globalDefaults.stopSeconds
  @AppStorage(AppSettingsKey.trackGapSeconds)
  private var globalGapSeconds = globalDefaults.gapSeconds

  private var defaultMaximumHours: Measurement<UnitDuration> {
    Measurement(value: Double(defaultMaximumFlightMinutes), unit: UnitDuration.minutes)
      .converted(to: .hours)
  }

  private var icaoAddress: Binding<String> {
    Binding {
      settings.icaoAddress?.hex.uppercased() ?? ""
    } set: { text in
      settings.icaoAddress = ICAOAddress(hex: text.trimmingCharacters(in: .whitespaces))
    }
  }

  private var maximumHours: Binding<Double?> {
    Binding {
      settings.maximumFlightTime.map { Double($0) / Self.minutesPerHour }
    } set: { hours in
      settings.maximumFlightTime = hours.map { UInt(max(0, $0 * Self.minutesPerHour)) }
    }
  }

  private var ifrCapability: Binding<IFRCapability> {
    Binding {
      IFRCapability(settings.isIFRCapable)
    } set: { capability in
      settings.isIFRCapable = capability.value
    }
  }

  var body: some View {
    Form {
      Section("Identity") {
        LabeledContent("Other Registrations") {
          TokenField(tokens: $settings.aliases, prompt: String(localized: "N12345, C-GABC"))
            .accessibilityIdentifier("aircraftSettings.aliases")
        }
        TextField("ICAO Address", text: icaoAddress, prompt: Text("Derived from the N-number"))
          .monospacedDigit()
          .accessibilityIdentifier("aircraftSettings.icaoAddress")
        TextField("FlySto Aircraft ID", text: optionalText(\.flyStoAircraftID))
          .monospacedDigit()
      }
      Section("Checks") {
        Picker("IFR Capable", selection: ifrCapability) {
          ForEach(IFRCapability.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        TextField("Type Rating", text: optionalText(\.typeRating), prompt: Text("None"))
        Toggle("Requires a 61.58 proficiency check", isOn: $settings.requiresProficiencyCheck)
        TextField(
          "Longest Plausible Flight Override",
          value: maximumHours,
          format: .number,
          prompt: Text("Default: \(defaultMaximumHours, format: .measurement(width: .abbreviated))")
        )
        Toggle(isOn: $settings.ignoresUnmatchedActivity) {
          Text("Ignore unmatched ADS-B activity")
          Text("For shared aircraft, whose other pilots’ flights aren’t in this logbook.")
        }
        .accessibilityIdentifier("aircraftSettings.ignoresUnmatched")
      }
      Section("Track Detection") {
        OverrideField(
          title: "Airborne at or above",
          unit: UnitSpeed.knots,
          defaultValue: globalAirborneKts,
          value: $settings.trackDetection.airborneSpeedKts
        )
        OverrideField(
          title: "On the ground at or below",
          unit: UnitSpeed.knots,
          defaultValue: globalGroundKts,
          value: $settings.trackDetection.groundSpeedKts
        )
        OverrideField(
          title: "Confirm a takeoff or landing after",
          unit: UnitDuration.seconds,
          defaultValue: globalConfirmSeconds,
          value: $settings.trackDetection.confirmSeconds
        )
        OverrideField(
          title: "End movement after stopped for",
          unit: UnitDuration.seconds,
          defaultValue: globalStopSeconds,
          value: $settings.trackDetection.stopSeconds
        )
        OverrideField(
          title: "Split tracks at gaps longer than",
          unit: UnitDuration.seconds,
          defaultValue: globalGapSeconds,
          value: $settings.trackDetection.gapSeconds
        )
      }
      Section("Simulator Credit") {
        ForEach(SimulatorCredit.allCases, id: \.self) { credit in
          Toggle(credit.title, isOn: creditBinding(credit))
        }
      }
    }
    .formStyle(.grouped)
  }

  private func optionalText(_ keyPath: WritableKeyPath<AircraftSettings, String?>) -> Binding<
    String
  > {
    Binding {
      settings[keyPath: keyPath] ?? ""
    } set: { text in
      let trimmed = text.trimmingCharacters(in: .whitespaces)
      settings[keyPath: keyPath] = trimmed.isEmpty ? nil : trimmed
    }
  }

  private func creditBinding(_ credit: SimulatorCredit) -> Binding<Bool> {
    Binding {
      settings.simulatorCredit.contains(credit)
    } set: { isOn in
      if isOn {
        settings.simulatorCredit.insert(credit)
      } else {
        settings.simulatorCredit.remove(credit)
      }
    }
  }
}

/// A track-detection threshold that falls back to the global setting when empty, and shows
/// the global setting as its prompt.
private struct OverrideField<UnitType: Dimension>: View {
  let title: LocalizedStringKey
  let unit: UnitType
  let defaultValue: Double
  @Binding var value: Double?

  var body: some View {
    LabeledContent(title) {
      HStack {
        TextField(
          title,
          value: $value,
          format: .number,
          prompt: Text("Default: \(defaultValue, format: .number)")
        )
        .labelsHidden()
        .multilineTextAlignment(.trailing)
        Text(unit.aviationSymbol).foregroundStyle(.secondary)
      }
    }
  }
}

/// Whether an aircraft is IFR capable, including not knowing.
private enum IFRCapability: CaseIterable {
  case unknown
  case capable
  case notCapable

  var value: Bool? {
    switch self {
      case .unknown: nil
      case .capable: true
      case .notCapable: false
    }
  }

  var title: String {
    switch self {
      case .unknown: String(localized: "Unknown")
      case .capable: String(localized: "Yes")
      case .notCapable: String(localized: "No")
    }
  }

  init(_ value: Bool?) {
    switch value {
      case nil: self = .unknown
      case true?: self = .capable
      case false?: self = .notCapable
    }
  }
}

nonisolated extension SimulatorCredit {
  var title: String {
    switch self {
      case .instrumentExperience: String(localized: "Instrument experience (61.57(c))")
      case .instrumentProficiencyCheck: String(localized: "Instrument proficiency check (61.57(d))")
      case .takeoffsAndLandings: String(localized: "Takeoffs and landings (61.57(a), (b))")
      case .flightReview: String(localized: "Flight review (61.56)")
      case .proficiencyCheck: String(localized: "Proficiency check (61.58)")
    }
  }
}

extension PreviewHelper {
  /// Settings for the sample logbook's Vision Jet, which needs a type rating and a 61.58 check.
  static var aircraftSettings: [String: AircraftSettings] {
    ["N529SF": AircraftSettings(typeRating: "SF50", requiresProficiencyCheck: true)]
  }
}

#Preview("In Logbook Settings", traits: .sampleSession { $0.logbookSettingsPage = .aircraft }) {
  @Environment(LogbookSession.self)
  @Previewable var session
  LogbookSettingsSheet(session: session)
}

#Preview("Customized") {
  @Previewable @State var aircraft = PreviewHelper.aircraftSettings
  AircraftSettingsView(
    aircraft: $aircraft,
    logbookAircraft: PreviewHelper.sample.logbook.aircraft,
    defaultMaximumFlightMinutes: PreviewHelper.sample.settings.rules.tolerances.maximumFlightMinutes
  )
  .frame(width: 680, height: 440)
}

#Preview("Empty") {
  @Previewable @State var aircraft = [String: AircraftSettings]()
  AircraftSettingsView(aircraft: $aircraft, logbookAircraft: [], defaultMaximumFlightMinutes: 600)
    .frame(width: 680, height: 440)
}

#Preview("Editing an Aircraft") {
  @Previewable @State var settings = PreviewHelper.aircraftSettings["N529SF"] ?? AircraftSettings()
  AircraftSheet(registration: "N529SF", defaultMaximumFlightMinutes: 600, settings: $settings)
}
