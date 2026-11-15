import LogbookModel
import SwiftUI

/// The places that aren't airports, and how far values may differ and still agree.
struct PlacesAndTolerancesForm: View {
  @Binding var rules: RuleSettings

  var body: some View {
    Form {
      Section("Places") {
        NonAirportPlacesField(places: $rules.nonAirportPlaces)
      }
      Section("Tolerances") {
        TolerancesFields(tolerances: $rules.tolerances)
      }
    }
    .formStyle(.grouped)
  }
}

/// Place identifiers that aren't airports, one token each.
private struct NonAirportPlacesField: View {
  @Binding var places: Set<String>

  private var tokens: Binding<[String]> {
    Binding {
      places.sorted()
    } set: { tokens in
      places = Set(tokens)
    }
  }

  var body: some View {
    LabeledContent {
      TokenField(tokens: tokens, prompt: String(localized: "Private strip, Lake Tahoe"))
        .accessibilityIdentifier("rulesSettings.nonAirportPlaces")
    } label: {
      Text("Not Airports")
      Text(
        "Place identifiers that aren’t airports and shouldn’t be checked against FAA data."
      )
    }
  }
}

/// A stepper for each tolerance.
private struct TolerancesFields: View {
  @Binding var tolerances: AuditTolerances

  var body: some View {
    ToleranceStepper(
      title: "Times Agree Within",
      value: minutes(tolerances.timeToleranceMinutes),
      amount: $tolerances.timeToleranceMinutes,
      range: 1...60
    )
    ToleranceStepper(
      title: "FlySto Times Agree Within",
      value: minutes(tolerances.flyStoTimeToleranceMinutes),
      amount: $tolerances.flyStoTimeToleranceMinutes,
      range: 1...60
    )
    ToleranceStepper(
      title: "Duplicates Within",
      value: minutes(tolerances.duplicateTimeMinutes),
      amount: $tolerances.duplicateTimeMinutes,
      range: 1...60
    )
    ToleranceStepper(
      title: "Longest Plausible Flight",
      value: LogbookFormat.duration(minutes: tolerances.maximumFlightMinutes),
      amount: $tolerances.maximumFlightMinutes,
      range: 60...(48 * 60),
      step: 60
    )
  }

  private func minutes(_ value: UInt) -> String {
    Measurement(value: Double(value), unit: UnitDuration.minutes)
      .formatted(.measurement(width: .abbreviated))
  }
}

/// One tolerance: its title, then its value beside the stepper that changes it.
private struct ToleranceStepper: View {
  let title: LocalizedStringKey
  let value: String
  @Binding var amount: UInt
  let range: ClosedRange<UInt>
  var step = 1

  var body: some View {
    LabeledContent(title) {
      HStack {
        Text(value).monospacedDigit()
        Stepper(title, value: $amount, in: range, step: step).labelsHidden()
      }
    }
  }
}

#Preview("Places & Tolerances") {
  @Previewable @State var rules = RuleSettings(nonAirportPlaces: ["Lake Tahoe", "Private strip"])
  PlacesAndTolerancesForm(rules: $rules)
    .frame(width: 600, height: 440)
}
