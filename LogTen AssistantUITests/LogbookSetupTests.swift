import Testing
import XCUITestKit

/// The first-run sheet that asks for a logbook's settings before its first audit.
@MainActor
@Suite(.terminatesApp)
struct `Logbook setup` {
  @Test
  func `saves the choices when the steps are walked through and the audit started`() async {
    let setup = await LogbookSetupScreen.launchWithSampleLogbook()

    await setup.continue().assertShowsStep("Custom Fields")
    await setup.continue().assertShowsStep("Aircraft")
    await setup.setOthersFly("N529SF", on: true)
    await setup.continue().assertShowsStep("Places")
    await setup.setNotAirport("BERRYESSA", on: false)
    await setup.continue().assertShowsStep("Data Sources")
    await setup.back().assertShowsStep("Places")
    await setup.continue().syncFlySto()

    let window = await setup.startAudit()
    await window.assertShowsQueue("logbook_consistency")

    let settings = await window.openLogbookSettings()
    await settings.choosePage("aircraft").assertAircraftIgnoresUnmatched("N529SF", isOn: true)
    await settings.assertNonAirportPlaces(doNotInclude: "BERRYESSA")
  }

  @Test
  func `asks before skipping setup, then audits with the suggested settings`() async {
    let setup = await LogbookSetupScreen.launchWithSampleLogbook()

    await setup.skip().cancelSkip().assertShowsStep("Pilot")

    let window = await setup.skip().confirmSkip()
    await window.assertShowsQueue("logbook_consistency")
  }
}
