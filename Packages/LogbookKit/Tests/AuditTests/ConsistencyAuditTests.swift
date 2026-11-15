@testable import Audit
import Foundation
import LogbookModel
import Testing

@Suite
struct `Consistency audit` {
  private typealias Fixtures = ConsistencyFixtures

  private func run(
    _ flights: [Flight],
    settings: LogbookSettings = Fixtures.settings,
    options: ConsistencyAuditOptions = .init()
  ) -> ConsistencyAuditResult {
    ConsistencyAudit(settings: settings, options: options).run(on: Fixtures.logbook(flights))
  }

  private func rules(_ result: ConsistencyAuditResult) -> [String] {
    result.findings.map(\.rule.rawValue)
  }

  @Test
  func `identifies findings the same way on every run, and anew when a record changes`() {
    let options = ConsistencyAuditOptions(boundedCustomTimeFields: [Fixtures.simInstrument])
    let audit = ConsistencyAudit(settings: Fixtures.settings, options: options)
    let logbook = Fixtures.timeAndCountProblems
    var changed = logbook
    changed.flights[0].times.night += 1

    let identifiers = audit.run(on: logbook).findings.map(\.id)
    #expect(Set(identifiers.map(\.self)).count == identifiers.count)
    #expect(audit.run(on: logbook).findings.map(\.id) == identifiers)
    #expect(audit.run(on: changed).findings.map(\.id) != identifiers)
  }

  @Test
  func `drops findings of disabled rules`() {
    var settings = Fixtures.settings
    settings.rules.disabledRules = [ConsistencyRule.timeSubset.id]
    let flight = Fixtures.flight("F1", day: 1) { $0.times.night = 90 }

    #expect(rules(run([flight], settings: settings)).isEmpty)
    #expect(rules(run([flight])) == ["time_subset"])
  }

  @Test
  func `has one registered check per implemented rule`() {
    let reported = ConsistencyCheckRegistry.checks.flatMap(\.rules)

    #expect(reported.count == Set(reported).count)
  }

  @Test
  func `skips night-full-stop checks when the role is unmapped`() {
    let flight = Fixtures.flight("F1", day: 1) {
      $0[field: Fixtures.nightFullStops] = .integer(2)
      $0.counts.nightLandings = 2
    }

    #expect(rules(run([flight], settings: LogbookSettings())).isEmpty)
    #expect(rules(run([flight])) == ["missing_full_stops"])
  }

  @Test
  func `exempts simulator sessions from time and duration checks`() {
    let session = Fixtures.flight("F1", day: 1, totalMinutes: 1500, aircraft: Fixtures.simulator) {
      $0.times.simulator = 1500
      $0.times.simulatedInstrument = 1600
    }
    #expect(rules(run([session])).isEmpty)
  }

  @Test
  func `flags IFR time only in aircraft marked not IFR-capable`() {
    var settings = Fixtures.settings
    settings.aircraft["N12345"] = AircraftSettings(isIFRCapable: false)
    let instrument = Fixtures.flight("F1", day: 1) { $0.times.actualInstrument = 20 }
    let hood = Fixtures.flight("F2", day: 2) { $0.times.simulatedInstrument = 20 }

    let result = run([instrument, hood], settings: settings)
    #expect(result.findings.map(\.recordIDs) == [["F1"]])
    let facts = result.findings.first?.facts as? IFRCapabilityFacts
    #expect(facts?.actualInstrumentMinutes == 20)
    #expect(facts?.ifrMinutes == nil)
  }

  @Test
  func `flags counted approaches without a type and named approaches without a quantity`() {
    let typed = Approach(id: "AP1", type: .ILS, count: 2)
    let untyped = Approach(id: "AP2", type: nil, count: 1)
    let uncounted = Approach(id: "AP3", type: .RNAV, count: 0)
    let flawed = Fixtures.flight("F1", day: 1) { $0.approaches = [typed, untyped, uncounted] }
    let fine = Fixtures.flight("F2", day: 2) { $0.approaches = [typed] }

    let result = run([flawed, fine])

    #expect(rules(result) == ["approach_quantity_missing", "approach_type_missing"])
    #expect(result.findings.flatMap(\.recordIDs).allSatisfy { $0 == "F1" })
    let removal = result.findings.first { $0.rule == ConsistencyRule.approachTypeMissing.id }?
      .corrections.first
    #expect(removal?.changes.map(\.recordID) == ["AP2"])
    #expect(removal?.changes.map(\.field) == [.approachQuantity])
    #expect(removal?.changes.map(\.new) == [.integer(0)])
  }

  @Test
  func `offers day-shifted out and in times that fit the logged total`() throws {
    let flight = Fixtures.flight(
      "F1",
      day: 10,
      totalMinutes: 90,
      out: Fixtures.time(10, 23, 30),
      in: Fixtures.time(10, 1)
    )
    let result = run([flight])
    let order = try #require(result.findings.first { $0.rule == ConsistencyRule.timestampOrder.id })
    let candidates = try #require(result.analyses[order.id]?.dateErrorCandidates)

    #expect(candidates.map { [$0.outDayShift, $0.inDayShift] } == [[-1, 0], [0, 1]])
    #expect(candidates.allSatisfy { $0.minutes == 90 && !$0.swapsOutAndIn })
  }

  @Test
  func `names the day-offset error that explains an overlap and offers correcting it`() throws {
    let misdated = Fixtures.flight(
      "F1",
      day: 10,
      totalMinutes: 60,
      out: Fixtures.time(10, 10),
      in: Fixtures.time(11, 11)
    )
    let next = Fixtures.flight(
      "F2",
      day: 11,
      out: Fixtures.time(11, 9),
      in: Fixtures.time(11, 10),
      aircraft: Fixtures.cirrus
    )
    let unexplained = Fixtures.flight(
      "F3",
      day: 12,
      out: Fixtures.time(12, 10),
      in: Fixtures.time(12, 11)
    )
    let overlapping = Fixtures.flight(
      "F4",
      day: 12,
      out: Fixtures.time(12, 10, 30),
      in: Fixtures.time(12, 11, 30),
      aircraft: Fixtures.cirrus
    )
    let overlaps = run([misdated, next, unexplained, overlapping]).findings.filter {
      $0.rule == ConsistencyRule.flightOverlap.id
    }

    let explained = try #require(overlaps.first { $0.recordIDs == ["F1", "F2"] })
    let plain = try #require(overlaps.first { $0.recordIDs == ["F3", "F4"] })
    #expect(
      explained.message
        == "The earlier entry’s In time looks a day late (out to in is 25.0 hours); moving it a day earlier removes the overlap."
    )
    #expect(explained.corrections.map(\.title) == ["Move In a Day Earlier"])
    #expect(explained.corrections.first?.changes.map(\.recordID) == ["F1"])
    #expect(plain.message == "The flights’ out-to-in intervals overlap.")
    #expect(plain.corrections.isEmpty)
  }

  @Test
  func `accepts a safety pilot's time shorter than the out-to-in time`() throws {
    let owner = Person(id: "P-owner", name: "Owner")
    var settings = Fixtures.settings
    settings.pilot.ownerPersonID = owner.id
    try settings.fieldMapping.assign(.custom(.flightCrew, 2), to: .safetyPilot)
    let mapped = Fixtures.flight(
      "F1",
      day: 1,
      totalMinutes: 30,
      out: Fixtures.time(1, 10),
      in: Fixtures.time(1, 11)
    ) {
      $0.times.PIC = 20
      $0.crew.custom[2] = owner
    }
    let remarked = Fixtures.flight(
      "F2",
      day: 2,
      totalMinutes: 30,
      out: Fixtures.time(2, 10),
      in: Fixtures.time(2, 11)
    ) {
      $0.times.PIC = 20
      $0.remarks = "Acted as Safety Pilot for the second half"
    }
    let overstated = Fixtures.flight("F3", day: 3, totalMinutes: 30) {
      $0.times.PIC = 40
      $0.remarks = "Acted as safety pilot"
    }
    let underTheHood = Fixtures.flight(
      "F4",
      day: 4,
      totalMinutes: 30,
      out: Fixtures.time(4, 10),
      in: Fixtures.time(4, 11)
    ) { $0.remarks = "Safety pilot: J. Doe" }
    let otherSafetyPilot = Fixtures.flight(
      "F5",
      day: 5,
      totalMinutes: 30,
      out: Fixtures.time(5, 10),
      in: Fixtures.time(5, 11)
    ) {
      $0.remarks = "Acted as safety pilot"
      $0.crew.custom[2] = Person(id: "P-other", name: "Other")
    }

    let result = run(
      [mapped, remarked, overstated, underTheHood, otherSafetyPilot],
      settings: settings
    )

    #expect(
      Set(result.findings.map { "\($0.rule.rawValue) \($0.recordIDs[0])" }) == [
        "time_subset F3", "block_duration F4", "block_duration F5"
      ]
    )
  }

  @Test
  func `offers the out-to-in time and the dates that fit total time as corrections`() throws {
    let flight = Fixtures.flight(
      "F1",
      day: 1,
      totalMinutes: 60,
      out: Fixtures.time(1, 10),
      in: Fixtures.time(2, 11)
    )

    var longRange = Fixtures.settings
    longRange.aircraft["N12345"] = AircraftSettings(maximumFlightTime: 30 * 60)

    let finding = try #require(run([flight]).findings.first)
    let withinRange = try #require(run([flight], settings: longRange).findings.first)

    #expect(finding.corrections.map(\.title) == ["Move In a Day Earlier", "Move Out a Day Later"])
    #expect(withinRange.corrections.map(\.title) == finding.corrections.map(\.title))
    #expect(
      finding.corrections.first?.changes.map(\.new) == [.date(Fixtures.time(1, 11))]
    )

    let long = Fixtures.flight(
      "F2",
      day: 1,
      totalMinutes: 60,
      out: Fixtures.time(1, 10),
      in: Fixtures.time(1, 11, 30)
    )
    let elapsed = try #require(run([long]).findings.first)
    #expect(elapsed.corrections.map(\.title) == ["Use the Out-to-In Time"])
  }

  @Test
  func `offers setting the times logged for the whole flight along with total time`() throws {
    let flight = Fixtures.flight(
      "F1",
      day: 1,
      totalMinutes: 60,
      out: Fixtures.time(1, 10),
      in: Fixtures.time(1, 11, 30)
    ) {
      $0.times.crossCountry = 58
      $0.times.night = 60
      $0.times.dualReceived = 30
    }

    let option = try #require(run([flight]).findings.first?.corrections.first)

    #expect(option.changes.map(\.field) == [.flightTotalTime])
    #expect(
      option.optionalEdits.map(\.title) == ["Also Set PIC to 1.5", "Also Set Cross-Country to 1.5"]
    )
    #expect(option.optionalEdits.map(\.isOnByDefault) == [true, true])
    #expect(option.optionalEdits.flatMap(\.changes).map(\.new) == [.integer(90), .integer(90)])
  }

  @Test
  func `offers no role edits that would leave the roles overbooking the new total`() throws {
    let flight = Fixtures.flight(
      "F1",
      day: 1,
      totalMinutes: 60,
      out: Fixtures.time(1, 10),
      in: Fixtures.time(1, 12)
    ) {
      $0.times.SIC = 60
      $0.times.crossCountry = 60
      $0.times.actualInstrument = 60
      $0.times.simulatedInstrument = 60
    }

    let options = run([flight]).findings.flatMap(\.corrections)
      .filter { $0.title == "Use the Out-to-In Time" }

    #expect(!options.isEmpty)
    #expect(
      options.allSatisfy { $0.optionalEdits.map(\.title) == ["Also Set Cross-Country to 2.0"] }
    )
  }

  @Test
  func `sets total time to the out-to-in time first when the roles match it and total doesn't`()
    throws
  {
    let understated = Fixtures.flight(
      "F1",
      day: 1,
      totalMinutes: 60,
      out: Fixtures.time(1, 10),
      in: Fixtures.time(1, 11, 30)
    ) { $0.times.PIC = 90 }
    let overstated = Fixtures.flight(
      "F2",
      day: 2,
      totalMinutes: 90,
      out: Fixtures.time(2, 10),
      in: Fixtures.time(2, 11)
    ) { $0.times.PIC = 60 }
    let misdated = Fixtures.flight(
      "F3",
      day: 3,
      totalMinutes: 60,
      out: Fixtures.time(3, 10),
      in: Fixtures.time(4, 11)
    ) { $0.times.PIC = 90 }

    let result = run([understated, overstated, misdated])
    func titles(_ rule: ConsistencyRule, _ id: RecordID) -> [String]? {
      result.findings.first { $0.rule == rule.id && $0.recordIDs == [id] }?.corrections
        .map(\.title)
    }

    #expect(titles(.timeSubset, "F1") == ["Use the Out-to-In Time", "Limit PIC to Total Time"])
    #expect(titles(.seatTime, "F2") == ["Use the Out-to-In Time"])
    #expect(titles(.timeSubset, "F3") == ["Limit PIC to Total Time"])
    let movesOutOrIn = result.findings.flatMap(\.corrections).flatMap(\.everyChange).filter {
      [.flightActualDepartureTime, .flightActualArrivalTime].contains($0.field)
    }
    #expect(
      movesOutOrIn.allSatisfy { change in
        guard let old = change.old.date, let new = change.new.date else { return false }
        return old.distance(to: new).truncatingRemainder(dividingBy: 86_400) == 0
      }
    )
  }

  @Test
  func `uses the aircraft's own flight-time limit in place of the default`() {
    var settings = Fixtures.settings
    settings.aircraft["N12345"] = AircraftSettings(maximumFlightTime: 120)
    let skyhawk = Fixtures.flight("F1", day: 1, totalMinutes: 150)
    let cirrus = Fixtures.flight("F2", day: 2, totalMinutes: 150, aircraft: Fixtures.cirrus)

    let result = run([skyhawk, cirrus], settings: settings)

    #expect(result.findings.map(\.recordIDs) == [["F1"]])
    #expect((result.findings.first?.facts as? ImplausibleDurationFacts)?.thresholdMinutes == 120)
  }

  @Test
  func `does not call back-to-back flights overlapping`() {
    let first = Fixtures.flight("F1", day: 1, out: Fixtures.time(1, 10), in: Fixtures.time(1, 11))
    let second = Fixtures.flight(
      "F2",
      day: 1,
      out: Fixtures.time(1, 11),
      in: Fixtures.time(1, 12),
      aircraft: Fixtures.cirrus
    )

    #expect(rules(run([first, second])).isEmpty)
  }

  @Test
  func `flags a negative custom or built-in count, titled as the logbook titles it`() {
    var logbook = Fixtures.logbook([
      Fixtures.flight("F1", day: 1) { $0[field: Fixtures.nightFullStops] = .integer(-1) },
      Fixtures.flight("F2", day: 2) { $0[field: .flightFullStops] = .integer(-1) }
    ])
    logbook.customFields = [CustomFieldDefinition(key: Fixtures.nightFullStops, title: "Night FS")]

    let findings = ConsistencyAudit(settings: Fixtures.settings, options: .init()).run(on: logbook)
      .findings.filter { $0.rule == ConsistencyRule.negativeValue.id }

    #expect(findings.map(\.message) == ["Night FS is negative.", "Full Stops is negative."])
  }
}

@Suite
struct `Duplicate and reference detection` {
  private typealias Fixtures = ConsistencyFixtures

  private func findings(_ flights: [Flight], logbook: Logbook? = nil) -> [Finding] {
    let logbook = logbook ?? Fixtures.logbook(flights)
    return ConsistencyAudit(settings: Fixtures.settings).run(on: logbook).findings
  }

  @Test
  func `calls identical entries exact duplicates and notes protected ones`() throws {
    let first = Fixtures.flight("F1", day: 1)
    var second = Fixtures.flight("F2", day: 1)
    second.isSigned = true

    let finding = try #require(findings([first, second]).first)
    #expect(finding.rule == ConsistencyRule.duplicateExact.id)
    #expect(finding.severity == .questionable)
    #expect((finding.facts as? DuplicateFlightFacts)?.isLockedOrSigned == true)
  }

  @Test
  func `treats entries with nearby out times as duplicate candidates`() {
    let first = Fixtures.flight("F1", day: 1, out: Fixtures.time(1, 10), in: Fixtures.time(1, 11))
    let near = Fixtures.flight(
      "F2",
      day: 1,
      out: Fixtures.time(1, 10, 4),
      in: Fixtures.time(1, 11, 4)
    )
    let far = Fixtures.flight(
      "F3",
      day: 1,
      out: Fixtures.time(1, 14),
      in: Fixtures.time(1, 15)
    )

    let duplicates = findings([first, near, far]).filter {
      $0.rule == ConsistencyRule.duplicateCandidate.id
    }
    #expect(duplicates.map(\.recordIDs) == [["F1", "F2"]])
  }

  @Test
  func `tells untimed entries apart by lesson number and remarks`() {
    func untimed(_ id: RecordID, _ remarks: String) -> Flight {
      Fixtures.flight(id, day: 1) { $0.remarks = remarks }
    }
    let lessons = [untimed("F1", "FSTD lesson 4 holds"), untimed("F2", "FSTD lesson 5 holds")]
    let different = [
      untimed("F3", "pattern work at the home airport with three full stops"),
      untimed("F4", "pattern work at home airport, three full-stop landings")
    ]
    let similar = [untimed("F5", "Checkout flight"), untimed("F6", "checkout  flight.")]
    let candidate = [ConsistencyRule.duplicateCandidate.id]

    #expect(findings(lessons).isEmpty)
    #expect(findings(different).isEmpty)
    #expect(findings(similar).map(\.rule) == candidate)
    #expect(findings(untimedByTotal(60, 64)).map(\.rule) == candidate)
    #expect(findings(untimedByTotal(60, 90)).isEmpty)
  }

  private func untimedByTotal(_ first: UInt, _ second: UInt) -> [Flight] {
    [("F7", first), ("F8", second)].map { id, minutes in
      Fixtures.flight(RecordID(rawValue: id), day: 1, totalMinutes: minutes)
    }
  }

  @Test
  func `does not pair entries in different aircraft or between different places`() {
    let first = Fixtures.flight("F1", day: 1)
    let otherAircraft = Fixtures.flight("F2", day: 1, aircraft: Fixtures.cirrus)
    let otherPlace = Fixtures.flight("F3", day: 1, to: Fixtures.sanCarlos)

    #expect(findings([first, otherAircraft, otherPlace]).isEmpty)
  }

  @Test
  func `reports aircraft registrations shared by several records`() throws {
    let copy = Aircraft(id: "A-copy", registration: " n12345 ", type: Fixtures.skyhawk.type)
    var logbook = Fixtures.logbook([])
    logbook.aircraft.append(copy)

    let finding = try #require(findings([], logbook: logbook).first)
    #expect(finding.rule == ConsistencyRule.duplicateReference.id)
    #expect(finding.recordIDs == ["A-N12345", "A-copy"])
    #expect((finding.facts as? DuplicateReferenceFacts)?.identifier == "N12345")
  }
}

@Suite
struct `Custom rules` {
  private typealias Fixtures = ConsistencyFixtures

  private func rules(_ customRules: [CustomRule], _ flights: [Flight]) -> [String] {
    var settings = Fixtures.settings
    settings.rules.customRules = customRules
    return ConsistencyAudit(settings: settings).run(on: Fixtures.logbook(flights)).findings
      .map { "\($0.rule.rawValue) \($0.recordIDs[0].rawValue)" }
  }

  @Test
  func `evaluate subset, non-negative and requires rules`() {
    let atp = LogTenFieldKey.custom(.flightTime, 2)
    let note = LogTenFieldKey.custom(.flightNote, 1)
    let landings = LogTenFieldKey.custom(.flightLanding, 1)
    let customRules = [
      CustomRule(
        id: RuleID(rawValue: "atp_xc"),
        kind: .subset,
        field: atp,
        other: .flightCrossCountry
      ),
      CustomRule(
        id: RuleID(rawValue: "landings"),
        kind: .nonnegative,
        field: landings,
        severity: .discrepancy
      ),
      CustomRule(
        id: RuleID(rawValue: "checkride_pic"),
        kind: .requires,
        field: note,
        other: .flightPIC
      )
    ]
    let flights = [
      Fixtures.flight("F1", day: 1) {
        $0[field: atp] = .integer(50)
        $0.times.crossCountry = 40
      },
      Fixtures.flight("F2", day: 2) { $0[field: landings] = .integer(-1) },
      Fixtures.flight("F3", day: 3) {
        $0[field: note] = .text("Checkride")
        $0.times.PIC = 0
        $0.times.dualReceived = 60
      },
      Fixtures.flight("F4", day: 4) {
        $0[field: note] = .text("Checkride")
        $0.times.PIC = 60
      }
    ]

    #expect(
      rules(customRules, flights) == [
        "custom.atp_xc F1", "custom.checkride_pic F3", "custom.landings F2", "negative_value F2"
      ]
    )
  }
}

@Suite
struct `Text similarity` {
  @Test
  func `scores shared text, ignoring characters too common in long text to anchor a match`() {
    #expect(
      TextSimilarity.ratio(
        "pattern work at the home airport with three full stops",
        "pattern work at home airport, three full-stop landings"
      ) == 0.8148148148148148
    )
    let practice = String(repeating: "touch and go practice ", count: 12).trimmingCharacters(
      in: .whitespaces
    )
    let practise = practice.replacing("practice", with: "practise")
    #expect(TextSimilarity.ratio(practice, practise) == 0.07224334600760456)
  }
}
