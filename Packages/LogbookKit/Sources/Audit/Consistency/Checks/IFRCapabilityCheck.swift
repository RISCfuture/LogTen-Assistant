import Foundation
import LogbookModel

/// Flags IFR or actual instrument time in an aircraft the settings mark not IFR-capable.
struct IFRCapabilityCheck: ConsistencyCheck {
  var rules: [ConsistencyRule] { [.aircraftIFRCapability] }

  func check(_ context: ConsistencyContext, into collector: inout FindingCollector) {
    for flight in context.flights where !flight.isSimulator {
      guard let registration = flight.registration,
        context.settings.aircraft[registration]?.isIFRCapable == false
      else { continue }
      let facts = IFRCapabilityFacts(
        aircraft: registration,
        ifrMinutes: flight.positive("ifr"),
        actualInstrumentMinutes: flight.positive("actualinstrument")
      )
      guard facts.ifrMinutes != nil || facts.actualInstrumentMinutes != nil else { continue }
      collector.emit(.aircraftIFRCapability, [flight.id], facts: facts, severity: .questionable)
    }
  }
}

private extension AuditedFlight {
  /// The minutes an attribute logs, or `nil` if it logs none.
  func positive(_ name: String) -> Double? { hasPositive(name) ? number(name) : nil }
}

/// IFR or actual instrument time in an aircraft the settings mark not IFR-capable.
struct IFRCapabilityFacts: FindingFacts {
  /// The aircraft's registration.
  let aircraft: String

  /// The IFR minutes logged, if any.
  let ifrMinutes: Double?

  /// The actual instrument minutes logged, if any.
  let actualInstrumentMinutes: Double?

  var message: String {
    String(
      localized:
        "IFR or actual instrument time is recorded in an aircraft marked not IFR-capable.",
      bundle: .module
    )
  }
}
