import Foundation
import LogbookModel
import Testing

@testable import Regulations

@Suite
struct `Currency report` {
  private let now = day(2025, 12, 28)

  private func report(_ flights: [Flight], types: [String]) -> CurrencyReport {
    CurrencyReport(
      flights: flights,
      settings: Scenario.defaultSettings(),
      types: types,
      now: now
    )
  }

  private func night(_ id: String, _ date: Date, in aircraft: Aircraft, count: UInt = 3) -> Flight {
    .fixture(id, date, in: aircraft) {
      $0.counts.nightTakeoffs = count
      $0.counts.nightLandings = count
      $0.counts.fullStops = count
      $0[field: Scenario.roleKeys[.nightFullStops]!] = .integer(Int(count))
    }
  }

  private func instrument(_ id: String, _ date: Date, approaches: Int, holds: UInt) -> Flight {
    .fixture(id, date) {
      $0.times.simulatedInstrument = 60
      $0.counts.holds = holds
      $0.approaches = (0..<approaches).map {
        Approach(id: RecordID(rawValue: "\(id)-\($0)"), type: .ILS)
      }
      $0.mark(.interceptingAndTracking)
    }
  }

  private func proficiencyCheck(_ id: String, _ date: Date) -> Flight {
    .fixture(id, date) {
      $0.isInstrumentProficiencyCheck = true
      $0.times.simulatedInstrument = 60
    }
  }

  @Test
  func `lasts through the 90th day after the landing that completes three`() throws {
    let flights = [
      Flight.fixture("one", day(2025, 12, 1)) {
        $0.counts.dayTakeoffs = 1
        $0.counts.dayLandings = 1
      },
      Flight.fixture("two", day(2025, 12, 13)) {
        $0.counts.dayTakeoffs = 2
        $0.counts.dayLandings = 2
      }
    ]
    let cessna = try #require(report(flights, types: ["C172"]).airplanes.first)
    #expect(cessna.day.through == "2026-03-01")
    #expect(cessna.night.through == nil)
    #expect(cessna.night.takeoffs == 3)
    #expect(cessna.night.landings == 3)
  }

  @Test
  func `counts a jet toward its class but not its class toward the jet`() throws {
    let airplanes = report(
      [.landings("jet", day(2025, 12, 1), in: .jet), .fixture("old", day(2025, 6, 1))],
      types: ["SF50", "C172"]
    )
    .airplanes
    #expect(airplanes.map(\.day.through) == ["2026-03-01", "2026-03-01"])

    let reversed = report(
      [.landings("cessna", day(2025, 12, 1)), .fixture("old", day(2025, 6, 1), in: .jet)],
      types: ["SF50", "C172"]
    )
    .airplanes
    #expect(reversed.map(\.day.through) == [nil, "2026-03-01"])
  }

  @Test
  func `needs tailwheel full stops by day and doesn't ask for tailwheels at night`() throws {
    let elsewhere = [
      night("night", day(2025, 12, 1), in: .cessna),
      Flight.landings("lap", day(2025, 12, 2), in: .tailwheel) { $0.counts.fullStops = 2 }
    ]
    let short = try #require(report(elsewhere, types: ["C140"]).airplanes.first)
    #expect(short.day.landings == 1)
    #expect(short.day.isFullStop)
    #expect(short.night.takeoffs == 0)
    #expect(short.night.landings == 1, "Paragraph (a) still applies at night")

    let complete = elsewhere + [.landings("more", day(2025, 12, 3), in: .tailwheel)]
    let current = try #require(report(complete, types: ["C140"]).airplanes.first)
    #expect(current.night.through == "2026-03-01")
  }

  @Test
  func `reports the instrument tasks missing and when only a check will do`() {
    let lapsed = [
      proficiencyCheck("ipc", day(2025, 4, 10)),
      instrument("recent", day(2025, 11, 1), approaches: 2, holds: 0)
    ]
    let short = report(lapsed, types: []).instrument
    #expect(short.status == .short)
    #expect(short.approaches == 4)
    #expect(short.needsHold)
    #expect(!short.needsTracking)
    #expect(short.restoreBy == "2026-04-30")

    #expect(
      report([proficiencyCheck("ipc", day(2024, 10, 10))], types: []).instrument.status
        == .proficiencyCheck
    )
    let current = report([proficiencyCheck("ipc", day(2025, 8, 10))], types: []).instrument
    #expect(current.status == .current)
    #expect(current.through == "2026-02-28")
    #expect(report([], types: []).instrument.status == .unknown)
  }

  @Test
  func `takes the earlier of the 12- and 24-month proficiency checks`() {
    let check = Flight.fixture("check", day(2025, 8, 10), in: .jet) { $0.mark(.proficiencyCheck) }
    let current = report([check], types: ["SF50"])
    #expect(current.needsProficiencyCheck)
    #expect(current.proficiencyCheckThrough == "2026-08-31")
    #expect(!report([.fixture("a", day(2025, 8, 10))], types: ["C172"]).needsProficiencyCheck)
  }

  @Test
  func `reports the last day of the flight review`() {
    let review = Flight.fixture("review", day(2025, 3, 3)) { $0.isFlightReview = true }
    #expect(report([review], types: []).flightReviewThrough == "2027-03-31")
    #expect(report([], types: []).flightReviewThrough == nil)
  }

  @Test
  func `picks the most flown types and ignores later entries`() {
    let flights: [Flight] = [
      .fixture("a", day(2025, 10, 1), in: .twin), .fixture("b", day(2025, 10, 2)),
      .fixture("c", day(2025, 10, 3)), .landings("scheduled", day(2026, 1, 2), in: .jet)
    ]
    #expect(report(flights, types: []).airplanes.map(\.name) == ["C172", "BE58"])
  }
}
