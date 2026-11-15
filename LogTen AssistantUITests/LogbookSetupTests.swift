import XCTest

/// The first-run sheet that asks for a logbook's settings before its first audit.
final class LogbookSetupTests: XCTestCase {
  @MainActor
  func testWalkingThroughTheStepsThenStartingTheAuditSavesTheChoices() {
    let setup = LogbookSetupScreen.launchWithSampleLogbook()

    setup.continue().assertShowsStep("Custom Fields")
    setup.continue().assertShowsStep("Aircraft")
    setup.setOthersFly("N529SF", on: true)
    setup.continue().assertShowsStep("Places")
    setup.setNotAirport("BERRYESSA", on: false)
    setup.continue().assertShowsStep("Data Sources")
    setup.back().assertShowsStep("Places")
    setup.continue().syncFlySto()

    let window = setup.startAudit()
    window.assertShowsQueue("logbook_consistency")

    let settings = window.openLogbookSettings()
    settings.choosePage("aircraft").assertAircraftIgnoresUnmatched("N529SF", isOn: true)
    settings.assertNonAirportPlaces(doNotInclude: "BERRYESSA")
  }

  @MainActor
  func testSkippingSetupAsksFirstThenAuditsWithTheSuggestedSettings() {
    let setup = LogbookSetupScreen.launchWithSampleLogbook()

    setup.skip().cancelSkip().assertShowsStep("Pilot")

    let window = setup.skip().confirmSkip()
    window.assertShowsQueue("logbook_consistency")
  }
}
