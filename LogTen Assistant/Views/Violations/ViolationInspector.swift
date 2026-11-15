import LogbookModel
import Regulations
import SwiftUI

/// The inspector for the Violations table, laid out like LogTen's: a Checks section with the
/// selected flight's violations and their regulations, then the flight's details.
struct ViolationInspector: View {
  let session: LogbookSession

  private var selectedFlight: Flight? {
    guard session.selectedFlightIDs.count == 1, let id = session.selectedFlightIDs.first else {
      return nil
    }
    return session.flight(id)
  }

  private var hasViolations: Bool {
    guard let report = session.regulationReport else { return false }
    return if case .violations(let rule?) = session.sidebarSelection {
      !report.violations(of: rule).isEmpty
    } else {
      !report.violations.isEmpty
    }
  }

  var body: some View {
    Group {
      if let flight = selectedFlight {
        FlightViolationsPage(session: session, flight: flight)
          .id(flight.id)
      } else if session.selectedFlightIDs.isEmpty {
        ContentUnavailableView {
          Text("No Flight Selected")
        } description: {
          if hasViolations {
            Text("Select a flight to see its violations and details.")
          }
        }
      } else {
        ContentUnavailableView {
          Text("\(session.selectedFlightIDs.count, format: .number) Flights Selected")
        }
      }
    }
    .accessibilityIdentifier("violationInspector")
  }
}

/// A flight's violations and details.
private struct FlightViolationsPage: View {
  let session: LogbookSession
  let flight: Flight

  private var violations: [Violation] {
    session.regulationReport?.violations(on: flight.id) ?? []
  }

  var body: some View {
    InspectorPage {
      if !violations.isEmpty {
        InspectorSection(String(localized: "Checks")) {
          VStack(alignment: .leading) {
            ForEach(violations) { violation in
              ViolationSummary(violation: violation)
            }
          }
        }
      }
      FlightLinksSection(session: session, flight: flight)
      FlightDetailsSections(
        details: FlightDetails(
          flight: flight,
          customFields: session.logbook?.customFields ?? [],
          timeZone: session.settings.pilot.homeTimeZone
        )
      )
    }
  }
}

/// One violation: the rule, then what was missing followed by a link to the regulation.
private struct ViolationSummary: View {
  let violation: Violation

  private var citation: AttributedString {
    var citation = AttributedString(violation.citation)
    citation.link = violation.citationURL.webLink
    return citation
  }

  private var explanation: AttributedString {
    AttributedString(violation.explanation) + AttributedString(" ") + citation
  }

  var body: some View {
    VStack(alignment: .leading) {
      InspectorSubheading(violation.rule.title)
      Text(explanation)
    }
  }
}

#Preview(
  "Selected Flight",
  traits: .sampleSession { session in
    session.sidebarSelection = .violations(nil)
    session.selectedFlightIDs = [PreviewHelper.flight.id]
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { ViolationInspector(session: session) }
}

#Preview("No Selection", traits: .sampleSession { $0.sidebarSelection = .violations(nil) }) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { ViolationInspector(session: session) }
}

#Preview(
  "Several Selected",
  traits: .sampleSession { session in
    session.sidebarSelection = .violations(nil)
    session.selectedFlightIDs = Set(session.logbook?.flights.prefix(3).map(\.id) ?? [])
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  InspectorColumnPreview { ViolationInspector(session: session) }
}
