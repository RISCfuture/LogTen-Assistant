public import Foundation
public import LogbookModel

/// The place-reference rules. Raw values are the rule identifiers findings carry.
public enum ReferenceRule: String, CaseIterable, Codable, Sendable {
  /// No airport reference data was available, so airport checks didn't run.
  case referenceUnavailable = "reference_unavailable"
  /// The airport reference cycle doesn't cover the audit date.
  case referenceDate = "reference_date"
  /// A place has no unambiguous match in the airport reference data.
  case airportUnmatched = "airport_unmatched"
  /// A place's time zone differs from the airport's.
  case airportTimeZone = "airport_timezone"
  /// A place's position differs from the airport's.
  case airportPosition = "airport_position"
  /// A place's elevation differs from the airport's.
  case airportElevation = "airport_elevation"
  /// Time zones couldn't be looked up, so time-zone checks didn't run.
  case timeZoneUnavailable = "timezone_unavailable"

  /// The identifier findings of this rule carry.
  public var id: RuleID { RuleID(rawValue: rawValue) }
}

/// Compares the logbook's places with the FAA airport reference data.
public struct PlaceReferenceAudit: Sendable {
  /// Where the data the checks rest on is documented.
  public static let citation =
    "https://www.faa.gov/air_traffic/flight_info/aeronav/aero_data/NASR_Subscription/"

  private static let positionToleranceNM = 0.5
  private static let elevationToleranceFt = 100.0
  private static let seasonalMonths = [1, 4, 7, 10]
  private static let midMonthDay = 15

  private let index: AirportIndex?
  private let nonAirportPlaces: Set<String>
  private let timeZones: AirportTimeZones?

  /**
   Creates an audit.

   - Parameters:
     - index: The airport reference data; without it the audit only reports that it can't run.
     - nonAirportPlaces: Identifiers of places that are known not to be airports.
     - timeZones: Where to find airport time zones; without it time zones aren't checked.
   */
  public init(
    index: AirportIndex?,
    nonAirportPlaces: Set<String> = [],
    timeZones: AirportTimeZones? = nil
  ) {
    self.index = index
    self.nonAirportPlaces = Set(nonAirportPlaces.map { $0.uppercased() })
    self.timeZones = timeZones
  }

  private static func airport(for place: Place, in index: AirportIndex) -> AirportReference? {
    place.referenceIdentifiers.compactMap(index.airport(matching:)).first
  }

  /**
   The places the audit can't match to an airport.

   Without reference data nothing can be matched, so the places returned are only those that
   can't be airports at all because none of their identifiers could be a location identifier.

   - Parameters:
     - places: The logbook's places.
     - index: The airport reference data, if it has been downloaded.
   - Returns: The places, in their original order.
   */
  public static func unmatchedPlaces(in places: [Place], index: AirportIndex?) -> [Place] {
    guard let index else { return places.filter { !$0.canBeAirport } }
    return places.filter { airport(for: $0, in: index) == nil }
  }

  /// Whether two zones have the same UTC offset in the middle of each season of a year, so that
  /// differently spelled aliases of one zone compare equal.
  private static func sameSeasonalOffsets(_ expected: String, _ actual: String?, year: Int) -> Bool
  {
    guard let actual, let expectedZone = TimeZone(identifier: expected),
      let actualZone = TimeZone(identifier: actual)
    else { return false }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return seasonalMonths.allSatisfy { month in
      guard
        let moment = calendar.date(
          from: DateComponents(year: year, month: month, day: midMonthDay)
        )
      else { return false }
      return expectedZone.secondsFromGMT(for: moment) == actualZone.secondsFromGMT(for: moment)
    }
  }

  private static func year(of date: Date) -> Int {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar.component(.year, from: date)
  }

  /**
   Checks places against the reference data.

   - Parameters:
     - places: The logbook's places.
     - date: The date the audit is for, which decides whether the reference cycle is current and
       so whether corrections may be proposed.
   - Returns: The findings.

   */
  public func run(on places: [Place], asOf date: Date) async -> [Finding] {
    guard let index else {
      return [
        Finding(
          rule: ReferenceRule.referenceUnavailable.id,
          recordIDs: [RecordID](),
          facts: ReferenceUnavailableFacts()
        )
      ]
    }
    var findings = [Finding]()
    let isCurrent = index.covers(date)
    if !isCurrent {
      findings.append(outOfCycleFinding(index, date))
    }
    for place in places {
      guard let airport = Self.airport(for: place, in: index) else {
        findings += unmatchedFinding(place, index).map { [$0] } ?? []
        continue
      }
      let match = AirportMatch(airport: airport.identifier, nasrEffective: index.effectiveDate)
      if let timeZones {
        if let finding = await timeZoneFinding(
          place,
          match,
          airport,
          date,
          isCurrent,
          timeZones
        ) {
          findings.append(finding)
        }
      }
      findings += positionFinding(place, airport, match)
      findings += elevationFinding(place, airport, match)
    }
    if let timeZones, await timeZones.failedLookups > 0 {
      findings.append(
        Finding(
          rule: ReferenceRule.timeZoneUnavailable.id,
          recordIDs: [RecordID](),
          facts: TimeZoneUnavailableFacts()
        )
      )
    }
    return findings
  }

  private func outOfCycleFinding(_ index: AirportIndex, _ date: Date) -> Finding {
    Finding(
      rule: ReferenceRule.referenceDate.id,
      recordIDs: [RecordID](),
      facts: OutOfCycleFacts(nasrEffective: index.effectiveDate, auditDate: date)
    )
  }

  private func unmatchedFinding(_ place: Place, _ index: AirportIndex) -> Finding? {
    guard !nonAirportPlaces.contains(place.identifier.uppercased()) else { return nil }
    return Finding(
      rule: ReferenceRule.airportUnmatched.id,
      recordIDs: [place.id],
      facts: UnmatchedPlaceFacts(
        identifier: place.identifier,
        nasrEffective: index.effectiveDate
      )
    )
  }

  private func timeZoneFinding(
    _ place: Place,
    _ match: AirportMatch,
    _ airport: AirportReference,
    _ date: Date,
    _ isCurrent: Bool,
    _ timeZones: AirportTimeZones
  ) async -> Finding? {
    guard let expected = await timeZones.timeZone(of: airport),
      !Self.sameSeasonalOffsets(
        expected.identifier,
        place.timeZoneIdentifier,
        year: Self.year(of: date)
      )
    else { return nil }
    return Finding(
      rule: ReferenceRule.airportTimeZone.id,
      recordIDs: [place.id],
      facts: AirportTimeZoneFacts(
        match: match,
        actual: place.timeZoneIdentifier,
        expected: expected.identifier,
        source: expected.source
      ),
      severity: .questionable,
      corrections: isCurrent
        ? [
          CorrectionOption(
            title: String(localized: "Use the Geographic Time Zone", bundle: .module),
            detail: String(
              localized: "Time zone becomes “\(expected.identifier)”.",
              bundle: .module
            ),
            changes: [
              FieldChange(
                flightKey: nil,
                recordID: place.id,
                field: LogTenFieldKey(.place, "timeZoneName"),
                old: place.timeZoneIdentifier.map(FieldValue.text) ?? .null,
                new: .text(expected.identifier)
              )
            ]
          )
        ] : [],
      citation: Self.citation
    )
  }

  private func positionFinding(
    _ place: Place,
    _ airport: AirportReference,
    _ match: AirportMatch
  ) -> [Finding] {
    guard let latitude = place.latitudeDeg, let longitude = place.longitudeDeg else { return [] }
    let distance = GreatCircle.distanceNM(
      latitude,
      longitude,
      airport.latitudeDeg,
      airport.longitudeDeg
    )
    guard distance > Self.positionToleranceNM else { return [] }
    return [
      Finding(
        rule: ReferenceRule.airportPosition.id,
        recordIDs: [place.id],
        facts: AirportPositionFacts(match: match, distanceNM: (distance * 1_000).rounded() / 1_000),
        citation: Self.citation
      )
    ]
  }

  private func elevationFinding(
    _ place: Place,
    _ airport: AirportReference,
    _ match: AirportMatch
  ) -> [Finding] {
    guard let actual = place.elevationFt, let expected = airport.elevationFt,
      abs(Double(actual) - expected) > Self.elevationToleranceFt
    else { return [] }
    return [
      Finding(
        rule: ReferenceRule.airportElevation.id,
        recordIDs: [place.id],
        facts: AirportElevationFacts(match: match, actualFeet: actual, expectedFeet: expected),
        citation: Self.citation
      )
    ]
  }
}
