import LogbookModel
import SwiftUI

/// Currency events the pilot confirms outside the logbook, in a table edited in place, with
/// buttons that add and remove them.
struct ConfirmedEventsView: View {
  @Binding var events: [ConfirmedCurrencyEvent]

  @State private var selection = Set<Int>()

  var body: some View {
    VStack(alignment: .leading) {
      Text("Events the logbook doesn’t show, such as a flight review logged elsewhere.")
        .foregroundStyle(.secondary)
      VStack(alignment: .leading) {
        ConfirmedEventTable(events: $events, selection: $selection)
          .onDeleteCommand { removeSelected() }
        AddRemoveButtons(
          addTitle: "Add Event",
          removeTitle: "Remove Event",
          identifier: "rulesSettings.confirmedEvents",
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
    events.append(
      ConfirmedCurrencyEvent(
        date: Calendar.current.dateComponents([.year, .month, .day], from: .now),
        kind: .flightReview
      )
    )
    selection = [events.count - 1]
  }

  private func removeSelected() {
    events.remove(atOffsets: IndexSet(selection))
    selection = []
  }
}

/// The confirmed events, one per row: the date, what happened, and the aircraft category it
/// applies to.
private struct ConfirmedEventTable: View {
  private static let categories: [AircraftCategory] = [
    .airplane, .rotorcraft, .poweredLift, .glider, .lighterThanAir
  ]

  @Binding var events: [ConfirmedCurrencyEvent]
  @Binding var selection: Set<Int>

  private var rows: [EventRow] { events.indices.map(EventRow.init) }

  var body: some View {
    Table(rows, selection: $selection) {
      TableColumn("Date") { row in
        DatePicker("Date", selection: date(of: row.id), displayedComponents: .date)
          .labelsHidden()
      }
      .width(min: 120, ideal: 130, max: 150)
      TableColumn("Event") { row in
        Picker("Event", selection: event(at: row.id).kind) {
          ForEach(ConfirmedCurrencyEvent.Kind.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .labelsHidden()
      }
      .width(min: 160, ideal: 260)
      TableColumn("Category") { row in
        Picker("Category", selection: event(at: row.id).category) {
          Text("Any").tag(AircraftCategory?.none)
          ForEach(Self.categories, id: \.self) { Text($0.title).tag(Optional($0)) }
        }
        .labelsHidden()
      }
      .width(min: 110, ideal: 140)
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .accessibilityIdentifier("rulesSettings.confirmedEvents")
  }

  /// The event at a position; a row the table draws after its event is removed reads a
  /// placeholder and writes nothing.
  private func event(at index: Int) -> Binding<ConfirmedCurrencyEvent> {
    Binding {
      events.indices.contains(index)
        ? events[index] : ConfirmedCurrencyEvent(date: DateComponents(), kind: .flightReview)
    } set: { event in
      if events.indices.contains(index) { events[index] = event }
    }
  }

  private func date(of index: Int) -> Binding<Date> {
    let event = event(at: index)
    return Binding {
      Calendar.current.date(from: event.wrappedValue.date) ?? .now
    } set: { date in
      event.wrappedValue.date = Calendar.current.dateComponents([.year, .month, .day], from: date)
    }
  }
}

/// A row of the events table, identified by the event's position.
private struct EventRow: Identifiable {
  let id: Int
}

nonisolated extension ConfirmedCurrencyEvent.Kind {
  var title: String {
    switch self {
      case .flightReview: String(localized: "Flight Review")
      case .instrumentProficiencyCheck: String(localized: "Instrument Proficiency Check")
      case .instrumentRating: String(localized: "Instrument Rating")
      case .proficiencyCheck: String(localized: "61.58 Proficiency Check")
    }
  }
}

nonisolated extension AircraftCategory {
  var title: String {
    switch self {
      case .airplane: String(localized: "Airplane")
      case .rotorcraft: String(localized: "Rotorcraft")
      case .poweredLift: String(localized: "Powered Lift")
      case .glider: String(localized: "Glider")
      case .lighterThanAir: String(localized: "Lighter-than-Air")
      default: rawValue.replacing("_", with: " ").capitalized
    }
  }
}

extension PreviewHelper {
  /// Currency events confirmed outside the sample logbook.
  static var confirmedEvents: [ConfirmedCurrencyEvent] {
    [
      ConfirmedCurrencyEvent(
        date: DateComponents(year: 2026, month: 3, day: 14),
        kind: .flightReview
      ),
      ConfirmedCurrencyEvent(
        date: DateComponents(year: 2026, month: 6, day: 2),
        kind: .instrumentProficiencyCheck,
        category: .airplane
      ),
      ConfirmedCurrencyEvent(
        date: DateComponents(year: 2025, month: 11, day: 20),
        kind: .proficiencyCheck,
        category: .airplane
      )
    ]
  }
}

#Preview("Confirmed Events") {
  @Previewable @State var events = PreviewHelper.confirmedEvents
  ConfirmedEventsView(events: $events)
    .frame(width: 600, height: 440)
}

#Preview("Empty") {
  @Previewable @State var events = [ConfirmedCurrencyEvent]()
  ConfirmedEventsView(events: $events)
    .frame(width: 600, height: 440)
}
