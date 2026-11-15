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
        .buttonStyle(.link)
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
