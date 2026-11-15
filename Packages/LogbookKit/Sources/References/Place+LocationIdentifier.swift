public import LogbookModel

extension Place {
  private static let locationIdentifierLengths = 3...4

  /// The identifiers the airport checks try, most specific first.
  var referenceIdentifiers: [String] {
    [ICAO, FAAID, identifier].compactMap(\.self)
  }

  /// Whether any of the place's identifiers could be an FAA or ICAO location identifier: three or
  /// four letters or digits. Names such as “BERRYESSA” can't be, so such a place isn't an airport
  /// in the reference data.
  public var canBeAirport: Bool {
    referenceIdentifiers.contains { identifier in
      Self.locationIdentifierLengths.contains(identifier.count)
        && identifier.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
  }
}
