public import FlightSources
import Foundation
public import LogbookModel
public import Tracks

/// The rules that compare external sources and track segments with the logbook. Raw values are
/// the rule identifiers findings carry.
public enum TelemetryRule: String, CaseIterable, Codable, Sendable {
  /// An external source's time for an event differs from the logbook's.
  case time = "telemetry_time"
  /// An external source's count of takeoffs or landings differs from the logbook's.
  case count = "telemetry_count"
  /// Repeated records from the preferred source disagree, so no value can be chosen.
  case sourceConflict = "telemetry_source_conflict"
  /// The logbook entry has no block times although the aircraft was seen flying.
  case missingTimes = "telemetry_missing_times"
  /// A FlySto flight matches no entry, but an entry in the same aircraft and route and on the
  /// same day has different times.
  case unmatchedEntry = "telemetry_unmatched_entry"
  /// Recorded aircraft activity that no logbook entry explains.
  case unmatchedTelemetry = "unmatched_telemetry"
  /// Recorded aircraft activity that several logbook entries could explain.
  case ambiguousCorrelation = "ambiguous_correlation"

  /// The identifier findings of this rule carry.
  public var id: RuleID { RuleID(rawValue: rawValue) }
}

/// A value that can be compared across sources.
public enum ObservedField: Hashable, Sendable {
  /// The time of an event.
  case time(FlyStoTimeKind)

  /// The number of events.
  case count(CountKind)

  /// A count of events.
  public enum CountKind: String, Codable, Sendable {
    /// Takeoffs.
    case takeoff
    /// Landings.
    case landing
    /// Landings that ended in a full stop.
    case fullStop = "full_stop"
  }
}

/// One source's view of an ``ObservedField`` of an entry.
public struct SourceObservation: Hashable, Sendable {
  /// The source.
  public var source: EvidenceSource
  /// The observed value: an ISO 8601 time or a count; `nil` if the source doesn't know.
  public var value: JSONValue?
  /// Whether the observation may be used. An unusable observation never wins.
  public var isUsable: Bool
  /// The highest count the source's evidence allows, when it can't tell a single figure; `nil`
  /// if ``value`` is exact.
  public var maximumCount: Int?
  /// Whether the source's own repeated records disagree. A conflicting observation from the
  /// preferred source blocks a fallback to a lower one.
  public var hasConflict: Bool
}

/// How the sources were weighed for one field of one entry.
public struct SourceChoice: Hashable, Sendable {
  /// The entry.
  public var flightID: RecordID
  /// The field.
  public var field: ObservedField
  /// The observations, in the order the sources were consulted.
  public var observations: [SourceObservation]
  /// The source whose value was compared with the logbook, if any source was usable.
  public var selected: EvidenceSource?
  /// Whether the selected value agrees with the logbook.
  public var agrees: Bool
}

/// The findings from weighing the sources, and how each field was decided.
public struct SourceComparisonResult: Hashable, Sendable {
  /// Differences between the sources and the logbook, with proposed changes where a time is
  /// to be corrected.
  public var findings: [Finding]
  /// Every field that was compared.
  public var choices: [SourceChoice]
}

/// Compares what external sources observed with what the logbook records, preferring FlySto
/// over ADS-B for each field separately.
///
/// FlySto parses the aircraft's own data logs, so its block-off, takeoff, landing and block-on
/// times and its counts win. ADS-B fills in takeoffs, landings and full stops where FlySto has
/// no usable value. It never supplies block times: a first or last position report isn't brakes
/// off or on. A usable FlySto value that disagrees with the logbook becomes a finding that
/// proposes the corrected time; one that agrees silences any ADS-B discrepancy.
public struct SourceComparison: Sendable {
  private static let secondsPerMinute = 60.0
  private static let roundingFactor = 100.0
  private static let timeFields: [FlyStoTimeKind] = [.out, .in, .takeoff, .landing]
  private static let countFields: [ObservedField.CountKind] = [.takeoff, .landing, .fullStop]

  private let tolerance: AuditTolerances

  /**
   Creates a comparison.

   - Parameter tolerances: How far ADS-B and FlySto times may differ from the logbook's.
   */
  public init(tolerances: AuditTolerances = .init()) {
    tolerance = tolerances
  }

  /// The first usable, known value in priority order; a conflict in a higher-priority source
  /// blocks a fallback.
  private static func select(from observations: [SourceObservation]) -> SourceObservation? {
    for source in EvidenceSource.allCases {
      for observation in observations where observation.source == source {
        if observation.hasConflict { return observation }
        if observation.isUsable && observation.value != nil { return observation }
      }
    }
    return nil
  }

  private static func iso(_ date: Date) -> String {
    date.formatted(.iso8601)
  }

  private static func parse(_ text: String) -> Date? {
    try? Date(text, strategy: .iso8601)
  }

  private static func rounded(_ value: Double) -> Double {
    (value * roundingFactor).rounded() / roundingFactor
  }

  /**
   Weighs the sources for every entry.

   - Parameters:
     - flights: The logbook entries.
     - records: The FlySto records.
     - matches: How the records were matched to entries (see ``EvidenceMatcher``).
     - segments: Track segments.
     - segmentMatches: How the segments were matched (see ``SegmentCorrelator``).
     - instructional: The entries where the owner instructs or another person is the student
       (see ``InstructionPolicy/instructionalFlightIDs(in:owner:)``). Fewer logged takeoffs or
       landings than observed aren't reported on these or on any entry with dual given, because
       a landing counts only for the person manipulating the controls (14 CFR 61.57(a)).
   */
  public func compare(
    flights: [Flight],
    records: [FlyStoRecord],
    matches: [EvidenceMatch],
    segments: [TrackSegment],
    segmentMatches: [SegmentMatch],
    instructional: Set<RecordID> = []
  ) -> SourceComparisonResult {
    let recordsByID = Dictionary(records.filter(\.isFlight).map { ($0.id, $0) }) { first, _ in first
    }
    let preferred = Dictionary(
      matches.filter { $0.status == .matched }.compactMap { match in
        match.flightID.flatMap { id in recordsByID[match.sourceID].map { (id, ($0, match)) } }
      }
    ) { first, _ in first }
    let segmentsByID = Dictionary(segments.map { ($0.id, $0) }) { first, _ in first }
    var segmentsByFlight = [RecordID: [TrackSegment]]()
    for match in segmentMatches where match.flightIDs.count == 1 {
      if let segment = segmentsByID[match.segmentID] {
        segmentsByFlight[match.flightIDs[0], default: []].append(segment)
      }
    }

    var findings = [Finding]()
    var choices = [SourceChoice]()
    for flight in flights {
      let subject = Subject(
        flight: flight,
        record: preferred[flight.id]?.0,
        match: preferred[flight.id]?.1,
        segments: segmentsByFlight[flight.id] ?? [],
        isInstructing: flight.times.dualGiven > 0 || instructional.contains(flight.id)
      )
      guard subject.record != nil || !subject.segments.isEmpty else { continue }
      let outcome = compare(subject)
      findings += outcome.findings
      choices += outcome.choices
    }
    return SourceComparisonResult(findings: findings, choices: choices)
  }

  private func compare(_ subject: Subject) -> (findings: [Finding], choices: [SourceChoice]) {
    var findings = [Finding]()
    var choices = [SourceChoice]()
    var knownBlockTimes = [FlyStoTimeKind: Date]()

    let fields: [ObservedField] =
      Self.timeFields.map(ObservedField.time) + Self.countFields.map(ObservedField.count)
    for field in fields {
      let observations = self.observations(of: field, in: subject)
      guard !observations.isEmpty else { continue }
      let selected = Self.select(from: observations)
      var choice = SourceChoice(
        flightID: subject.flight.id,
        field: field,
        observations: observations,
        selected: selected?.source,
        agrees: false
      )
      if let selected, selected.hasConflict, let record = subject.record {
        findings.append(conflictFinding(field, subject: subject, record: record))
      } else if let selected {
        let outcome = finding(for: field, selected: selected, subject: subject)
        if case .time(let kind) = field, selected.source == .flySto,
          let text = selected.value?.stringValue, let date = Self.parse(text),
          kind == .out || kind == .in
        {
          knownBlockTimes[kind] = date
        }
        choice.agrees = outcome.agrees
        findings += outcome.finding.map { [$0] } ?? []
      }
      choices.append(choice)
    }
    findings += missingTimesFinding(subject, knownBlockTimes: knownBlockTimes).map { [$0] } ?? []
    return (findings, choices)
  }

  private func observations(of field: ObservedField, in subject: Subject) -> [SourceObservation] {
    var result = [SourceObservation]()
    if let record = subject.record, let observation = flyStoObservation(field, record: record) {
      result.append(observation)
    }
    if !subject.segments.isEmpty, let observation = trackObservation(field, subject: subject) {
      result.append(observation)
    }
    return result
  }

  private func flyStoObservation(_ field: ObservedField, record: FlyStoRecord) -> SourceObservation?
  {
    switch field {
      case .time(let kind):
        return SourceObservation(
          source: .flySto,
          value: record.times[kind].map { .string(Self.iso($0)) },
          isUsable: record.timeIssues.isEmpty,
          hasConflict: record.conflicts.contains(.time(kind))
        )
      case .count(let kind):
        guard let countKind = FlyStoCountKind(rawValue: kind.rawValue) else { return nil }
        let observed = observedCount(kind, in: record)
        let timeKind = FlyStoTimeKind(rawValue: kind.rawValue)!
        // Zero events with a missing boundary may reflect an incomplete recording.
        let isIncomplete = observed?.upperBound == 0 && record.times[timeKind] == nil
        return SourceObservation(
          source: .flySto,
          value: observed.map { .integer(Int($0.lowerBound)) },
          isUsable: !isIncomplete,
          maximumCount: observed.flatMap { $0.isSingle ? nil : Int($0.upperBound) },
          hasConflict: record.conflicts.contains(.count(countKind))
        )
    }
  }

  private func observedCount(_ kind: ObservedField.CountKind, in record: FlyStoRecord)
    -> ClosedRange<UInt>?
  {
    switch kind {
      case .takeoff: record.observedTakeoffs
      case .landing: record.observedLandings
      case .fullStop: nil
    }
  }

  private func trackObservation(_ field: ObservedField, subject: Subject) -> SourceObservation? {
    let source = EvidenceSource(trackSourceName: subject.segments[0].source)
    let events = subject.events
    switch field {
      case .time(.takeoff):
        return events.first { $0.kind == .takeoff }.map {
          observation(source, .string(Self.iso($0.time)))
        }
      case .time(.landing):
        return events.last { $0.kind == .landing }.map {
          observation(source, .string(Self.iso($0.time)))
        }
      case .time:
        return nil  // A track never shows brakes off or on.
      case .count(let kind):
        let eventKind = TrackEvent.Kind(rawValue: kind.rawValue)!
        return observation(source, .integer(events.filter { $0.kind == eventKind }.count))
    }
  }

  private func observation(_ source: EvidenceSource, _ value: JSONValue) -> SourceObservation {
    SourceObservation(
      source: source,
      value: value,
      isUsable: true,
      maximumCount: nil,
      hasConflict: false
    )
  }

  private func finding(
    for field: ObservedField,
    selected: SourceObservation,
    subject: Subject
  ) -> (finding: Finding?, agrees: Bool) {
    switch field {
      case .time(let kind): timeFinding(kind, selected: selected, subject: subject)
      case .count(let kind): countFinding(kind, selected: selected, subject: subject)
    }
  }

  private func timeFinding(
    _ kind: FlyStoTimeKind,
    selected: SourceObservation,
    subject: Subject
  ) -> (finding: Finding?, agrees: Bool) {
    guard let text = selected.value?.stringValue, let observed = Self.parse(text) else {
      return (nil, false)
    }
    let flight = subject.flight
    let logged = flight.loggedTime(kind)
    let isBlockTime = kind == .out || kind == .in
    let isFlySto = selected.source == .flySto
    // A takeoff or landing time is only compared, never added.
    if logged == nil && !isBlockTime { return (nil, false) }
    let deltaMinutes = logged.map { observed.timeIntervalSince($0) / Self.secondsPerMinute }
    let allowed = Double(
      isFlySto ? tolerance.flyStoTimeToleranceMinutes : tolerance.timeToleranceMinutes
    )
    if let deltaMinutes, abs(deltaMinutes) <= allowed { return (nil, true) }

    let facts = TimeDifferenceFacts(
      event: kind,
      logged: logged,
      observed: observed,
      deltaMinutes: deltaMinutes.map(Self.rounded),
      origin: origin(of: selected, subject: subject)
    )
    guard isFlySto else {
      return (Finding(rule: TelemetryRule.time.id, recordIDs: [flight.id], facts: facts), false)
    }
    let change = FieldChange(
      flightKey: flight.flightKey,
      recordID: flight.id,
      field: kind.fieldKey,
      old: logged.map(FieldValue.date) ?? .null,
      new: .date(observed.nearestMinute)
    )
    return (
      Finding(
        rule: TelemetryRule.time.id,
        recordIDs: [flight.id],
        facts: facts,
        severity: .questionable,
        corrections: [timeCorrection(change, of: kind, to: observed, subject: subject)]
      ), false
    )
  }

  /// The option that sets an event time to FlySto's. Correcting block-out or block-in also
  /// sets total time to the new out-to-in time when that differs from the logged total.
  private func timeCorrection(
    _ change: FieldChange,
    of kind: FlyStoTimeKind,
    to observed: Date,
    subject: Subject
  ) -> CorrectionOption {
    let title = String(localized: "Use FlySto’s Time", bundle: .module)
    guard let block = correctedBlock(of: kind, to: observed, subject: subject) else {
      return CorrectionOption(title: title, changes: [change])
    }
    return AuditedFlight(subject.flight)
      .settingTotalTime(to: block.minutes, tolerance: tolerance.timeToleranceMinutes)
      .option(title: title, detail: block.detail, preceding: [change])
  }

  /**
   The out-to-in time once block-out or block-in is corrected to a time, if that is plausible
   and differs from a logged total time by more than the tolerance.

   The other end is the logged time, so the option makes out to in agree with total time on its
   own. When FlySto's time for the other end also differs from the logged one, that finding's
   correction moves it as well, so the other end is FlySto's time and both findings propose the
   same total time.
   */
  private func correctedBlock(
    of kind: FlyStoTimeKind,
    to observed: Date,
    subject: Subject
  ) -> CorrectedBlock? {
    guard kind == .out || kind == .in else { return nil }
    let other: FlyStoTimeKind = kind == .out ? .in : .out
    let flyStoOther = discrepantFlyStoTime(other, subject: subject)
    guard let otherEnd = flyStoOther ?? subject.flight.loggedTime(other) else { return nil }
    let (start, end) =
      kind == .out ? (observed.nearestMinute, otherEnd) : (otherEnd, observed.nearestMinute)
    let minutes = Int((end.timeIntervalSince(start) / Self.secondsPerMinute).rounded())
    let total = Int(subject.flight.times.total)
    guard total > 0, (1...Int(tolerance.maximumFlightMinutes)).contains(minutes),
      abs(minutes - total) > Int(tolerance.timeToleranceMinutes)
    else { return nil }
    return CorrectedBlock(minutes: minutes, otherEnd: flyStoOther == nil ? nil : other)
  }

  /// FlySto's time for a block event, when FlySto is the selected source and its time differs
  /// from the logged one by more than the tolerance, or the logbook has none.
  private func discrepantFlyStoTime(_ kind: FlyStoTimeKind, subject: Subject) -> Date? {
    guard let selected = Self.select(from: observations(of: .time(kind), in: subject)),
      selected.source == .flySto, !selected.hasConflict,
      let date = selected.value?.stringValue.flatMap(Self.parse)
    else { return nil }
    if let logged = subject.flight.loggedTime(kind),
      abs(date.timeIntervalSince(logged)) / Self.secondsPerMinute
        <= Double(tolerance.flyStoTimeToleranceMinutes)
    {
      return nil
    }
    return date.nearestMinute
  }

  private func countFinding(
    _ kind: ObservedField.CountKind,
    selected: SourceObservation,
    subject: Subject
  ) -> (finding: Finding?, agrees: Bool) {
    guard case .integer(let observed)? = selected.value else { return (nil, false) }
    let flight = subject.flight
    let logged: Int
    switch kind {
      case .takeoff: logged = Int(flight.counts.takeoffs)
      case .landing: logged = Int(flight.counts.landings)
      case .fullStop: logged = Int(flight.counts.fullStops)
    }
    let maximum = selected.maximumCount ?? observed
    if (observed...maximum).contains(logged) { return (nil, true) }
    if logged < observed && subject.isInstructing { return (nil, true) }

    let isFlySto = selected.source == .flySto
    return (
      Finding(
        rule: TelemetryRule.count.id,
        recordIDs: [flight.id],
        facts: CountDifferenceFacts(
          event: kind,
          logged: logged,
          observed: observed,
          observedMaximum: maximum == observed ? nil : maximum,
          isIncomplete: !isFlySto
            && subject.segments.contains { $0.isIncompleteAtStart || $0.isIncompleteAtEnd },
          origin: origin(of: selected, subject: subject)
        ),
        severity: isFlySto ? .questionable : .suggestion
      ),
      false
    )
  }

  private func conflictFinding(_ field: ObservedField, subject: Subject, record: FlyStoRecord)
    -> Finding
  {
    let rows = record.rows.map(\.reference)
    let facts: any FindingFacts =
      switch field {
        case .time(let kind):
          TimeConflictFacts(
            event: kind,
            recordID: record.id,
            rows: rows,
            values: record.rows.map { $0.times[kind] }
          )
        case .count(let kind):
          CountConflictFacts(
            event: kind,
            recordID: record.id,
            rows: rows,
            values: record.rows.map { row in
              FlyStoCountKind(rawValue: kind.rawValue).flatMap { row.counts[$0] }
            }
          )
      }
    return Finding(
      rule: TelemetryRule.sourceConflict.id,
      recordIDs: [subject.flight.id],
      facts: facts,
      severity: .questionable
    )
  }

  private func missingTimesFinding(_ subject: Subject, knownBlockTimes: [FlyStoTimeKind: Date])
    -> Finding?
  {
    let events = subject.events
    guard let takeoff = events.first(where: { $0.kind == .takeoff }),
      let landing = events.last(where: { $0.kind == .landing })
    else { return nil }
    let flight = subject.flight
    let missing = [FlyStoTimeKind.out, .in].filter { flight.loggedTime($0) == nil }
    guard !missing.isEmpty else { return nil }
    if !knownBlockTimes.isEmpty, missing.allSatisfy({ knownBlockTimes[$0] != nil }) { return nil }
    return Finding(
      rule: TelemetryRule.missingTimes.id,
      recordIDs: [flight.id],
      facts: MissingTimesFacts(
        missing: missing,
        source: EvidenceSource(trackSourceName: subject.segments[0].source),
        takeoff: takeoff.time,
        landing: landing.time,
        segmentIDs: subject.segments.map(\.id),
        preferredKnownOut: knownBlockTimes[.out],
        preferredKnownIn: knownBlockTimes[.in]
      )
    )
  }

  /// Where the compared value came from.
  private func origin(of selected: SourceObservation, subject: Subject) -> ObservationOrigin {
    ObservationOrigin(
      source: selected.source,
      segmentIDs: subject.segments.map(\.id),
      flySto: selected.source == .flySto ? subject.record.map { flyStoOrigin($0, subject) } : nil
    )
  }

  private func flyStoOrigin(_ record: FlyStoRecord, _ subject: Subject) -> FlyStoOrigin {
    FlyStoOrigin(
      recordID: record.id,
      rows: record.rows.map(\.reference),
      precisionSeconds: record.precision,
      match: subject.match?.selected
    )
  }

  private struct Subject {
    var flight: Flight
    var record: FlyStoRecord?
    var match: EvidenceMatch?
    var segments: [TrackSegment]
    var isInstructing = false

    var events: [TrackEvent] { segments.flatMap(\.events).sorted { $0.time < $1.time } }
  }
}

extension FlyStoRow {
  fileprivate var reference: FlyStoRowReference { FlyStoRowReference(file: file, line: number) }
}

extension ClosedRange<UInt> {
  fileprivate var isSingle: Bool { lowerBound == upperBound }
}

/// Where a compared value came from.
struct ObservationOrigin: Hashable, Encodable, Sendable {
  /// The source of the value.
  let source: EvidenceSource

  /// The track segments assigned to the entry.
  let segmentIDs: [String]

  /// The FlySto record the value comes from, when the source is FlySto.
  let flySto: FlyStoOrigin?
}

/// The FlySto record a value comes from and how it was matched to the entry.
struct FlyStoOrigin: Hashable, Encodable, Sendable {
  /// The identifier of the FlySto record.
  let recordID: String

  /// The export rows or API paths the record was read from.
  let rows: [FlyStoRowReference]

  /// How precisely FlySto reports times, in seconds.
  let precisionSeconds: Double

  /// How well the entry matched the record.
  let match: EvidenceMatch.Candidate?
}

/// A row of a FlySto export, or the API path a record came from.
struct FlyStoRowReference: Hashable, Encodable, Sendable {
  /// The export file path or API path.
  let file: String

  /// The one-based line in the export; `nil` for the API.
  let line: Int?
}

/// A source's time for an event differs from the logbook's.
struct TimeDifferenceFacts: FindingFacts {
  /// The event.
  let event: FlyStoTimeKind

  /// The logged time, if the entry has one.
  let logged: Date?

  /// The time the source observed.
  let observed: Date

  /// How far the observed time is after the logged one, in minutes.
  let deltaMinutes: Double?

  /// Where the observed time came from.
  let origin: ObservationOrigin

  var message: String {
    guard origin.source == .flySto else {
      return String(
        localized: "Estimated \(event.rawValue) time differs from the logbook.",
        bundle: .module
      )
    }
    return String(localized: "FlySto observation differs from the logbook.", bundle: .module)
  }
}

/// A source's count of takeoffs, landings or full stops differs from the logbook's.
struct CountDifferenceFacts: FindingFacts {
  /// The kind of event counted.
  let event: ObservedField.CountKind

  /// The logged count.
  let logged: Int

  /// The count the source observed.
  let observed: Int

  /// The highest count the source allows, when it can't tell a single figure.
  let observedMaximum: Int?

  /// Whether the track begins or ends mid-flight, so events may be missing.
  let isIncomplete: Bool

  /// Where the observed count came from.
  let origin: ObservationOrigin

  var message: String {
    guard origin.source == .flySto else {
      return String(
        localized:
          "Observed \(event.rawValue) count differs from pilot logbook; attribution may explain it.",
        bundle: .module
      )
    }
    return String(localized: "FlySto observation differs from the logbook.", bundle: .module)
  }
}

/// Repeated FlySto records disagree about a time.
struct TimeConflictFacts: FindingFacts {
  /// The event.
  let event: FlyStoTimeKind

  /// The identifier of the FlySto record.
  let recordID: String

  /// The rows that were consolidated.
  let rows: [FlyStoRowReference]

  /// The time each row reports.
  let values: [Date?]

  var message: String { sourceConflictMessage }
}

/// Repeated FlySto records disagree about a count.
struct CountConflictFacts: FindingFacts {
  /// The kind of event counted.
  let event: ObservedField.CountKind

  /// The identifier of the FlySto record.
  let recordID: String

  /// The rows that were consolidated.
  let rows: [FlyStoRowReference]

  /// The count each row reports.
  let values: [UInt?]

  var message: String { sourceConflictMessage }
}

private var sourceConflictMessage: String {
  String(
    localized: "Repeated FlySto records disagree; resolve the source before choosing a correction.",
    bundle: .module
  )
}

/// The logbook entry has no block times although the aircraft was seen flying.
struct MissingTimesFacts: FindingFacts {
  /// The block times the entry lacks.
  let missing: [FlyStoTimeKind]

  /// The track source.
  let source: EvidenceSource

  /// The first takeoff the track shows.
  let takeoff: Date

  /// The last landing the track shows.
  let landing: Date

  /// The track segments assigned to the entry.
  let segmentIDs: [String]

  /// The preferred source's block-out, if it has one.
  let preferredKnownOut: Date?

  /// The preferred source's block-in, if it has one.
  let preferredKnownIn: Date?

  var message: String {
    String(
      localized: "The logbook entry has no block times, but the aircraft was observed flying.",
      bundle: .module
    )
  }
}

/// The out-to-in time a FlySto block-time correction leads to.
private struct CorrectedBlock {
  /// The out-to-in minutes.
  let minutes: Int

  /// The other block event, when its time is FlySto's rather than the logged one.
  let otherEnd: FlyStoTimeKind?

  /// A localized line on the total time the correction sets.
  var detail: String {
    let hours = FlightTimeText.hours(Double(minutes))
    switch otherEnd {
      case .out:
        return String(
          localized:
            "Total time becomes \(hours) to match, using FlySto’s Out time, which also differs from the logbook.",
          bundle: .module
        )
      case .in:
        return String(
          localized:
            "Total time becomes \(hours) to match, using FlySto’s In time, which also differs from the logbook.",
          bundle: .module
        )
      default:
        return String(localized: "Total time becomes \(hours) to match.", bundle: .module)
    }
  }
}
