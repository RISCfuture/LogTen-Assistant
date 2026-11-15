import AuditWorkflow
import Foundation
import LogbookModel
import Review
import UniformTypeIdentifiers

extension LogbookSession {
  /// Whether there are findings to export.
  var canExport: Bool { auditRun != nil }

  /// Asks where to save the findings, with their decisions and notes, as a spreadsheet, and
  /// saves them.
  func exportFindings() async {
    guard let auditRun,
      let url = FilePanels.saveLocation(
        named: String(localized: "\(reference.title) Findings"),
        type: .commaSeparatedText,
        title: String(localized: "Export Findings")
      )
    else { return }
    let rows = FindingRow.rows(
      for: auditRun.findings,
      book: reviewBook,
      picked: pickedCorrections,
      pickedOptionalEdits: pickedOptionalEdits,
      customFields: logbook?.customFields ?? [],
      flight: flight,
      segment: auditRun.segment(for:)
    )
    let notes = reviewBook.records.mapValues(\.note)
    do {
      let data = try await FindingRow.csvExport(
        timeZone: settings.pilot.homeTimeZone,
        notes: notes
      )
      .data(for: rows)
      try data.write(to: url, options: .atomic)
    } catch {
      actionError = error
    }
  }
}

extension FindingRow {
  /// The columns a findings spreadsheet has: what the review tables show, and the note.
  fileprivate static func csvExport(timeZone: TimeZone, notes: [FindingID: String])
    -> CSVExport<Self>
  {
    let date = Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day()
    return CSVExport(columns: [
      .init(String(localized: "Date")) { $0.occurredAt?.formatted(date) ?? "" },
      .init(String(localized: "Aircraft")) { $0.registration },
      .init(String(localized: "Route")) { $0.route },
      .init(String(localized: "Check")) { $0.ruleTitle },
      .init(String(localized: "Severity")) { $0.severity.title },
      .init(String(localized: "Problem")) { $0.message },
      .init(String(localized: "Correction")) { $0.changeSummary },
      .init(String(localized: "Decision")) { $0.decisionTitle },
      .init(String(localized: "Note")) { notes[$0.id] ?? "" }
    ])
  }
}
