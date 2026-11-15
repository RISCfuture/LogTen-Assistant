import Foundation
public import LogbookModel
public import References
import Tracks

/// The navigation rules. Raw values are the rule identifiers findings carry.
public enum NavigationRule: String, CaseIterable, Codable, Sendable {
  /// The aircraft's track supports the approaches logged.
  case approachCorroboration = "telemetry_approach_corroboration"
  /// The aircraft's track supports an approach but differs from the logged detail.
  case approachDetail = "telemetry_approach_detail"
  /// The aircraft's track forms hold candidates in logged instrument context.
  case holdCandidates = "telemetry_hold_candidates"
  /// The evidence can't independently show all the approaches or holds logged.
  case navigationCoverage = "telemetry_navigation_coverage"

  /// The identifier findings of this rule carry.
  public var id: RuleID { RuleID(rawValue: rawValue) }
}

/// The findings of a navigation audit and what helps a reviewer decide them.
public struct NavigationAuditResult: Hashable, Sendable {
  /// The findings.
  public var findings: [Finding]
  /// The follow-up of each finding.
  public var followUps: [FindingID: AuditFollowUp]
}

/**
 Compares the approaches and holds an entry logs with what the aircraft's track shows.

 Approaches are named by matching the track to published procedures; holds are candidates from
 track geometry in logged instrument context. The track shows where the aircraft went, not
 whether it was in cloud, who flew it, or whether the maneuver was completed, so every finding
 is a candidate for review and none proposes a change. Entries flown as instruction are not
 compared.
 */
public struct NavigationAudit: Sendable {
  private typealias Item = (finding: Finding, followUp: AuditFollowUp)

  private let detector: ApproachDetector?
  private let holds: HoldDetector

  /**
   Creates an audit.

   - Parameters:
     - index: Airport positions; without them, and without a lookup, approaches aren't named.
     - lookup: The published approaches.
     - holdThresholds: What counts as a hold.
   */
  public init(
    index: AirportIndex? = nil,
    lookup: (any ApproachLookup)? = nil,
    holdThresholds: HoldDetector.Thresholds = .init()
  ) {
    if let index, let lookup {
      detector = ApproachDetector(index: index, lookup: lookup)
    } else {
      detector = nil
    }
    holds = HoldDetector(thresholds: holdThresholds)
  }

  private static func family(of type: ApproachType?) -> ApproachFamily? {
    let name = type?.rawValue.uppercased() ?? ""
    if name.contains("ILS") { return .ils }
    if ["LOC", "LDA", "IGS"].contains(where: name.contains) { return .localizer }
    if ["RNAV", "GPS", "LPV", "LNAV", "GLS"].contains(where: name.contains) { return .rnav }
    return nil
  }

  /// The runway number and designator, such as `09L`, from text like `RWY 9L`.
  private static func runway(_ text: String?) -> String? {
    let upper = text?.trimmingCharacters(in: .whitespaces).uppercased() ?? ""
    guard let match = upper.wholeMatch(of: /(?:RWY?\s*)?(0?[1-9]|[12][0-9]|3[0-6])([LRC]?)/) else {
      return nil
    }
    return String(match.1).leftPadded(to: 2) + match.2
  }

  /**
   Audits the entries that have external evidence.

   - Parameters:
     - flights: The logbook entries.
     - contexts: The evidence for each entry.
   */
  public func run(on flights: [Flight], contexts: [RecordID: EvidenceContext]) async
    -> NavigationAuditResult
  {
    var result = NavigationAuditResult(findings: [], followUps: [:])
    for flight in flights {
      guard let context = contexts[flight.id], !context.isInstruction else { continue }
      for item in await findings(for: flight, context) {
        result.findings.append(item.finding)
        result.followUps[item.finding.id] = item.followUp
      }
    }
    return result
  }

  private func findings(for flight: Flight, _ context: EvidenceContext) async -> [Item] {
    let positions = context.usablePositions
    let episodes = await detector?.episodes(in: context, positions: positions) ?? []
    let isInstrument =
      flight.times.actualInstrument > 0 || flight.times.simulatedInstrument > 0
      || flight.isSimulatorEntry
    let found = isInstrument ? holds.candidates(in: positions) : []
    let logged = flight.approaches.filter { $0.count >= 1 }
    var items = [Item]()
    if !episodes.isEmpty {
      items.append(approachItem(flight, context, episodes, logged))
    }
    if !found.isEmpty {
      items.append(holdItem(flight, context, found))
    }
    let hasLoggedHolds = flight.counts.holds > 0
    if !positions.isEmpty, !logged.isEmpty || hasLoggedHolds,
      episodes.isEmpty || (hasLoggedHolds && found.isEmpty)
    {
      items.append(coverageItem(flight, context, positions, episodes, found, logged))
    }
    return items
  }

  // MARK: Approaches

  /// Compares the detail of the one logged approach with the one episode; with more of either,
  /// no episode could be assigned to a particular approach.
  private func compare(_ logged: [Approach], _ episodes: [ApproachEpisode]) -> Comparison {
    var comparison = Comparison()
    guard logged.count == 1, episodes.count == 1, logged[0].count == 1 else { return comparison }
    let approach = logged[0]
    let episode = episodes[0]
    let details: [(ApproachDetail.Field, String?, String?)] = [
      (.type, Self.family(of: approach.type)?.rawValue, episode.family?.rawValue),
      (
        .airport, approach.place.map { $0.preferredIdentifier.uppercased() },
        episode.airport.uppercased()
      ),
      (.runway, Self.runway(approach.runway), episode.runway)
    ]
    for (field, loggedValue, observed) in details {
      guard let loggedValue, let observed else { continue }
      let detail = ApproachDetail(field: field, logged: loggedValue, observed: observed)
      if loggedValue == observed {
        comparison.agreements.append(detail)
      } else {
        comparison.contradictions.append(detail)
      }
    }
    return comparison
  }

  private func approachItem(
    _ flight: Flight,
    _ context: EvidenceContext,
    _ episodes: [ApproachEpisode],
    _ logged: [Approach]
  ) -> Item {
    let comparison = compare(logged, episodes)
    let rule: NavigationRule =
      comparison.contradictions.isEmpty ? .approachCorroboration : .approachDetail
    return item(
      flight,
      context,
      rule: rule,
      facts: ApproachFacts(
        provenance: context.provenance,
        observed: episodes,
        logged: logged.map(LoggedApproach.init),
        contradictions: comparison.contradictions,
        agreements: comparison.agreements
      ),
      events: episodes.map { TrackEvent(kind: .landing, time: $0.end) },
      notes: [
        String(
          localized:
            "Passing the published fixes of an approach shows where the aircraft flew; it does not establish IMC, execution, completion or pilot credit.",
          bundle: .module
        ),
        String(
          localized:
            "Approach detail comparison requires a unique logged approach and observed episode; unknown airport, runway or type remains unknown.",
          bundle: .module
        )
      ]
    )
  }

  // MARK: Holds

  private func holdItem(_ flight: Flight, _ context: EvidenceContext, _ found: [HoldCandidate])
    -> Item
  {
    item(
      flight,
      context,
      rule: .holdCandidates,
      facts: HoldCandidateFacts(
        provenance: context.provenance,
        observed: found,
        loggedHolds: flight.counts.holds,
        actualInstrumentMinutes: flight.times.actualInstrument,
        simulatedInstrumentMinutes: flight.times.simulatedInstrument
      ),
      events: found.map { TrackEvent(kind: .gap, time: $0.start) },
      notes: [
        String(
          localized:
            "Repeated reciprocal straight legs, spatial recurrence, altitude stability and continuous coverage support a racetrack candidate; they do not prove an instrument hold.",
          bundle: .module
        ),
        String(
          localized:
            "Logged instrument time supplies context, not proof that the maneuver occurred in IMC or qualified for credit.",
          bundle: .module
        ),
        String(
          localized:
            "Aircraft tracking can resemble maneuvering or loiter; no exact hold count or correction is inferred.",
          bundle: .module
        )
      ]
    )
  }

  // MARK: Coverage

  private func coverageItem(
    _ flight: Flight,
    _ context: EvidenceContext,
    _ positions: [TrackSample],
    _ episodes: [ApproachEpisode],
    _ found: [HoldCandidate],
    _ logged: [Approach]
  ) -> Item {
    item(
      flight,
      context,
      rule: .navigationCoverage,
      facts: NavigationCoverageFacts(
        provenance: context.provenance,
        sampleCount: positions.count,
        approachEpisodeCount: episodes.count,
        holdCandidateCount: found.count,
        loggedApproaches: logged.map(LoggedApproach.init),
        loggedHolds: flight.counts.holds
      ),
      events: [],
      notes: [
        String(
          localized:
            "Absent matches and track gaps do not establish that an approach or hold did not occur.",
          bundle: .module
        ),
        String(
          localized:
            "No IMC, hood use, pilot identity, completion or personal credit is inferred from navigation or aircraft movement.",
          bundle: .module
        )
      ]
    )
  }

  // MARK: Findings

  private func item(
    _ flight: Flight,
    _ context: EvidenceContext,
    rule: NavigationRule,
    facts: some FindingFacts,
    events: [TrackEvent],
    notes: [String]
  ) -> Item {
    (
      Finding(rule: rule.id, recordIDs: [flight.id], facts: facts),
      AuditFollowUp(notes: notes, events: events, sources: context.urls)
    )
  }

  private struct Comparison {
    var agreements = [ApproachDetail]()
    var contradictions = [ApproachDetail]()
  }
}

/// An approach the entry logs.
struct LoggedApproach: Hashable, Encodable, Sendable {
  /// The approach type.
  let type: String?

  /// The identifier of the airport.
  let airport: String?

  /// The runway.
  let runway: String?

  /// How many times the approach was flown.
  let quantity: Int

  init(_ approach: Approach) {
    type = approach.type?.rawValue
    airport = approach.place?.preferredIdentifier
    runway = approach.runway
    quantity = Int(approach.count)
  }
}

/// One detail of the logged approach compared with the one the track shows.
struct ApproachDetail: Hashable, Encodable, Sendable {
  /// The detail compared.
  let field: Field

  /// The logged value.
  let logged: String

  /// The value the track shows.
  let observed: String

  /// The details that can be compared.
  enum Field: String, Encodable, Sendable {
    case type
    case airport
    case runway
  }
}

/// The track supports the approaches logged, or an approach it supports differs from the logged
/// detail.
struct ApproachFacts: FindingFacts {
  /// Where the track came from.
  let provenance: TrackProvenance

  /// The approach episodes the track shows.
  let observed: [ApproachEpisode]

  /// The approaches the entry logs.
  let logged: [LoggedApproach]

  /// The details that differ between the logged approach and the observed one.
  let contradictions: [ApproachDetail]

  /// The details that agree.
  let agreements: [ApproachDetail]

  var message: String {
    String(
      localized:
        "Matched published approach fixes support approach candidates; verify logged detail and pilot credit.",
      bundle: .module
    )
  }
}

/// The track forms hold candidates in logged instrument context.
struct HoldCandidateFacts: FindingFacts {
  /// Where the track came from.
  let provenance: TrackProvenance

  /// The hold candidates the track shows.
  let observed: [HoldCandidate]

  /// The holds the entry logs.
  let loggedHolds: UInt

  /// The entry's actual instrument minutes.
  let actualInstrumentMinutes: UInt

  /// The entry's simulated instrument minutes.
  let simulatedInstrumentMinutes: UInt

  var message: String {
    String(
      localized:
        "Repeated reciprocal track legs form hold candidates in logged instrument context; confirm the procedure and pilot credit.",
      bundle: .module
    )
  }
}

/// The available evidence can't independently show all the approaches or holds logged.
struct NavigationCoverageFacts: FindingFacts {
  /// Where the track came from.
  let provenance: TrackProvenance

  /// How many positions the track has.
  let sampleCount: Int

  /// How many approach episodes the track shows.
  let approachEpisodeCount: Int

  /// How many hold candidates the track shows.
  let holdCandidateCount: Int

  /// The approaches the entry logs.
  let loggedApproaches: [LoggedApproach]

  /// The holds the entry logs.
  let loggedHolds: UInt

  var message: String {
    String(
      localized:
        "Available navigation evidence cannot independently corroborate all logged approaches or holds.",
      bundle: .module
    )
  }
}

extension String {
  /// The text with leading zeros so it is at least `width` characters long.
  fileprivate func leftPadded(to width: Int) -> String {
    String(repeating: "0", count: max(0, width - count)) + self
  }
}
