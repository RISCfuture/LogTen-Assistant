import LogbookModel
import SwiftUI

/// Brings LogTen forward with the flight selected, explaining when it can't find the flight.
struct ShowInLogTenButton: View {
  let session: LogbookSession
  let flight: Flight
  var accessibilityIdentifier = "flightLinks.logTen"

  @State private var isRevealing = false
  @State private var failure: String?

  var body: some View {
    Button("Show in LogTen") {
      Task { await reveal() }
    }
    .disabled(isRevealing)
    .accessibilityIdentifier(accessibilityIdentifier)
    .alert(
      "Couldn’t Show the Flight in LogTen",
      isPresented: .init(get: { failure != nil }, set: { if !$0 { failure = nil } })
    ) {
      Button("OK") { failure = nil }
    } message: {
      Text(failure ?? "")
    }
  }

  private static func explanation(of outcome: LogTenFlightRevealer.Outcome) -> String? {
    switch outcome {
      case .revealed, .needsPermission: nil
      case .notFound:
        String(
          localized:
            "LogTen’s flight list doesn’t show this flight. It may have changed since the logbook was loaded."
        )
      case .logTenMissing: String(localized: "LogTen isn’t installed on this Mac.")
    }
  }

  private func reveal() async {
    isRevealing = true
    defer { isRevealing = false }
    let outcome = await LogTenFlightRevealer.reveal(
      flight,
      among: session.logbook?.flights ?? [],
      timeZone: session.settings.pilot.homeTimeZone
    )
    failure = Self.explanation(of: outcome)
  }
}
