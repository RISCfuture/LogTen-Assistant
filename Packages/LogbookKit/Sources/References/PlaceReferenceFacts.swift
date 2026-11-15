import Foundation
import LogbookModel

/// The airport a place was matched to and the reference cycle it was matched in.
struct AirportMatch: Hashable, Encodable, Sendable {
  /// The airport's identifier.
  let airport: String

  /// The effective date of the reference cycle.
  let nasrEffective: Date
}

/// No airport reference data was available, so airport checks didn't run.
struct ReferenceUnavailableFacts: FindingFacts {
  var message: String {
    String(
      localized: "Airport checks were not evaluated: configure a dated NASR dataset.",
      bundle: .module
    )
  }
}

/// Time zones couldn't be looked up, so time-zone checks were incomplete.
struct TimeZoneUnavailableFacts: FindingFacts {
  var message: String {
    String(
      localized:
        "Some airport time zones could not be looked up, so time-zone checks were incomplete.",
      bundle: .module
    )
  }
}

/// The reference cycle doesn't cover the audit date.
struct OutOfCycleFacts: FindingFacts {
  /// The effective date of the reference cycle.
  let nasrEffective: Date

  /// The date the audit is for.
  let auditDate: Date

  var message: String {
    String(
      localized:
        "NASR cycle does not cover the audit date; differences require historical review.",
      bundle: .module
    )
  }
}

/// A place has no unambiguous match in the reference data.
struct UnmatchedPlaceFacts: FindingFacts {
  /// The place's identifier.
  let identifier: String

  /// The effective date of the reference cycle.
  let nasrEffective: Date

  var message: String {
    String(localized: "Airport has no unambiguous match in this NASR release.", bundle: .module)
  }
}

/// A place's time zone differs from its airport's.
struct AirportTimeZoneFacts: FindingFacts {
  /// The matched airport.
  let match: AirportMatch

  /// The time zone stored on the place, if any.
  let actual: String?

  /// The airport's time zone.
  let expected: String

  /// Where the airport's time zone came from.
  let source: TimeZoneSource

  var message: String {
    String(
      localized: "Stored airport timezone differs from geographic timezone data.",
      bundle: .module
    )
  }
}

/// A place's position differs from its airport's.
struct AirportPositionFacts: FindingFacts {
  /// The matched airport.
  let match: AirportMatch

  /// The distance between the place and the airport, in nautical miles.
  let distanceNM: Double

  var message: String {
    String(localized: "Stored airport position differs by more than 0.5 NM.", bundle: .module)
  }
}

/// A place's elevation differs from its airport's.
struct AirportElevationFacts: FindingFacts {
  /// The matched airport.
  let match: AirportMatch

  /// The elevation stored on the place, in feet.
  let actualFeet: Int

  /// The airport's elevation, in feet.
  let expectedFeet: Double

  var message: String {
    String(localized: "Stored airport elevation differs by more than 100 feet.", bundle: .module)
  }
}
