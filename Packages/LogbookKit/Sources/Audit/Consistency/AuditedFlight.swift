import Foundation
import LogbookModel

/// A flight as the consistency rules see it: every stored attribute by its lowercased name,
/// plus the derived facts several rules share.
struct AuditedFlight {
  /// The typed ``Flight`` fields, which ``Flight/customValues`` and ``Flight/otherValues``
  /// don't hold.
  private static let typedKeys: [LogTenFieldKey] = [
    .flightKey, .flightIsLocked, .flightDate, .flightRoute, .flightDistance, .flightNumber,
    .flightRemarks, .flightActualDepartureTime, .flightTakeoffTime, .flightLandingTime,
    .flightActualArrivalTime, .flightOnDutyTime, .flightOffDutyTime, .flightHobbsStart,
    .flightHobbsStop, .flightTachStart, .flightTachStop, .flightTotalTime, .flightPIC, .flightSIC,
    .flightSolo, .flightNight, .flightCrossCountry, .flightDualGiven, .flightDualReceived,
    .flightActualInstrument, .flightSimulatedInstrument, .flightSimulator, .flightGround,
    .flightNightVisionGoggle, .flightDayTakeoffs, .flightNightTakeoffs, .flightDayLandings,
    .flightNightLandings, .flightFullStops, .flightNightVisionGoggleTakeoffs,
    .flightNightVisionGoggleLandings, .flightHolds, .flightReview,
    .flightInstrumentProficiencyCheck
  ]

  let flight: Flight

  /// Every set attribute, keyed by its lowercased attribute name, such as `totaltime`.
  let values: [String: FieldValue]

  /// The field key of each attribute in ``values``.
  let keys: [String: LogTenFieldKey]

  /// Whether the entry was flown in a simulator or training device rather than an aircraft.
  let isSimulator: Bool

  var id: RecordID { flight.id }

  /// The registration of the aircraft flown.
  var registration: String? { flight.aircraft?.registration }

  /// The flight's UTC calendar date, such as `2026-10-20`.
  var dateKey: String {
    flight.date.formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
  }

  init(_ flight: Flight) {
    self.flight = flight
    let typed = Dictionary(uniqueKeysWithValues: Self.typedKeys.map { ($0, flight[field: $0]) })
    let stored = typed.merging(flight.otherValues) { $1 }
      .merging(flight.customValues) { $1 }
      .filter { !$0.value.isNull }
    values = Dictionary(stored.map { (Self.name(of: $0.key), $0.value) }) { $1 }
    keys = Dictionary(stored.keys.map { (Self.name(of: $0), $0) }) { $1 }
    isSimulator =
      flight.times.simulator > 0 || flight.aircraft?.type?.category?.isSimulationDevice == true
  }

  /// The lowercased name an attribute is keyed by in ``values``.
  static func name(of key: LogTenFieldKey) -> String { key.attributeName.lowercased() }

  /// The value of an attribute as a number, or `nil` if it is unset or not numeric.
  func number(_ name: String) -> Double? {
    switch values[name] {
      case .integer(let value): Double(value)
      case .number(let value): value
      case .boolean(let value): value ? 1 : 0
      default: nil
    }
  }

  /// The value of a duration or count attribute in whole minutes or units, zero if it is unset
  /// or negative.
  func minutes(_ name: String) -> UInt { UInt(max(0, number(name) ?? 0)) }

  /// Whether an attribute holds a non-zero number.
  func hasPositive(_ name: String) -> Bool { (number(name) ?? 0) > 0 }

  /// The value of an attribute, or `nil` if it is unset.
  subscript(name: String) -> FieldValue? { values[name] }
}
