@testable import Audit
import AuditWorkflow
import FlightSources
import LogbookModel
import References
import Testing

@Suite
struct `Audit runner` {
  private let runner = AuditRunner()

  @Test
  func `files a FlySto time difference under recorded flight data with its change`() async throws {
    let inputs = AuditInputs(
      logbook: logbook([flight("A")]),
      settings: LogbookSettings(),
      flyStoRecords: [record()]
    )

    let run = try await runner.run(inputs)

    let finding = try #require(
      run.findings(in: .logbookConsistency).first { $0.rule == TelemetryRule.time.id }
    )
    #expect(ConsistencyCategory(rule: finding.rule) == .recordedFlightData)
    #expect(
      finding.corrections.flatMap(\.changes).map(\.field) == [
        .flightActualArrivalTime, .flightTotalTime
      ]
    )
    #expect(run.flyStoRecord(for: finding.recordIDs[0])?.id == "rec")
  }

  @Test
  func `keeps the corrections on a locked flight and says why they need a manual edit`()
    async throws
  {
    let inputs = AuditInputs(
      logbook: logbook([flight("A", isLocked: true)]),
      settings: LogbookSettings(),
      flyStoRecords: [record()]
    )

    let run = try await runner.run(inputs)

    let finding = try #require(
      run.findings(in: .logbookConsistency).first { $0.rule == TelemetryRule.time.id }
    )
    #expect(
      finding.corrections.flatMap(\.changes).map(\.field) == [
        .flightActualArrivalTime, .flightTotalTime
      ]
    )
    #expect(finding.correctionRestriction == .locked)
  }

  @Test
  func `matches a record by its clock times when its route disagrees`() async throws {
    let inputs = AuditInputs(
      logbook: logbook([flight("A")]),
      settings: LogbookSettings(),
      flyStoRecords: [record(from: "KPAO", to: "KHAF")]
    )

    let run = try await runner.run(inputs)

    #expect(run.flyStoMatches.map(\.basis) == [.twoUTCAnchors])
    #expect(run.findings(in: .logbookConsistency).map(\.rule).contains(TelemetryRule.time.id))
  }

  @Test
  func `keeps the route match when a clock-time match would claim the same entry`() async throws {
    let inputs = AuditInputs(
      logbook: logbook([flight("A")]),
      settings: LogbookSettings(),
      flyStoRecords: [record("by-route"), record("by-time", from: "KPAO", to: "KHAF")]
    )

    let run = try await runner.run(inputs)

    let matches = Dictionary(uniqueKeysWithValues: run.flyStoMatches.map { ($0.sourceID, $0) })
    #expect(matches["by-route"]?.flightID == "A")
    #expect(matches["by-time"]?.status != .matched)
  }

  @Test
  func `offers FlySto's times for an unmatched record when only an entry's times differ`()
    async throws
  {
    let late = record("late", delay: 4 * 3_600)
    let otherRoute = record("other", from: "KPAO", to: "KHAF", delay: 4 * 3_600)

    let unclaimed = try await runner.run(
      AuditInputs(
        logbook: logbook([flight("A")]),
        settings: LogbookSettings(),
        flyStoRecords: [late, otherRoute]
      )
    )
    let claimed = try await runner.run(
      AuditInputs(
        logbook: logbook([flight("A")]),
        settings: LogbookSettings(),
        flyStoRecords: [late, record("by-route")]
      )
    )

    let finding = try #require(
      unclaimed.findings.first { $0.rule == TelemetryRule.unmatchedEntry.id }
    )
    #expect(unclaimed.findings.filter { $0.rule == TelemetryRule.unmatchedEntry.id }.count == 1)
    #expect(finding.recordIDs == ["A"])
    #expect((finding.facts as? UnmatchedEntryFacts)?.recordID == "late")
    #expect(
      finding.corrections.flatMap(\.changes).map(\.field) == [
        .flightActualDepartureTime, .flightTakeoffTime, .flightLandingTime,
        .flightActualArrivalTime
      ]
    )
    #expect(claimed.findings.contains { $0.rule == TelemetryRule.unmatchedEntry.id } == false)
  }

  @Test
  func `drops the findings of disabled rules`() async throws {
    let overNight = flight("A", times: FlightTimes(total: 65, night: 90))
    var settings = LogbookSettings()

    let enabled = try await runner.run(
      AuditInputs(logbook: logbook([overNight]), settings: settings)
    )
    let rule = try #require(enabled.findings(in: .logbookConsistency).first?.rule)
    settings.rules.disabledRules = [rule]
    let disabled = try await runner.run(
      AuditInputs(logbook: logbook([overNight]), settings: settings)
    )

    #expect(!disabled.findings.map(\.rule).contains(rule))
  }

  @Test
  func `notes the audits that had no data to work from`() async throws {
    let run = try await runner.run(
      AuditInputs(logbook: logbook([flight("A")]), settings: LogbookSettings())
    )

    #expect(Set(run.notes.map(\.subject)) == [.flySto, .adsb, .airportData])
  }
}
