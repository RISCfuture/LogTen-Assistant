import LogbookModel
import SwiftUI

/// An aircraft the Aircraft step lists: its registration, type and the date of its most recent
/// entry.
nonisolated struct SetupAircraftRow: Identifiable, Hashable {
  /// The aircraft's registration.
  let registration: String

  /// LogTen's type identifier, such as `SR22T`.
  let type: String?

  /// The date of the aircraft's most recent entry, or `nil` if it has none.
  let lastFlown: Date?

  var id: String { registration }

  /// The rows for a logbook's aircraft: each registration once, without simulators and training
  /// devices, the most recently flown first and the never-flown last.
  static func rows(in logbook: Logbook) -> [Self] {
    let lastFlown = logbook.lastFlownByRegistration
    var seen = Set<String>()
    return logbook.aircraft
      .filter { $0.type?.category?.isSimulationDevice != true }
      .filter { seen.insert($0.registration).inserted }
      .map {
        Self(
          registration: $0.registration,
          type: $0.type?.type,
          lastFlown: lastFlown[$0.registration]
        )
      }
      .sorted { $0.isFlownMoreRecently(than: $1) }
  }

  private func isFlownMoreRecently(than other: Self) -> Bool {
    switch (lastFlown, other.lastFlown) {
      case let (date?, otherDate?) where date != otherDate: date > otherDate
      case (_?, nil): true
      case (nil, _?): false
      default: registration.localizedStandardCompare(other.registration) == .orderedAscending
    }
  }
}

/// Logbook Setup ▸ Aircraft: the logbook's aircraft, each with a checkbox for whether other
/// pilots fly it, which makes the audit ignore its unmatched ADS-B activity.
struct SetupAircraftView: View {
  let rows: [SetupAircraftRow]
  @Binding var aircraft: [String: AircraftSettings]

  var body: some View {
    Table(rows) {
      TableColumn("Registration") { row in
        Text(row.registration).monospacedDigit()
      }
      .width(min: 90, ideal: 120, max: 160)
      TableColumn("Type") { row in
        Text(row.type ?? "").monospacedDigit()
      }
      .width(min: 70, ideal: 100, max: 160)
      TableColumn("Last Flown") { row in
        if let lastFlown = row.lastFlown {
          Text(lastFlown, format: .dateTime.year().month().day())
        } else {
          Text("Never").foregroundStyle(.secondary)
        }
      }
      TableColumn("Others Fly It") { row in
        Toggle(row.registration, isOn: othersFly(row.registration))
          .labelsHidden()
          .toggleStyle(.checkbox)
          .accessibilityIdentifier("logbookSetup.aircraft.\(row.registration)")
      }
      .width(min: 90, ideal: 100, max: 120)
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .padding([.horizontal, .bottom])
    .overlay {
      if rows.isEmpty {
        ContentUnavailableView("No Aircraft", systemImage: "airplane")
      }
    }
    .accessibilityIdentifier("logbookSetup.aircraft")
  }

  private func othersFly(_ registration: String) -> Binding<Bool> {
    Binding {
      aircraft[registration]?.ignoresUnmatchedActivity ?? false
    } set: { othersFly in
      var settings = aircraft[registration] ?? AircraftSettings()
      settings.ignoresUnmatchedActivity = othersFly
      aircraft[registration] = settings == AircraftSettings() ? nil : settings
    }
  }
}

#Preview("Aircraft", traits: .sampleSession()) {
  @Previewable @State var aircraft = [String: AircraftSettings]()
  @Environment(LogbookSession.self)
  @Previewable var session
  SetupAircraftView(
    rows: session.logbook.map(SetupAircraftRow.rows(in:)) ?? [],
    aircraft: $aircraft
  )
  .frame(width: 680, height: 320)
}
