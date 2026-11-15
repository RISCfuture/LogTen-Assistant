import Foundation
import LogbookModel
import LogbookTestSupport
import Review
import Testing

/// Audit runs over a two-flight logbook whose records and findings tests change between runs.
private struct Runs {
  static let storeUUID = UUID()
  static let first = RecordID(rawValue: "F1")
  static let second = RecordID(rawValue: "F2")

  var fingerprints: [RecordID: RecordFingerprint] = [
    first: RecordFingerprint(rawValue: "a"), second: RecordFingerprint(rawValue: "b")
  ]

  static func finding(_ id: RecordID, night: Int, rule: String = "time_subset") -> Finding {
    Finding(
      rule: RuleID(rawValue: rule),
      recordIDs: [id],
      facts: TestFacts(value: "night \(night)")
    )
  }

  func audit(_ findings: [Finding]) -> ReviewedAudit {
    ReviewedAudit(
      identity: AuditIdentity(
        storeUUID: Self.storeUUID,
        logbookFingerprint: fingerprints.values.map(\.rawValue).sorted().joined(),
        settingsFingerprint: "",
        asOf: nil,
        findingIDs: findings.map(\.id)
      ),
      findings: findings.map(ReviewedFinding.init),
      recordFingerprints: fingerprints
    )
  }
}

private func decide(_ finding: Finding, _ decision: ReviewDecision = .falsePositive)
  -> ReviewRecord
{
  ReviewRecord(findingID: finding.id, decision: decision, decidedAt: .now)
}

@Suite
struct `Carrying decisions forward` {
  @Test
  func `keeps a decision when its records and facts are unchanged`() {
    let runs = Runs()
    let finding = Runs.finding(Runs.first, night: 90)
    let decision = decide(finding)

    let result = DecisionCarryForward.carry(
      [decision],
      from: runs.audit([finding]),
      to: runs.audit([finding, Runs.finding(Runs.second, night: 70)])
    )
    #expect(result.decisions == [finding.id: decision])
  }

  @Test
  func `keeps a decision made against a saved run`() throws {
    let runs = Runs()
    let finding = Runs.finding(Runs.first, night: 66)
    let saved = try JSONDecoder().decode(
      ReviewedAudit.self,
      from: JSONEncoder().encode(runs.audit([finding]))
    )

    let decision = decide(finding)
    let result = DecisionCarryForward.carry([decision], from: saved, to: runs.audit([finding]))
    #expect(result.decisions == [finding.id: decision])
  }

  @Test
  func `reads a decision saved without optional-edit choices`() throws {
    let finding = Runs.finding(Runs.first, night: 66)
    let saved = Data(
      #"{"findingID":"\#(finding.id)","decision":"correction","note":"","decidedAt":0}"#.utf8
    )

    let record = try JSONDecoder().decode(ReviewRecord.self, from: saved)

    #expect(record.decision == .correction)
    #expect(record.optionalEditChoices.isEmpty)
  }

  @Test
  func `carries an approved correction only while the finding still offers its option`() {
    let runs = Runs()
    let change = FieldChange(
      flightKey: "key",
      recordID: Runs.first,
      field: .flightNight,
      old: .integer(90),
      new: .integer(60)
    )
    var finding = Runs.finding(Runs.first, night: 90)
    finding.corrections = [CorrectionOption(title: "Correct Night", changes: [change])]
    let decision = ReviewRecord(
      findingID: finding.id,
      decision: .correction,
      correctionOptionID: finding.corrections[0].id,
      decidedAt: .now
    )
    var withdrawn = finding
    withdrawn.corrections = []

    let kept = DecisionCarryForward.carry(
      [decision],
      from: runs.audit([finding]),
      to: runs.audit([finding])
    )
    let dropped = DecisionCarryForward.carry(
      [decision],
      from: runs.audit([finding]),
      to: runs.audit([withdrawn])
    )

    #expect(kept.decisions[finding.id] == decision)
    #expect(dropped.decisions[finding.id] == nil)
  }

  @Test
  func `drops a decision when a record it involves changed`() {
    var runs = Runs()
    let finding = Runs.finding(Runs.first, night: 90)
    let previous = runs.audit([finding])
    runs.fingerprints[Runs.first] = RecordFingerprint(rawValue: "changed")

    let result = DecisionCarryForward.carry(
      [decide(finding)],
      from: previous,
      to: runs.audit([finding])
    )
    #expect(result.decisions.isEmpty && result.retired.isEmpty)
  }

  @Test
  func `drops a decision when new facts replace the finding`() {
    let runs = Runs()
    let finding = Runs.finding(Runs.first, night: 90)
    let replacement = Runs.finding(Runs.first, night: 95)

    let result = DecisionCarryForward.carry(
      [decide(finding)],
      from: runs.audit([finding]),
      to: runs.audit([replacement])
    )
    #expect(result.decisions.isEmpty && result.retired.isEmpty)
  }

  @Test
  func `retires a reviewed finding the new run no longer produces`() {
    let runs = Runs()
    let finding = Runs.finding(Runs.first, night: 90)
    let decision = decide(finding, .correction)

    let result = DecisionCarryForward.carry(
      [decision],
      from: runs.audit([finding]),
      to: runs.audit([Runs.finding(Runs.first, night: 90, rule: "block_duration")])
    )
    #expect(
      result.retired == [RetiredFinding(finding: ReviewedFinding(finding), decision: decision)]
    )
  }

  @Test
  func `drops a decision the previous run has no finding for`() {
    let runs = Runs()
    let known = Runs.finding(Runs.first, night: 90)
    let stray = decide(Runs.finding(Runs.second, night: 70), .needsEvidence)

    let result = DecisionCarryForward.carry(
      [decide(known), stray],
      from: runs.audit([known]),
      to: runs.audit([known])
    )

    #expect(Set(result.decisions.keys) == [known.id])
  }
}

@Suite
struct `Audit identity` {
  @Test
  func `doesn't depend on the order sets in the settings encode in`() {
    let logbook = Logbook(identity: LogbookIdentity(storeUUID: Runs.storeUUID))
    let rules = (0..<20).map { RuleID(rawValue: "rule_\($0)") }
    var first = LogbookSettings()
    first.rules.disabledRules = Set(rules)
    var second = LogbookSettings()
    for rule in rules.reversed() { second.rules.disabledRules.insert(rule) }
    var changed = first
    changed.rules.disabledRules.remove(rules[0])

    let identity = ReviewedAudit(findings: [], logbook: logbook, settings: first).identity
    #expect(identity == ReviewedAudit(findings: [], logbook: logbook, settings: second).identity)
    #expect(identity != ReviewedAudit(findings: [], logbook: logbook, settings: changed).identity)
  }

  @Test
  func `fingerprints a group by its definition and membership, not member order`() {
    let id = RecordID(rawValue: "G1")
    func fingerprint(members: [String]) -> RecordFingerprint? {
      let group = LogbookGroup(
        id: id,
        name: "Trip",
        memberFlightIDs: members.map { RecordID(rawValue: $0) }
      )
      let logbook = Logbook(
        identity: LogbookIdentity(storeUUID: Runs.storeUUID),
        groups: [group]
      )
      return ReviewedAudit.fingerprints(of: logbook)[id]
    }

    let original = fingerprint(members: ["F1", "F2"])
    #expect(original != nil)
    #expect(original == fingerprint(members: ["F2", "F1"]))
    #expect(original != fingerprint(members: ["F1", "F2", "F3"]))
  }
}
