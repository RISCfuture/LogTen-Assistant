public import Foundation
public import LogbookModel

/// Where a pilot stands on recent experience on one day, and what is missing.
///
/// Violations look back at flights already made; this looks at a flight that hasn't been made
/// yet. Days are `yyyy-MM-dd` in the pilot's home time zone, and each is the last day the
/// privilege lasts.
public struct CurrencyReport: Hashable, Codable, Sendable {
  /// The version of the encoded form.
  public var v = 1

  /// When the report was made, in ISO 8601.
  public var at: String

  /// Passenger currency by airplane type.
  public var airplanes: [Airplane]

  /// Instrument currency in airplanes (14 CFR 61.57(c) and (d)).
  public var instrument: Instrument

  /// The last day of the flight review (14 CFR 61.56), or `nil` if there is none on record.
  public var flightReviewThrough: String?

  /// Whether any of the airplanes needs a pilot-in-command proficiency check.
  public var needsProficiencyCheck: Bool

  /// The last day of the pilot-in-command proficiency check (14 CFR 61.58), or `nil` if one is
  /// missing.
  public var proficiencyCheckThrough: String?

  /**
   Works out a pilot's currency.

   - Parameters:
     - flights: The logbook's flights.
     - settings: The logbook's settings.
     - types: The type designators to report on, in order. Empty reports on the four types
       flown most in the last 12 calendar months.
     - now: The moment the report is for.
   */
  public init(flights: [Flight], settings: LogbookSettings, types: [String] = [], now: Date = .now)
  {
    let reporter = CurrencyReporter(
      context: RegulationContext(settings: settings, flights: flights),
      now: now
    )
    self = reporter.report(types: types)
  }

  init(
    at: String,
    airplanes: [Airplane],
    instrument: Instrument,
    flightReviewThrough: String?,
    needsProficiencyCheck: Bool,
    proficiencyCheckThrough: String?
  ) {
    self.at = at
    self.airplanes = airplanes
    self.instrument = instrument
    self.flightReviewThrough = flightReviewThrough
    self.needsProficiencyCheck = needsProficiencyCheck
    self.proficiencyCheckThrough = proficiencyCheckThrough
  }

  /// Passenger currency in one airplane type (14 CFR 61.57(a) and (b)).
  public struct Airplane: Hashable, Codable, Sendable {
    /// The type designator.
    public var name: String

    /// Carrying passengers by day.
    public var day: Landings

    /// Carrying passengers from an hour after sunset to an hour before sunrise.
    public var night: Landings
  }

  /// Takeoff and landing experience.
  public struct Landings: Hashable, Codable, Sendable {
    /// The last day it lasts, or `nil` if experience is missing.
    public var through: String?

    /// The takeoffs still to make.
    public var takeoffs: UInt

    /// The landings still to make.
    public var landings: UInt

    /// Whether the landings must be to a full stop.
    public var isFullStop: Bool
  }

  /// Instrument experience.
  public struct Instrument: Hashable, Codable, Sendable {
    /// Where the pilot stands.
    public var status: Status

    /// The last day it lasts, if current.
    public var through: String?

    /// The last day on which logging the missing tasks still restores currency.
    public var restoreBy: String?

    /// The instrument approaches still to fly.
    public var approaches: UInt

    /// Whether holding is still to be flown.
    public var needsHold: Bool

    /// Whether intercepting and tracking courses is still to be flown.
    public var needsTracking: Bool

    /// The standings.
    public enum Status: String, Codable, Sendable {
      /// Instrument experience is recent.
      case current
      /// Tasks are missing, and logging them restores currency.
      case short
      /// Currency lapsed more than 6 calendar months ago, so only a proficiency check restores it.
      case proficiencyCheck = "proficiency_check"
      /// The logbook shows no proficiency check or instrument rating to reckon from.
      case unknown
    }
  }
}

/// Works out a ``CurrencyReport``.
struct CurrencyReporter {
  private static let required: UInt = 3
  private static let requiredApproaches: UInt = 6
  private static let experienceDays = 90
  private static let instrumentMonths = 6
  private static let proficiencyCheckMonths = 12
  private static let proficiencyCheckInTypeMonths = 24
  private static let flightReviewMonths = 24
  private static let monthsPerYear = 12
  private static let defaultTypeCount = 4

  let context: RegulationContext
  let now: Date

  /// The last second of today, so every flight dated today counts whatever its time.
  private var today: Date {
    context.calendar.dateInterval(of: .day, for: now)?.end.addingTimeInterval(-1) ?? now
  }

  /// The flights made so far. Entries dated later, such as an imported schedule, don't count.
  private var flown: ArraySlice<Flight> {
    context.flights[..<context.index.upperBound(for: today)]
  }

  func report(types: [String]) -> CurrencyReport {
    let reported = airplanes(types: types)
    let rated = reported.map(\.aircraft).filter(context.resolver.requiresTypeRating)
    return CurrencyReport(
      at: now.formatted(.iso8601),
      airplanes: reported.map { type, aircraft in
        let flight = proposedFlight(in: aircraft)
        let day = dayLandings(for: flight)
        let night = nightLandings(for: flight, day: day)
        return CurrencyReport.Airplane(name: type, day: day, night: night)
      },
      instrument: instrument(),
      flightReviewThrough: flightReviewThrough(),
      needsProficiencyCheck: !rated.isEmpty,
      proficiencyCheckThrough: proficiencyCheckThrough(in: rated)
    )
  }

  // MARK: Airplanes

  /// The airplane last flown of each type.
  private func airplanes(types: [String]) -> [(type: String, aircraft: Aircraft)] {
    let flights = flown.filter {
      !context.resolver.isSimulator($0) && context.resolver.category(of: $0) == .airplane
    }
    let byType = Dictionary(grouping: flights) { context.resolver.typeDesignator(of: $0) ?? "" }
    let reported = types.isEmpty ? mostFlownTypes(in: byType) : types
    return reported.compactMap { type in
      byType[type]?.last?.aircraft.map { (type: type, aircraft: $0) }
    }
  }

  private func mostFlownTypes(in flightsByType: [String: [Flight]]) -> [String] {
    let start = TimeWindow.calendarMonths(Self.monthsPerYear)
      .startDate(from: today, in: context.calendar)
    return
      flightsByType
      .map { type, flights in (type: type, flown: flights.count { $0.date >= start }) }
      .filter { !$0.type.isEmpty && $0.flown > 0 }
      .sorted { ($1.flown, $0.type) < ($0.flown, $1.type) }
      .prefix(Self.defaultTypeCount)
      .map(\.type)
  }

  /// A flight that could be made today, which past experience is counted toward.
  private func proposedFlight(in aircraft: Aircraft?) -> Flight {
    Flight(id: RecordID(rawValue: "proposed-flight"), date: today, aircraft: aircraft)
  }

  // MARK: Takeoffs and landings

  private func recentFlights(for flight: Flight) -> [Flight] {
    context.flights(
      within: .calendarDays(Self.experienceDays),
      of: flight,
      matching: context.sameClassAndType(for: flight, credit: .takeoffsAndLandings)
    )
  }

  /// Experience for carrying passengers at all. In a tailwheel airplane, only full stops in
  /// tailwheel airplanes count (14 CFR 61.57(a)(1)(ii)).
  private func dayLandings(for flight: Flight) -> CurrencyReport.Landings {
    let recent = recentFlights(for: flight)
    guard flight.isTailwheel else {
      return landings(
        in: recent,
        isFullStop: false,
        takeoffs: { $0.takeoffs },
        landings: { $0.landings }
      )
    }
    return landings(
      in: recent.filter(\.isTailwheel),
      isFullStop: true,
      takeoffs: { $0.takeoffs },
      landings: { $0.counts.fullStops }
    )
  }

  /// Experience for carrying passengers at night.
  ///
  /// 14 CFR 61.57(b) asks for the same category, class and type but, unlike 61.57(a), says
  /// nothing of tailwheels. Paragraph (a) still applies at night, so whatever it lacks is lacking
  /// here too; a night full stop in the airplane counts toward both.
  private func nightLandings(for flight: Flight, day: CurrencyReport.Landings)
    -> CurrencyReport.Landings
  {
    let night = landings(
      in: recentFlights(for: flight),
      isFullStop: true,
      takeoffs: { $0.counts.nightTakeoffs },
      landings: { context.count(.nightFullStops, on: $0) }
    )
    guard let dayThrough = day.through, let nightThrough = night.through else {
      return .init(
        through: nil,
        takeoffs: max(day.takeoffs, night.takeoffs),
        landings: max(day.landings, night.landings),
        isFullStop: night.through == nil || day.isFullStop
      )
    }
    return .init(
      through: min(dayThrough, nightThrough),
      takeoffs: 0,
      landings: 0,
      isFullStop: true
    )
  }

  private func landings(
    in flights: [Flight],
    isFullStop: Bool,
    takeoffs: (Flight) -> UInt,
    landings: (Flight) -> UInt
  ) -> CurrencyReport.Landings {
    let through = [
      lastDay(in: flights, counting: takeoffs), lastDay(in: flights, counting: landings)
    ]
    return .init(
      through: through.contains(nil) ? nil : through.compactMap(\.self).min(),
      takeoffs: shortfall(in: flights, counting: takeoffs),
      landings: shortfall(in: flights, counting: landings),
      isFullStop: isFullStop
    )
  }

  private func shortfall(in flights: [Flight], counting count: (Flight) -> UInt) -> UInt {
    let total = flights.reduce(0) { $0 + count($1) }
    return total >= Self.required ? 0 : Self.required - total
  }

  /// The last day the required count is still within the window: 90 days after the flight that
  /// completes it, counting back from the newest.
  private func lastDay(in flights: [Flight], counting count: (Flight) -> UInt) -> String? {
    var total: UInt = 0
    for flight in flights.reversed() {
      total += count(flight)
      if total >= Self.required {
        return context.calendar
          .date(byAdding: .day, value: Self.experienceDays, to: flight.date)
          .map(dayString)
      }
    }
    return nil
  }

  // MARK: Instrument

  private func instrument() -> CurrencyReport.Instrument {
    let timeline = IFRCurrencyTimeline(category: .airplane, context: context)
    let state = timeline.state(before: proposedFlight(in: nil))
    let month = context.calendar.monthOrdinal(of: today)
    guard let through = state.currentThrough else { return instrument(.unknown) }
    if timeline.isCurrent(state, inMonth: month) {
      return instrument(.current, through: lastDay(ofMonth: through))
    }
    if timeline.isBeyondRestoration(state, inMonth: month) { return instrument(.proficiencyCheck) }

    let start = TimeWindow.calendarMonths(Self.instrumentMonths)
      .startDate(from: today, in: context.calendar)
    let experience = flown.filter {
      $0.date >= start && context.resolver.category(of: $0) == .airplane
        && $0.hasInstrumentConditions && context.resolver.counts($0, toward: .instrumentExperience)
    }
    let approaches = experience.reduce(0) { $0 + $1.instrumentApproachCount }
    return CurrencyReport.Instrument(
      status: .short,
      restoreBy: lastDay(ofMonth: through + Self.instrumentMonths),
      approaches: approaches >= Self.requiredApproaches ? 0 : Self.requiredApproaches - approaches,
      needsHold: !experience.contains { $0.counts.holds > 0 },
      needsTracking: !experience.contains(where: context.performedInterceptingAndTracking)
    )
  }

  private func instrument(_ status: CurrencyReport.Instrument.Status, through: String? = nil)
    -> CurrencyReport.Instrument
  {
    .init(status: status, through: through, approaches: 0, needsHold: false, needsTracking: false)
  }

  // MARK: Checks

  /// A flight review lasts 24 calendar months; a practical test stands in for one.
  private func flightReviewThrough() -> String? {
    let latest = latestDate(of: .flightReview, credit: .flightReview) {
      $0.isFlightReview || context.isMarked(.checkride, on: $0)
    }
    return latest.map { lastDay(monthsAfter: $0, Self.flightReviewMonths) }
  }

  /// The earlier of 12 calendar months after any proficiency check and, for each type, 24 after
  /// one in the type.
  private func proficiencyCheckThrough(in aircraft: [Aircraft]) -> String? {
    guard !aircraft.isEmpty else { return nil }
    let isCheck = { (flight: Flight) in context.isMarked(.proficiencyCheck, on: flight) }
    let inAnyType = latestDate(of: .proficiencyCheck, credit: .proficiencyCheck, where: isCheck)
      .map { lastDay(monthsAfter: $0, Self.proficiencyCheckMonths) }
    let inType = aircraft.map { aircraft -> String? in
      let criteria = context.sameType(for: proposedFlight(in: aircraft), credit: .proficiencyCheck)
      return flown.last { isCheck($0) && criteria.matches($0) }
        .map { lastDay(monthsAfter: $0.date, Self.proficiencyCheckInTypeMonths) }
    }
    let through = [inAnyType] + inType
    return through.contains(nil) ? nil : through.compactMap(\.self).min()
  }

  /// The date of the latest event, in the logbook or confirmed in its settings.
  private func latestDate(
    of kind: ConfirmedCurrencyEvent.Kind,
    credit: SimulatorCredit,
    where isEvent: (Flight) -> Bool
  ) -> Date? {
    let logged = flown.last { context.resolver.counts($0, toward: credit) && isEvent($0) }?.date
    let confirmed = context.confirmedEvents([kind]).filter { $0 <= today }
    return ([logged].compactMap(\.self) + confirmed).max()
  }

  // MARK: Days

  private func lastDay(monthsAfter date: Date, _ months: Int) -> String {
    lastDay(ofMonth: context.calendar.monthOrdinal(of: date) + months)
  }

  private func lastDay(ofMonth ordinal: Int) -> String {
    let (year, month) = ordinal.quotientAndRemainder(dividingBy: Self.monthsPerYear)
    let first = context.calendar.date(from: DateComponents(year: year, month: month + 1, day: 1))
    let interval = first.flatMap { context.calendar.dateInterval(of: .month, for: $0) }
    return dayString(interval?.end.addingTimeInterval(-1) ?? today)
  }

  private func dayString(_ date: Date) -> String {
    date.formatted(
      Date.ISO8601FormatStyle(timeZone: context.calendar.timeZone).year().month().day()
    )
  }
}
