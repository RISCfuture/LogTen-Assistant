import Foundation
import LogbookModel

/// Flags simulator or SFI time on an entry whose aircraft type isn't a simulator or training
/// device.
struct SimulatorTimeInAircraftCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.simulatorTimeInAircraft] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    for flight in context.flights {
      guard let category = flight.flight.aircraft?.type?.category, !category.isSimulationDevice
      else { continue }
      let simulator = flight.minutes("simulator")
      let sfi = flight.minutes("sfi")
      guard simulator > 0 || sfi > 0 else { continue }
      collector.emit(
        .simulatorTimeInAircraft,
        [flight.id],
        facts: SimulatorTimeInAircraftFacts(
          category: category,
          simulatorMinutes: simulator,
          sfiMinutes: sfi
        ),
        severity: .questionable
      )
    }
  }
}

/// The time fields that record work in a simulator or as a simulator instructor.
enum SimulatorTimes {
  /// Lowercased attribute names.
  static let names = ["simulator", "sfi"]
}

/// Simulator or SFI time logged on an aircraft type that isn't a simulator or training device.
struct SimulatorTimeInAircraftFacts: FindingFacts {
  /// The category of the aircraft type.
  let category: AircraftCategory

  /// The simulator time logged, in minutes.
  let simulatorMinutes: UInt

  /// The SFI time logged, in minutes.
  let sfiMinutes: UInt

  var message: String {
    String(
      localized: "Simulator time is logged in an aircraft type that isn’t a simulator.",
      bundle: .module
    )
  }

  var explanation: String? {
    String(
      localized:
        "Simulator and SFI time belongs to sessions in a simulator or training device. In a real aircraft it is counted in the wrong totals.",
      bundle: .module
    )
  }

  var recommendation: String? {
    String(
      localized:
        "Choose a simulator aircraft for the entry, or move the time to the roles you flew in the aircraft. If the entry is intentional, keep it as logged.",
      bundle: .module
    )
  }
}
