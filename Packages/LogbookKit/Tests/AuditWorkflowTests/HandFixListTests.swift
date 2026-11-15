import AuditWorkflow
import Corrections
import Foundation
import LogbookModel
import LogbookTestSupport
import Testing

struct `Hand-fix list` {
  private static let earlier = RecordID(rawValue: "earlier")
  private static let later = RecordID(rawValue: "later")

  private static let logbook = AuditWorkflowTests.logbook([
    Flight(id: later, date: Date(timeIntervalSince1970: 2_000_000)),
    Flight(id: earlier, date: Date(timeIntervalSince1970: 1_000_000))
  ])

  private static func finding(_ rule: String, on records: RecordID..., value: String = "")
    -> Finding
  {
    Finding(rule: RuleID(rawValue: rule), recordIDs: records, facts: TestFacts(value: value))
  }

  @Test
  func `groups findings by entry in logbook order, with their notes`() {
    let seat = Self.finding("crew_seat", on: Self.later)
    let total = Self.finding("block_duration", on: Self.earlier)
    let night = Self.finding("night_time", on: Self.later)

    let list = HandFixList(
      findings: [seat, total, night],
      notes: [seat.id: "Move the instructor"],
      logbook: Self.logbook
    )

    #expect(list.entries.map(\.recordID) == [Self.earlier, Self.later])
    #expect(list.entries[1].items.map(\.id) == [seat.id, night.id])
    #expect(list.entries[1].items[0].note == "Move the instructor")
  }

  @Test
  func `lists the recommended correction's values for a finding without an approved fix`() {
    let night = Self.finding("night_time", on: Self.later)
    let changes = [
      FieldChange(
        flightKey: "later",
        recordID: Self.later,
        field: .flightNight,
        old: .integer(90),
        new: .integer(75)
      )
    ]

    let list = HandFixList(
      findings: [night],
      recommendations: [night.id: changes],
      logbook: Self.logbook
    )

    #expect(list.items[0].changes == changes)
    #expect(list.items[0].restriction == nil)
  }

  @Test
  func `clears a finding only when no finding of its rule remains about its records`() {
    let seat = Self.finding("crew_seat", on: Self.later, value: "PIC")
    let total = Self.finding("block_duration", on: Self.earlier)
    let list = HandFixList(findings: [seat, total], logbook: Self.logbook)

    let rerun = [
      Self.finding("crew_seat", on: Self.later, value: "SIC"),
      Self.finding("block_duration", on: Self.later)
    ]

    #expect(list.cleared(by: rerun) == [total.id])
  }
}
