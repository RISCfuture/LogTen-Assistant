import Foundation
import LogbookModel

extension AuditedFlight {
  /// The field key of a flight attribute, by its attribute name such as `picNight`.
  static func fieldKey(_ attribute: String) -> LogTenFieldKey {
    LogTenFieldKey(.flight, attribute)
  }

  /// A change that sets a flight field, recording the value it holds now.
  func change(_ key: LogTenFieldKey, to new: FieldValue) -> FieldChange {
    FieldChange(
      flightKey: flight.flightKey,
      recordID: id,
      field: key,
      old: flight[field: key],
      new: new
    )
  }

  /// Changes that set each of the named minute fields to zero, leaving out those that are
  /// already zero or unset.
  func clearing(_ attributes: [String]) -> [FieldChange] {
    attributes.map(Self.fieldKey)
      .filter { key in
        let value = flight[field: key]
        return !value.isNull && value != .integer(0)
      }
      .map { change($0, to: .integer(0)) }
  }
}

/**
 A change to total time with the changes LogTen would otherwise make on its own, and optional
 edits for the times that are usually logged equal to total time.
 */
struct TotalTimeChange {
  /// The change to total time, followed by one limiting each time that exceeds it.
  let changes: [FieldChange]

  /// The titles of the times the changes limit to the new total.
  let limitedTitles: [String]

  /// An edit setting each time that equaled the old total, and isn't limited, to the new total.
  let optionalEdits: [OptionalEdit]

  /// A correction option making the change, whose detail goes on to name the times it limits.
  /// The option's changes begin with any `leading` changes.
  func option(title: String, detail: String, preceding leading: [FieldChange] = [])
    -> CorrectionOption
  {
    CorrectionOption(
      title: title,
      detail: limitedTitles.isEmpty
        ? detail
        : detail + " "
          + String(
            localized:
              "Also limited to the new total, as LogTen would do: \(FlightTimeText.list(limitedTitles)).",
            bundle: .module
          ),
      changes: leading + changes,
      optionalEdits: optionalEdits
    )
  }
}

extension AuditedFlight {
  private static let totalTimeSubsets: [LogTenFieldKey] = [
    .flightPIC, .flightSIC, .flightP1US, .flightSolo, .flightDualGiven, .flightDualReceived,
    .flightNight, .flightCrossCountry, .flightActualInstrument, .flightSimulatedInstrument
  ]

  /// The times a pilot usually logs equal to total time, which follow it when it changes.
  private static let timesUsuallyEqualToTotal: [LogTenFieldKey] = [
    .flightPIC, .flightSIC, .flightP1US, .flightSolo, .flightDualGiven, .flightDualReceived,
    .flightCrossCountry, .flightActualInstrument, .flightSimulatedInstrument
  ]

  /// The roles that may share the PIC's minutes, as ``SeatAccounting`` counts them.
  private static let commandLevelTimes: [LogTenFieldKey] = [
    .flightPIC, .flightDualReceived, .flightSolo, .flightDualGiven
  ]

  /// The times ``SeatAccounting`` counts toward the minutes the roles occupy.
  private static let seatTimes = commandLevelTimes + [.flightSIC, .flightP1US]

  /// The instrument times, which are separate periods.
  private static let instrumentTimes: [LogTenFieldKey] = [
    .flightActualInstrument, .flightSimulatedInstrument
  ]

  private static func title(of key: LogTenFieldKey) -> String {
    FieldTitle.title(ofAttribute: key.attributeName.lowercased()) ?? String(key.attributeName)
  }

  /**
   Sets total time and limits every time that is part of total time to the new total.

   LogTen silently clamps those times when total time falls below them, so the changes spell
   the clamping out for the reviewer to approve. Each time that equaled the old total, within
   the tolerance, and that isn't limited follows the new total through an optional edit that is
   on by default, since a time logged for the whole flight should still cover it.

   - Parameters:
     - minutes: The new total time.
     - tolerance: How far a time may be from the old total and still count as equal to it.
   */
  func settingTotalTime(to minutes: Int, tolerance: UInt) -> TotalTimeChange {
    let limited = Self.totalTimeSubsets.filter { (flight[field: $0].number ?? 0) > Double(minutes) }
    return TotalTimeChange(
      changes: [change(.flightTotalTime, to: .integer(minutes))]
        + limited.map { change($0, to: .integer(minutes)) },
      limitedTitles: limited.map(Self.title),
      optionalEdits: timesFollowingTotal(to: minutes, tolerance: tolerance).map { key in
        OptionalEdit(
          title: String(
            localized:
              "Also Set \(Self.title(of: key)) to \(FlightTimeText.hours(Double(minutes)))",
            bundle: .module
          ),
          changes: [change(key, to: .integer(minutes))]
        )
      }
    )
  }

  /**
   The times that equal the current total within a tolerance and would stay below a new one,
   leaving out any group of them that, all following the new total, would no longer fit it: role
   times whose seats would together exceed it, as PIC and SIC that each fill a flight would, or
   instrument times that together would.
   */
  private func timesFollowingTotal(to minutes: Int, tolerance: UInt) -> [LogTenFieldKey] {
    let total = Double(flight.times.total)
    let following = Self.timesUsuallyEqualToTotal.filter { key in
      guard let value = flight[field: key].number, value > 0 else { return false }
      return abs(value - total) <= Double(tolerance) && value < Double(minutes)
    }
    let projected = { (key: LogTenFieldKey) in
      following.contains(key)
        ? Double(minutes) : min(flight[field: key].number ?? 0, Double(minutes))
    }
    let seatsFit =
      (Self.commandLevelTimes.map(projected).max() ?? 0) + projected(.flightSIC)
      + projected(.flightP1US)
      <= Double(minutes)
    let instrumentsFit = Self.instrumentTimes.map(projected).reduce(0, +) <= Double(minutes)
    return following.filter { key in
      if Self.seatTimes.contains(key) { return seatsFit }
      if Self.instrumentTimes.contains(key) { return instrumentsFit }
      return true
    }
  }

  /**
   An option that sets total time to the out-to-in time.

   - Parameters:
     - minutes: The out-to-in time, in whole minutes.
     - tolerance: How far a time may be from the old total and still follow it.
   */
  func outToInOption(minutes: Int, tolerance: UInt) -> CorrectionOption {
    settingTotalTime(to: minutes, tolerance: tolerance).option(
      title: String(localized: "Use the Out-to-In Time", bundle: .module),
      detail: String(
        localized:
          "Total time becomes \(FlightTimeText.hours(Double(minutes))), the time from out to in.",
        bundle: .module
      )
    )
  }
}

/// Formats flight times for the messages of the consistency checks.
enum FlightTimeText {
  private static let minutesPerHour = 60.0
  private static let minutesPerTenthOfAnHour: UInt = 6

  /// Tenths of an hour, rounding halves up as LogTen does, so 75 minutes reads 1.3.
  private static let tenths = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1))
    .rounded(rule: .toNearestOrAwayFromZero)

  /// Minutes as decimal hours with one decimal place, such as `1.7`.
  static func hours(_ minutes: UInt) -> String {
    hours(Double(minutes))
  }

  /// Fractional minutes as decimal hours.
  static func hours(_ minutes: Double) -> String {
    (minutes / minutesPerHour).formatted(tenths)
  }

  /**
   Minutes as decimal hours for comparing with another time: when the two differ by a minute or
   more but read the same in tenths of an hour, with the whole minutes too, such as “1.3 (77
   min)”, so the difference stays visible.
   */
  static func hours(_ minutes: Double, comparedWith other: Double) -> String {
    let shown = hours(minutes)
    guard shown == hours(other), minutes.rounded() != other.rounded() else { return shown }
    let wholeMinutes = Measurement(value: minutes.rounded(), unit: UnitDuration.minutes)
      .formatted(.measurement(width: .abbreviated, usage: .asProvided))
    return String(localized: "\(shown) (\(wholeMinutes))", bundle: .module)
  }

  /// Minutes as a spelled-out length of time in a single unit: decimal hours such as “2.4
  /// hours”, or whole minutes for under a tenth of an hour, where decimal hours would round away.
  static func span(_ minutes: UInt) -> String {
    guard minutes >= minutesPerTenthOfAnHour else {
      return Measurement(value: Double(minutes), unit: UnitDuration.minutes).formatted(
        .measurement(width: .wide, numberFormatStyle: .number.precision(.fractionLength(0)))
      )
    }
    return Measurement(value: Double(minutes) / minutesPerHour, unit: UnitDuration.hours).formatted(
      .measurement(width: .wide, numberFormatStyle: tenths)
    )
  }

  /// Names joined as a localized list, such as “PIC, SIC, and P1 u/s”.
  static func list(_ items: [String]) -> String {
    items.formatted(.list(type: .and, width: .standard))
  }
}
