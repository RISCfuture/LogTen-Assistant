import Foundation
import LogbookModel
import PilotLookup
import SwiftUI

/// Looks the pilot up in the FAA airmen database and, once the user confirms a match, replaces
/// the certificate settings with the certificates the FAA lists.
struct AirmenLookupView: View {
  private static let width = 640.0
  private static let height = 520.0

  @Binding var pilot: PilotProfile

  @Environment(\.dismiss)
  private var dismiss
  @State private var model: AirmenLookupModel
  @State private var selection: AirmanMatch.ID?

  private var selectedMatch: AirmanMatch? {
    guard case .results(let matches) = model.phase else { return nil }
    return matches.first { $0.id == selection }
  }

  var body: some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading) {
        AirmenLookupIntroduction()
        AirmanSearch(model: model)
        AirmenResultsTable(phase: model.phase, selection: $selection) { useSelectedMatch() }
      }
      .padding()
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      Divider()
      AirmenLookupButtonBar(canUse: selectedMatch != nil) {
        dismiss()
      } use: {
        useSelectedMatch()
      }
      .padding()
    }
    .frame(width: Self.width, height: Self.height)
  }

  /// Creates the lookup for a pilot profile.
  init(pilot: Binding<PilotProfile>, model: AirmenLookupModel = AirmenLookupModel()) {
    _pilot = pilot
    _model = State(initialValue: model)
  }

  private func useSelectedMatch() {
    guard let selectedMatch else { return }
    pilot = selectedMatch.certificates.applied(to: pilot)
    dismiss()
  }
}

/// The sheet's title and what the lookup does.
private struct AirmenLookupIntroduction: View {
  var body: some View {
    VStack(alignment: .leading) {
      Text("Look Up in FAA Airmen Database")
        .font(.headline)
      Text(
        "Search the FAA’s releasable airmen database by name, then select your record to fill in your certificate and ratings. Airmen who opted out of the FAA’s public release aren’t listed."
      )
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
    }
  }
}

/// The name to search for, and the button that downloads the database and searches it.
private struct AirmanSearch: View {
  @Bindable var model: AirmenLookupModel

  var body: some View {
    HStack {
      TextField("First Name", text: $model.firstName)
        .accessibilityIdentifier("airmen.firstName")
      TextField("Last Name", text: $model.lastName)
        .accessibilityIdentifier("airmen.lastName")
      Button("Search") {
        Task { await model.downloadAndSearch() }
      }
      .disabled(!model.canSearch)
      .accessibilityIdentifier("airmen.search")
    }
    .textFieldStyle(.roundedBorder)
  }
}

/// The matching airmen, or the lookup's progress or failure in their place.
private struct AirmenResultsTable: View {
  let phase: AirmenLookupModel.Phase
  @Binding var selection: AirmanMatch.ID?

  /// Uses the selected match, when a row is double-clicked.
  let use: () -> Void

  private var matches: [AirmanMatch] {
    if case .results(let matches) = phase { matches } else { [] }
  }

  var body: some View {
    Table(matches, selection: $selection) {
      TableColumn("Name") { match in Text(match.name).help(match.name) }
        .width(min: 100, ideal: 120, max: 160)
      TableColumn("Location") { match in
        Text(match.location ?? "").help(match.location ?? "")
      }
      .width(min: 90, ideal: 110, max: 150)
      TableColumn("Certificates") { match in Text(match.summary).help(match.summary) }
        .width(min: 140)
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds(matches.isEmpty ? .disabled : .enabled)
    .contextMenu(forSelectionType: AirmanMatch.ID.self) { _ in
    } primaryAction: { _ in
      use()
    }
    .overlay { AirmenLookupStatus(phase: phase) }
    .accessibilityIdentifier("airmen.results")
  }
}

/// What fills the results table while it has no rows: a prompt, progress, no matches, or why
/// the lookup failed.
private struct AirmenLookupStatus: View {
  let phase: AirmenLookupModel.Phase

  var body: some View {
    switch phase {
      case .idle:
        ContentUnavailableView(
          "No Matches",
          systemImage: "person.text.rectangle",
          description: Text("Type a name to see matches.")
        )
      case .downloading(let progress):
        ProgressView("Downloading the airmen database…", value: progress.fractionCompleted)
          .progressViewStyle(.linear)
          .padding(.horizontal)
      case .searching:
        ProgressView("Searching the airmen database…")
      case .results(let matches) where matches.isEmpty:
        ContentUnavailableView(
          "No Matches",
          systemImage: "magnifyingglass",
          description: Text("Check the spelling, or search by last name only.")
        )
      case .results:
        EmptyView()
      case .failed(let message):
        ContentUnavailableView(
          "Lookup Failed",
          systemImage: "exclamationmark.triangle",
          description: Text(message)
        )
    }
  }
}

/// The sheet's buttons: help on the leading edge, then Cancel and Use Certificates.
private struct AirmenLookupButtonBar: View {
  let canUse: Bool
  let cancel: () -> Void
  let use: () -> Void

  var body: some View {
    HStack {
      HelpTopicLink(anchor: .logbookSettings, accessibilityIdentifier: "airmen.help")
      Spacer()
      Button("Cancel") { cancel() }
        .keyboardShortcut(.cancelAction)
        .accessibilityIdentifier("airmen.cancel")
      Button("Use Certificates") { use() }
        .keyboardShortcut(.defaultAction)
        .disabled(!canUse)
        .accessibilityIdentifier("airmen.apply")
    }
  }
}

extension PreviewHelper {
  /// A progress reporter that is part of the way done.
  static func progress(_ fraction: Double) -> ProgressReporter {
    let manager = ProgressManager(totalCount: 100)
    manager.complete(count: Int(fraction * 100))
    return manager.reporter
  }

  /// A lookup for the sample pilot's name, at a phase.
  static func airmenLookup(at phase: AirmenLookupModel.Phase) -> AirmenLookupModel {
    let model = AirmenLookupModel(phase: phase)
    model.firstName = "Alex"
    model.lastName = "Aviator"
    return model
  }
}

#Preview("Idle") {
  @Previewable @State var pilot = PilotProfile()
  AirmenLookupView(pilot: $pilot)
}

#Preview("Downloading") {
  @Previewable @State var pilot = PilotProfile()
  AirmenLookupView(
    pilot: $pilot,
    model: PreviewHelper.airmenLookup(at: .downloading(PreviewHelper.progress(0.4)))
  )
}

#Preview("Searching") {
  @Previewable @State var pilot = PilotProfile()
  AirmenLookupView(pilot: $pilot, model: PreviewHelper.airmenLookup(at: .searching))
}

#Preview("Results") {
  @Previewable @State var pilot = PilotProfile()
  AirmenLookupView(
    pilot: $pilot,
    model: PreviewHelper.airmenLookup(at: .results(PreviewHelper.airmen))
  )
}

#Preview("No Matches") {
  @Previewable @State var pilot = PilotProfile()
  AirmenLookupView(pilot: $pilot, model: PreviewHelper.airmenLookup(at: .results([])))
}

#Preview("Failed") {
  @Previewable @State var pilot = PilotProfile()
  AirmenLookupView(
    pilot: $pilot,
    model: PreviewHelper.airmenLookup(at: .failed("The FAA’s server didn’t respond."))
  )
}
