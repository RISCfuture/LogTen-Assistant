public import Corrections
public import Foundation
public import LogbookModel

/**
 The findings to fix by hand in LogTen, grouped by logbook entry.

 It holds the findings the user marked to fix in LogTen and the approved fixes LogTen can't
 import, each with the user's note and the values to enter, when a correction recommends some. Checking a
 fresh audit against it tells which findings the user's edits cleared.
 */
public struct HandFixList: Hashable, Sendable {
  /// The entries to edit, in logbook order.
  public let entries: [Entry]

  /// Every finding on the list.
  public var items: [Item] { entries.flatMap(\.items) }

  /**
   Creates the list.

   - Parameters:
     - findings: The findings to fix by hand, in the order to list them within an entry.
     - notes: The user's notes, by finding.
     - checklist: The changes to approved fixes that LogTen can't import, to enter by hand.
     - recommendations: The changes to recommend for findings with no approved fix, by
       finding.
     - logbook: The logbook the findings were found in, which orders the entries.
   */
  public init(
    findings: [Finding],
    notes: [FindingID: String] = [:],
    checklist: ManualChecklist = ManualChecklist(items: []),
    recommendations: [FindingID: [FieldChange]] = [:],
    logbook: Logbook
  ) {
    let items = findings.map { finding in
      let approved = checklist.items.filter { $0.findingID == finding.id }
      return Item(
        finding: finding,
        note: notes[finding.id] ?? "",
        changes: approved.isEmpty ? recommendations[finding.id] ?? [] : approved.map(\.change),
        restriction: approved.first?.instruction
      )
    }
    let dates = Dictionary(logbook.flights.map { ($0.id, $0.date) }) { first, _ in first }
    entries = Dictionary(grouping: items, by: \.recordID)
      .map { Entry(recordID: $0.key, date: dates[$0.key], items: $0.value) }
      .sorted(using: [KeyPathComparator(\.sortDate), KeyPathComparator(\.recordID.rawValue)])
  }

  /**
   The findings a fresh audit no longer reports.

   A finding counts as still reported when the audit has one of the same rule about the same
   records, even if its details changed, since the entry still needs attention.

   - Parameter findings: The findings of an audit run after the user edited the logbook.
   - Returns: The cleared findings' identifiers.
   */
  public func cleared(by findings: [Finding]) -> Set<FindingID> {
    let remaining = Set(findings.map(Subject.init))
    return Set(items.filter { !remaining.contains(Subject($0.finding)) }.map(\.id))
  }

  /// One logbook entry to edit and the findings about it.
  public struct Entry: Identifiable, Hashable, Sendable {
    /// The record the findings are about, usually a flight.
    public let recordID: RecordID

    /// The flight's date, if the record is a flight.
    public let date: Date?

    /// The findings to fix in the entry.
    public let items: [Item]

    public var id: RecordID { recordID }

    fileprivate var sortDate: Date { date ?? .distantFuture }
  }

  /// One finding to fix by hand.
  public struct Item: Identifiable, Hashable, Sendable {
    /// The finding.
    public let finding: Finding

    /// The user's note on the finding.
    public let note: String

    /// The values to enter: those of the approved correction LogTen can't import, otherwise
    /// those of the correction recommended for the finding.
    public let changes: [FieldChange]

    /// Why the entry has to be edited by hand, when the finding was approved for a correction
    /// LogTen can't import.
    public let restriction: String?

    /// What to do about the finding when no correction recommends values.
    public var advice: String? { changes.isEmpty ? finding.recommendation : nil }

    public var id: FindingID { finding.id }

    fileprivate var recordID: RecordID { finding.recordIDs.first ?? RecordID(rawValue: "") }
  }

  /// What makes two findings the same problem: their rule and their records.
  private struct Subject: Hashable {
    let rule: RuleID
    let recordIDs: Set<RecordID>

    init(_ finding: Finding) {
      rule = finding.rule
      recordIDs = Set(finding.recordIDs)
    }
  }
}
