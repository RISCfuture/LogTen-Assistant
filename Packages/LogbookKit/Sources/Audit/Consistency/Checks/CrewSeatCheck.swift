import Foundation
import LogbookModel

/// Flags PIC or SIC time that disagrees with the seat the pilot is listed in under crew.
struct CrewSeatCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.crewSeat] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    guard let owner = context.settings.pilot.ownerPersonID else { return }
    for flight in context.flights {
      guard let mismatch = CrewSeatFacts.Mismatch(flight, owner: owner),
        !isLoggingPICAsInstructorOrSafetyPilot(mismatch, flight, owner: owner, context)
      else { continue }
      collector.emit(
        .crewSeat,
        [flight.id],
        facts: CrewSeatFacts(mismatch: mismatch),
        severity: mismatch.severity,
        citation: mismatch.citation
      )
    }
  }

  /// Whether the owner logs PIC as the flight's instructor or safety pilot, who may log it
  /// without being listed as pilot in command.
  private func isLoggingPICAsInstructorOrSafetyPilot(
    _ mismatch: CrewSeatFacts.Mismatch,
    _ flight: AuditedFlight,
    owner: RecordID,
    _ context: ConsistencyContext
  ) -> Bool {
    guard mismatch == .picTimeFromSecondSeat else { return false }
    return flight.flight.crew.instructor?.id == owner || context.isActingAsSafetyPilot(flight)
  }
}

/// PIC or SIC time that disagrees with the seat the pilot is listed in under crew.
struct CrewSeatFacts: FindingFacts {
  /// How the logged role time contradicts the crew listing.
  let mismatch: Mismatch

  var message: String {
    switch mismatch {
      case .picTimeFromSecondSeat:
        String(
          localized: "PIC time is logged, but you’re listed as second in command.",
          bundle: .module
        )
      case .sicTimeFromCommandSeat:
        String(
          localized: "SIC time is logged, but you’re listed as pilot in command.",
          bundle: .module
        )
    }
  }

  var explanation: String? {
    switch mismatch {
      case .picTimeFromSecondSeat:
        String(
          localized:
            "Acting as pilot in command and logging pilot-in-command time are different things. You may log PIC time as the sole manipulator of the controls of an aircraft you’re rated for, even when someone else is acting as pilot in command.",
          bundle: .module
        )
      case .sicTimeFromCommandSeat:
        String(
          localized:
            "The time you logged as second in command should match the seat you’re listed in under crew. When they differ, reports built from either one disagree with the other.",
          bundle: .module
        )
    }
  }

  var recommendation: String? {
    switch mismatch {
      case .picTimeFromSecondSeat:
        String(
          localized:
            "Change this only if you weren’t the sole manipulator of the controls. In that case the time is SIC if you were a required crewmember. Otherwise keep it as logged.",
          bundle: .module
        )
      case .sicTimeFromCommandSeat:
        String(
          localized:
            "Correct the crew listing if you flew the other seat, or correct the role time if the listing is right. If the entry is intentional, keep it as logged.",
          bundle: .module
        )
    }
  }

  /// The way a flight's role time contradicts the owner's crew listing.
  enum Mismatch: Codable, Hashable, Sendable {
    case picTimeFromSecondSeat
    case sicTimeFromCommandSeat

    /// The regulation on logging the time: 61.51(e) for PIC time, 61.51(f) for SIC time.
    var citation: String {
      switch self {
        case .picTimeFromSecondSeat: "14 CFR 61.51(e)"
        case .sicTimeFromCommandSeat: "14 CFR 61.51(f)"
      }
    }

    /// A second-seat PIC entry is often legitimate, so it is only worth a look.
    var severity: Severity {
      switch self {
        case .picTimeFromSecondSeat: .suggestion
        case .sicTimeFromCommandSeat: .questionable
      }
    }

    /// A flight that splits its time between PIC and SIC changed command partway, which one
    /// crew listing can't show, so it never contradicts the listing. PIC and SIC that overlap
    /// still do.
    init?(_ flight: AuditedFlight, owner: RecordID) {
      let crew = flight.flight.crew
      guard !Self.changesCommand(flight) else { return nil }
      if flight.hasPositive("pic"), crew.SIC?.id == owner, crew.PIC?.id != owner {
        self = .picTimeFromSecondSeat
      } else if flight.hasPositive("sic"), crew.PIC?.id == owner, crew.SIC?.id != owner {
        self = .sicTimeFromCommandSeat
      } else {
        return nil
      }
    }

    private static func changesCommand(_ flight: AuditedFlight) -> Bool {
      guard flight.hasPositive("pic"), flight.hasPositive("sic"),
        let pic = flight.number("pic"), let sic = flight.number("sic"),
        let total = flight.number("totaltime")
      else { return false }
      return pic + sic <= total
    }
  }
}
