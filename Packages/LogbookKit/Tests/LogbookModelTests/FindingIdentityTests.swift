import Foundation
import LogbookModel
import LogbookTestSupport
import Testing

@Suite
struct `Finding identity` {
  @Test
  func `serializes canonical JSON with sorted keys and escaped non-ASCII`() {
    let value: JSONValue = [
      "zeta": [1, 2.5, nil, true],
      "alpha": "Café 🛩 \"q\" \\ \n\t\u{01}\u{7F}/",
      "Beta": ["n": 5.0, "m": -3, "big": 1e16, "small": 1e-05]
    ]
    #expect(
      CanonicalJSON.string(for: value)
        == #"{"Beta":{"big":1e+16,"m":-3,"n":5.0,"small":1e-05},"alpha":"Caf\u00e9 \ud83d\udee9 \"q\" \\ \n\t\u0001\u007f/","zeta":[1,2.5,null,true]}"#
    )
  }

  @Test
  func `derives the same identifier from the same rule, records and facts`() {
    let records = ["b-2", "a-1", "pk:10"].map(RecordID.init(rawValue:))
    let finding = Finding(
      rule: RuleID(rawValue: "duplicate_flight"),
      recordIDs: records,
      facts: TestFacts("A")
    )
    let again = Finding(
      rule: RuleID(rawValue: "duplicate_flight"),
      recordIDs: records.reversed(),
      facts: TestFacts("B")
    )

    #expect(finding.id == again.id)
    #expect(finding.recordIDs.map(\.rawValue) == ["a-1", "b-2", "pk:10"])
  }

  @Test
  func `changes identifier when the facts or rule change`() {
    let records = [RecordID(rawValue: "a-1")]
    let first = Finding(
      rule: RuleID(rawValue: "night"),
      recordIDs: records,
      facts: TestFacts(value: "30")
    )

    #expect(
      first.id
        != Finding(
          rule: RuleID(rawValue: "night"),
          recordIDs: records,
          facts: TestFacts(value: "31")
        ).id
    )
    #expect(
      first.id
        != Finding(rule: RuleID(rawValue: "day"), recordIDs: records, facts: TestFacts(value: "30"))
        .id
    )
  }
}

@Suite
struct `Correction options` {
  private static let first = RecordID(rawValue: "F1")
  private static let second = RecordID(rawValue: "F2")

  private static func clear(_ field: LogTenFieldKey, on id: RecordID) -> FieldChange {
    FieldChange(flightKey: "key", recordID: id, field: field, old: .integer(120), new: .integer(0))
  }

  @Test
  func `are identified by their changes alone`() {
    let changes = [Self.clear(.flightSIC, on: Self.first)]

    #expect(
      CorrectionOption(title: "Clear SIC", changes: changes).id
        == CorrectionOption(title: "Remove SIC", detail: "SIC is cleared", changes: changes).id
    )
    #expect(
      CorrectionOption(title: "Clear SIC", changes: changes).id
        != CorrectionOption(title: "Clear SIC", changes: [Self.clear(.flightPIC, on: Self.first)])
        .id
    )
    let alsoPIC = OptionalEdit(
      title: "Also Clear PIC",
      changes: [Self.clear(.flightPIC, on: Self.first)]
    )
    #expect(
      CorrectionOption(title: "Clear SIC", changes: changes, optionalEdits: [alsoPIC]).id
        == CorrectionOption(title: "Clear SIC", changes: changes).id
    )
  }

  @Test
  func `make the optional edits the reviewer's choices include, each by default until chosen`()
    throws
  {
    let alsoPIC = OptionalEdit(
      title: "Also Clear PIC",
      changes: [Self.clear(.flightPIC, on: Self.first)]
    )
    let alsoNight = OptionalEdit(
      title: "Also Clear Night",
      changes: [Self.clear(.flightNight, on: Self.first)],
      isOnByDefault: false
    )
    let option = CorrectionOption(
      title: "Clear SIC",
      changes: [Self.clear(.flightSIC, on: Self.first)],
      optionalEdits: [alsoPIC, alsoNight]
    )
    let defaults = OptionalEditChoices()
    let swapped = defaults.setting(alsoPIC, included: false).setting(alsoNight, included: true)

    #expect(option.changes(including: defaults) == option.changes + alsoPIC.changes)
    #expect(option.changes(including: swapped) == option.changes + alsoNight.changes)
    #expect(swapped.setting(alsoPIC, included: true).setting(alsoNight, included: false).isEmpty)

    let saved = try JSONEncoder().encode(swapped)
    #expect(try JSONDecoder().decode(OptionalEditChoices.self, from: saved) == swapped)
  }

  @Test
  func `keep their options when restricted by a signed or locked flight, signed first`() {
    let finding = Finding(
      rule: RuleID(rawValue: "seat_time"),
      recordIDs: [Self.first, Self.second],
      facts: TestFacts(),
      corrections: [
        CorrectionOption(title: "Clear SIC", changes: [Self.clear(.flightSIC, on: Self.first)])
      ]
    )
    var signed = Flight(id: Self.first, date: .now)
    signed.isSigned = true
    var locked = Flight(id: Self.second, date: .now)
    locked.isLocked = true
    let open = Flight(id: Self.second, date: .now)

    let restricted = finding.markingCorrectionRestriction(on: [
      Self.first: signed, Self.second: locked
    ])
    #expect(restricted.corrections == finding.corrections)
    #expect(restricted.correctionRestriction == .signed)
    #expect(restricted.id == finding.id)
    #expect(
      finding.markingCorrectionRestriction(on: [Self.second: locked]).correctionRestriction
        == .locked
    )
    #expect(finding.markingCorrectionRestriction(on: [Self.second: open]) == finding)

    let changeOnly = Finding(
      rule: RuleID(rawValue: "seat_time"),
      recordIDs: [Self.first],
      facts: TestFacts(),
      corrections: [
        CorrectionOption(title: "Clear SIC", changes: [Self.clear(.flightSIC, on: Self.second)])
      ]
    )
    #expect(
      changeOnly.markingCorrectionRestriction(on: [Self.second: signed]).correctionRestriction
        == .signed
    )

    let informational = Finding(
      rule: RuleID(rawValue: "seat_time"),
      recordIDs: [Self.first],
      facts: TestFacts()
    )
    #expect(informational.markingCorrectionRestriction(on: [Self.first: signed]) == informational)
  }

  @Test
  func `read the severity tiers' former names`() throws {
    let decoded = try JSONDecoder().decode(
      [Severity].self,
      from: Data(#"["review", "probable", "error", "warning"]"#.utf8)
    )
    #expect(decoded == [.suggestion, .questionable, .discrepancy, .questionable])
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode([Severity].self, from: Data(#"["fatal"]"#.utf8))
    }
  }
}
