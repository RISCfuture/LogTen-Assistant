import AuditWorkflow
import FlightSources
import LogbookModel
import SwiftUI

/// Links to a flight elsewhere: in LogTen, on FlySto and its ADS-B track.
struct FlightLinksSection: View {
  let session: LogbookSession
  let flight: Flight

  /// Links to the flight's FlySto logs besides those of the FlySto record matched to it.
  var flyStoURLs: [URL] = []

  private var links: FlightLinks {
    FlightLinks(
      flight: flight,
      icaoAddress: flight.aircraft.flatMap {
        session.icaoAddress(forRegistration: $0.registration)
      },
      flyStoURLs: (session.auditRun?.flyStoRecord(for: flight.id)?.urls ?? []) + flyStoURLs
    )
  }

  var body: some View {
    let links = links
    InspectorSection(String(localized: "Links")) {
      ShowInLogTenButton(session: session, flight: flight)
      ForEach(links.flySto, id: \.self) { url in
        Link("Open in FlySto", destination: url)
          .accessibilityIdentifier("flightLinks.flySto")
      }
      if let url = links.adsbTrack {
        Link("ADS-B Track", destination: url)
          .accessibilityIdentifier("flightLinks.adsb")
      }
    }
  }
}

/// Brings LogTen forward with the flight selected, explaining when it can't find the flight.
private struct ShowInLogTenButton: View {
  let session: LogbookSession
  let flight: Flight

  @State private var isRevealing = false
  @State private var failure: String?

  var body: some View {
    Button("Show in LogTen") {
      Task { await reveal() }
    }
    .buttonStyle(.link)
    .disabled(isRevealing)
    .accessibilityIdentifier("flightLinks.logTen")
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

#Preview("All Links", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview {
    InspectorPage {
      FlightLinksSection(session: session, flight: PreviewHelper.flight)
    }
  }
}

#Preview("No Aircraft", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview {
    InspectorPage {
      FlightLinksSection(
        session: session,
        flight: Flight(id: RecordID(rawValue: "preview-no-aircraft"), date: .now)
      )
    }
  }
}
