import LogbookModel
import References
import SwiftUI

/// The places the Places step offers, and which of them it has already checked.
struct SetupPlaces {
  /// The logbook's places that the airport data doesn't match, sorted by identifier.
  private(set) var unmatched = [Place]()

  /// Whether airport data was available to match against.
  private(set) var hasAirportData = false

  /// The identifiers already offered, so places the user unchecks aren't checked again when the
  /// list is rebuilt.
  private var offered = Set<String>()

  /// Rebuilds the list and checks each place it newly offers that can't be an airport.
  mutating func update(
    from places: [Place],
    index: AirportIndex?,
    nonAirportPlaces: inout Set<String>
  ) {
    unmatched = PlaceReferenceAudit.unmatchedPlaces(in: places, index: index)
      .sorted { $0.identifier.localizedStandardCompare($1.identifier) == .orderedAscending }
    hasAirportData = index != nil
    let added = Set(unmatched.map(\.identifier)).subtracting(offered)
    nonAirportPlaces.formUnion(
      unmatched.filter { !$0.canBeAirport && added.contains($0.identifier) }.map(\.identifier)
    )
    offered.formUnion(added)
  }
}

/// Logbook Setup ▸ Places: the places that don't match an airport, each with a checkbox for
/// "not an airport".
struct SetupPlacesView: View {
  let places: SetupPlaces
  @Binding var nonAirportPlaces: Set<String>

  var body: some View {
    Form {
      Section {
        if places.unmatched.isEmpty {
          Text(
            places.hasAirportData
              ? "Every place matches an airport."
              : "No place has a name that can’t be an airport identifier."
          )
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("logbookSetup.places.none")
        }
        ForEach(places.unmatched) { place in
          Toggle(isOn: isNotAirport(place)) {
            Text(place.identifier)
            if let name = place.name {
              Text(name)
            }
          }
          .toggleStyle(.checkbox)
          .accessibilityIdentifier("logbookSetup.places.\(place.identifier)")
        }
      } header: {
        Text("Not an Airport")
      } footer: {
        if !places.hasAirportData {
          Text(
            "The FAA’s airport data isn’t downloaded yet. Only places whose names can’t be airport identifiers are listed; more can appear after you download it in the next step."
          )
        }
      }
    }
    .formStyle(.grouped)
    .accessibilityIdentifier("logbookSetup.places")
  }

  private func isNotAirport(_ place: Place) -> Binding<Bool> {
    Binding {
      nonAirportPlaces.contains(place.identifier)
    } set: { isNotAirport in
      if isNotAirport {
        nonAirportPlaces.insert(place.identifier)
      } else {
        nonAirportPlaces.remove(place.identifier)
      }
    }
  }
}

#Preview("Without Airport Data") {
  SetupPlacesView(places: SetupPlaces(), nonAirportPlaces: .constant([]))
}
