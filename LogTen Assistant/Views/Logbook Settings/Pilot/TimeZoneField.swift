import SwiftUI

/// A time zone chosen by typing its closest city, as in System Settings ▸ Date & Time, with the
/// zone's name beneath the field's title.
struct TimeZoneField: View {
  let title: LocalizedStringKey
  @Binding var timeZone: TimeZone

  @State private var city = ""
  @FocusState private var isFocused: Bool

  private var chosenCity: String { TimeZoneCity(timeZone)?.name ?? timeZone.identifier }

  /// The cities the typed text could name, once it no longer names the chosen one.
  private var suggestions: [TimeZoneCity] {
    city == chosenCity ? [] : TimeZoneCity.matching(city)
  }

  private var zoneName: String {
    timeZone.localizedName(for: .generic, locale: .current) ?? timeZone.identifier
  }

  var body: some View {
    TextField(text: $city, prompt: Text("Closest city")) {
      Text(title)
      Text(zoneName)
    }
    .focused($isFocused)
    .textInputSuggestions(suggestions) { suggestion in
      Text(verbatim: "\(suggestion.name) — \(suggestion.zoneName)")
        .textInputCompletion(suggestion.name)
    }
    .onAppear(perform: showCity)
    .onChange(of: city) { choose(TimeZoneCity.named(city)) }
    .onChange(of: timeZone, showCity)
    .onChange(of: isFocused) { if !isFocused { showCity() } }
    .onSubmit {
      choose(TimeZoneCity.named(city) ?? TimeZoneCity.matching(city, limit: 1).first)
      showCity()
    }
  }

  private func choose(_ city: TimeZoneCity?) {
    guard let zone = city?.timeZone, zone != timeZone else { return }
    timeZone = zone
  }

  /// Shows the city of the chosen time zone, discarding text that names none.
  private func showCity() {
    if city != chosenCity { city = chosenCity }
  }
}

#Preview("Time Zone Field") {
  @Previewable @State var timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
  Form {
    TimeZoneField(title: "Home Time Zone", timeZone: $timeZone)
  }
  .formStyle(.grouped)
  .frame(width: 480)
}
