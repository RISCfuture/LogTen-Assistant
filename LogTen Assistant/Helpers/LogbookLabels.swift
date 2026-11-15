import Corrections
import Foundation
import LogbookModel

/// Names flights and fields the way the session's logbook shows them.
struct LogbookLabels {
  let session: LogbookSession

  private var customFields: [CustomFieldDefinition] { session.logbook?.customFields ?? [] }

  /// The flight's date, registration and route, or `nil` if it isn't in the logbook.
  func flight(_ recordID: RecordID) -> String? {
    session.flight(recordID).map { flight in
      [
        LogbookFormat.date(flight.date, in: session.settings.pilot.homeTimeZone),
        flight.aircraft?.registration, LogbookFormat.route(of: flight)
      ]
      .compactMap(\.self).joined(separator: " · ")
    }
  }

  /// The flight's date, registration and route, or a note that it is no longer in the logbook.
  func flightHeading(_ recordID: RecordID) -> String {
    flight(recordID) ?? String(localized: "Flight Not in Logbook")
  }

  /// The first flight's date, registration and route, or nothing if none is in the logbook.
  func flight(of recordIDs: [RecordID]) -> String {
    recordIDs.lazy.compactMap(flight).first ?? ""
  }

  /// The field's title in LogTen.
  func field(_ key: LogTenFieldKey) -> String {
    LogbookFormat.fieldTitle(key, customFields: customFields)
  }

  /// The change's current and new values.
  func values(of change: FieldChange) -> String {
    LogbookFormat.auditChange(change)
  }

  /// What a verification found, in terms of the flight it names, if any.
  func explanation(of issue: VerificationIssue) -> String {
    switch issue {
      case .flightsAdded(let ids):
        String(localized: "\(ids.count, format: .number) entries appeared in the logbook.")
      case .flightsRemoved(let ids):
        String(localized: "\(ids.count, format: .number) entries disappeared from the logbook.")
      case .batchFlightProtected:
        String(localized: "The flight is now locked or signed.")
      case .flightKeyChanged:
        String(localized: "LogTen’s identifier for the flight changed.")
      case .flightKeyNotUnique:
        String(localized: "Another flight now shares LogTen’s identifier for this one.")
      case let .unexpectedValue(_, key, expected, found):
        unexpectedValue(key, expected: expected, found: found)
      case .crewOrApproachesChanged:
        String(localized: "The flight’s crew, passengers or approaches changed.")
      case .signatureChanged:
        String(localized: "The flight was signed or lost its signature.")
    }
  }
}

extension LogbookLabels {
  fileprivate func unexpectedValue(
    _ key: LogTenFieldKey,
    expected: FieldValue,
    found: FieldValue
  ) -> String {
    let values = LogbookFormat.auditValues(found, expected, of: key)
    return String(localized: "\(field(key)) is \(values.first), not \(values.second).")
  }
}

extension VerificationIssue {
  /// The one flight the issue is about, or `nil` when it counts flights added or removed.
  var recordID: RecordID? {
    switch self {
      case .flightsAdded, .flightsRemoved: nil
      case .batchFlightProtected(let id), .flightKeyChanged(let id), .flightKeyNotUnique(let id),
        .unexpectedValue(let id, _, _, _), .crewOrApproachesChanged(let id),
        .signatureChanged(let id):
        id
    }
  }
}
