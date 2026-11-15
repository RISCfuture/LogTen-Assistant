import AuditWorkflow
import Corrections
import Foundation
import LogbookModel
import LogbookTestSupport
import Review
import Testing

@Suite
struct `Review book` {
  private let changed = Finding(
    rule: RuleID(rawValue: "telemetry_time"),
    recordIDs: [RecordID(rawValue: "A")],
    facts: TestFacts("In differs."),
    corrections: [
      CorrectionOption(
        title: "Use FlySto’s Time",
        changes: [
          FieldChange(
            flightKey: "key-A",
            recordID: RecordID(rawValue: "A"),
            field: .flightActualArrivalTime,
            old: .null,
            new: .date(utc("2026-10-12T15:25:00Z"))
          )
        ]
      )
    ]
  )
  private let seats = Finding(
    rule: RuleID(rawValue: "seat_time"),
    recordIDs: [RecordID(rawValue: "D")],
    facts: TestFacts("PIC and SIC both fill total time."),
    corrections: [.flightSIC, .flightPIC].map { field in
      CorrectionOption(
        title: "Clear \(field.rawValue)",
        changes: [
          FieldChange(
            flightKey: "key-D",
            recordID: RecordID(rawValue: "D"),
            field: field,
            old: .integer(120),
            new: .integer(0)
          )
        ]
      )
    }
  )
  private let note = Finding(
    rule: RuleID(rawValue: "night_review"),
    recordIDs: [RecordID(rawValue: "B")],
    facts: TestFacts()
  )
  private let other = Finding(
    rule: RuleID(rawValue: "duplicate"),
    recordIDs: [RecordID(rawValue: "C")],
    facts: TestFacts()
  )

  @Test
  func `restores the previous decisions it returns`() throws {
    var book = ReviewBook()
    book.decide(.falsePositive, for: [changed], note: "Logged right.")
    let original = book

    let previous = book.decide(.correction, for: [changed, note])
    for (id, record) in previous { book.set(record, for: id) }

    #expect(book == original)
  }

  @Test
  func `clears a finding decided unreviewed`() {
    var book = ReviewBook()
    book.decide(.correction, for: [changed])

    book.decide(.unreviewed, for: [changed])

    #expect(book.records.isEmpty)
  }

  @Test
  func `approves corrections through their only option or the one chosen`() {
    var book = ReviewBook()
    book.decide(.correction, for: [changed, note, seats])

    #expect(book.records[changed.id]?.correctionOptionID == changed.corrections[0].id)
    #expect(book.approved(in: [changed, note, seats, other]).map(\.option) == changed.corrections)

    book.decide(.correction, for: [seats], choosing: seats.corrections[1].id)

    #expect(
      book.approved(in: [changed, seats]).map(\.option) == [
        changed.corrections[0], seats.corrections[1]
      ]
    )
  }

  @Test
  func `approves an option with the optional edits the reviewer keeps`() throws {
    let total = FieldChange(
      flightKey: "key-E",
      recordID: RecordID(rawValue: "E"),
      field: .flightTotalTime,
      old: .integer(60),
      new: .integer(90)
    )
    let edits = [LogTenFieldKey.flightPIC, .flightCrossCountry].map { field in
      OptionalEdit(
        title: "Also Set \(field.rawValue)",
        changes: [
          FieldChange(
            flightKey: "key-E",
            recordID: RecordID(rawValue: "E"),
            field: field,
            old: .integer(60),
            new: .integer(90)
          )
        ]
      )
    }
    let block = Finding(
      rule: RuleID(rawValue: "block_duration"),
      recordIDs: [RecordID(rawValue: "E")],
      facts: TestFacts("Out to in differs."),
      corrections: [
        CorrectionOption(title: "Use the Out-to-In Time", changes: [total], optionalEdits: edits)
      ]
    )
    var book = ReviewBook()

    book.decide(
      .correction,
      for: [block],
      optionalEditChoices: OptionalEditChoices().setting(edits[1], included: false)
    )

    let approved = try #require(book.approved(in: [block]).first)
    #expect(approved.changes == [total] + edits[0].changes)
  }

  @Test
  func `finds the next unreviewed finding, wrapping around`() {
    var book = ReviewBook()
    book.decide(.needsEvidence, for: [note])
    let order = [changed.id, note.id, other.id]

    #expect(book.nextUnreviewed(after: changed.id, in: order) == other.id)
    #expect(book.nextUnreviewed(after: other.id, in: order) == changed.id)
    #expect(book.nextUnreviewed(after: other.id, in: order, forward: false) == changed.id)
    #expect(book.nextUnreviewed(after: nil, in: order) == changed.id)
  }

  @Test
  func `carries decisions forward only while the records are unchanged`() throws {
    let before = logbook([flight("A"), flight("B")])
    let previous = ReviewedAudit(findings: [changed, note], logbook: before, settings: .init())
    let decisions = [
      ReviewRecord(findingID: changed.id, decision: .correction, decidedAt: .now),
      ReviewRecord(findingID: note.id, decision: .falsePositive, decidedAt: .now)
    ]
    let after = logbook([flight("A"), flight("B", in: "2026-10-12T15:30:00Z")])
    let current = ReviewedAudit(findings: [changed, note], logbook: after, settings: .init())

    let (book, result) = ReviewBook.carriedForward(
      from: ReviewState(audit: previous, decisions: decisions),
      to: current
    )

    #expect(book.decision(for: changed.id) == .correction)
    #expect(book.decision(for: note.id) == .unreviewed)
    #expect(result?.retired.isEmpty == true)
  }
}
