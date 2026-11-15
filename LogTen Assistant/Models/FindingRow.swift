import Audit
import AuditWorkflow
import Foundation
import LogbookModel
import Review
import Tracks

/// One finding in a review table, with what the table shows of its flight and decision.
nonisolated struct FindingRow: Identifiable, Hashable {
  /// The finding.
  let finding: Finding

  /// The first flight the finding involves, if it involves one.
  let flight: Flight?

  /// The aircraft track the finding is about, for activity that matches no flight.
  let segment: TrackSegment?

  /// The user's decision.
  let decision: ReviewDecision

  /// The changes the row shows: the shown correction option's, with the optional edits the
  /// reviewer included.
  let changes: [FieldChange]

  /// The logbook's custom fields, for naming changed fields.
  let customFields: [CustomFieldDefinition]

  var id: FindingID { finding.id }

  /// When the flight happened, or the track began, if the finding involves either.
  var occurredAt: Date? { flight?.date ?? segment?.start }

  var date: Date { occurredAt ?? .distantPast }

  var registration: String { flight?.aircraft?.registration ?? segment?.registration ?? "" }

  /// Every flight the finding involves.
  var involvedFlights = [Flight]()

  /// Why a flight the finding involves can't be edited in LogTen as it stands, if one can't:
  /// signed if any is signed, otherwise locked if any is locked.
  var flightRestriction: CorrectionRestriction? {
    CorrectionRestriction(protecting: involvedFlights)
  }

  var route: String { flight.flatMap(LogbookFormat.route(of:)) ?? "" }

  var ruleTitle: String { RuleDisplay.title(of: finding.rule) }

  var message: String { finding.message }

  /// The smart group a group finding is about, or an empty string for other findings.
  var groupName: String { (finding.facts as? SmartGroupFacts)?.groupName ?? "" }

  /// The regulation the finding cites, or an empty string.
  var citation: String { finding.citation ?? "" }

  var severity: Severity { finding.severity }

  var severityRank: Int { Severity.allCases.firstIndex(of: finding.severity) ?? 0 }

  var decisionTitle: String { decision.title }

  /// The shown correction's changes, as “Field: old → new”, or “Fix in LogTen” for a finding
  /// the user will fix by hand.
  var changeSummary: String {
    guard decision != .fixInLogTen else { return String(localized: "Fix in LogTen") }
    return changes.map { change in
      let title = LogbookFormat.fieldTitle(change.field, customFields: customFields)
      let values = LogbookFormat.auditValues(change.old, change.new, of: change.field)
      return String(localized: "\(title): \(values.first) → \(values.second)")
    }
    .joined(separator: "; ")
  }

  /**
   Builds rows for findings.

   - Parameters:
     - findings: The findings.
     - book: The user's decisions.
     - picked: The correction options picked in the inspector, by finding.
     - pickedOptionalEdits: The choices about optional edits made in the inspector, by finding.
     - customFields: The logbook's custom fields.
     - flight: Looks up a flight by identifier.
     - segment: Finds the track a finding is about; by default none.
   */
  static func rows(
    for findings: [Finding],
    book: ReviewBook,
    picked: [FindingID: CorrectionOptionID],
    pickedOptionalEdits: [FindingID: OptionalEditChoices],
    customFields: [CustomFieldDefinition],
    flight: (RecordID) -> Flight?,
    segment: (Finding) -> TrackSegment? = { _ in nil }
  ) -> [Self] {
    findings.map { finding in
      Self(
        finding: finding,
        flight: finding.recordIDs.lazy.compactMap(flight).first,
        segment: segment(finding),
        decision: book.decision(for: finding.id),
        changes: book.shownChanges(
          of: finding,
          picked: picked[finding.id],
          pickedOptionalEdits: pickedOptionalEdits[finding.id]
        ),
        customFields: customFields,
        involvedFlights: finding.recordIDs.compactMap(flight)
      )
    }
  }
}

nonisolated extension ReviewBook {
  /// The correction option to show for a finding: the one its decision records, otherwise the
  /// one picked, otherwise the first it offers. A finding approved for correction without an
  /// option, which offers several, shows none, since the choice is still to be made.
  func shownCorrection(
    of finding: Finding,
    picked: CorrectionOptionID?
  ) -> CorrectionOption? {
    let record = records[finding.id]
    if let option = finding.correction(record?.correctionOptionID) ?? finding.correction(picked) {
      return option
    }
    let awaitsChoice = record?.decision == .correction && finding.corrections.count > 1
    return awaitsChoice ? nil : finding.corrections.first
  }

  /// The choices about optional edits to show for a finding: those its correction decision
  /// records, otherwise those picked, otherwise every edit's default.
  func shownOptionalEditChoices(
    of finding: Finding,
    picked: OptionalEditChoices?
  ) -> OptionalEditChoices {
    guard let record = records[finding.id], record.decision == .correction else {
      return picked ?? OptionalEditChoices()
    }
    return record.optionalEditChoices
  }

  /// The changes to show for a finding: its shown correction option's, with the optional edits
  /// its shown choices include.
  func shownChanges(
    of finding: Finding,
    picked: CorrectionOptionID?,
    pickedOptionalEdits: OptionalEditChoices?
  ) -> [FieldChange] {
    let choices = shownOptionalEditChoices(of: finding, picked: pickedOptionalEdits)
    return shownCorrection(of: finding, picked: picked)?.changes(including: choices) ?? []
  }
}
