import Testing
import XCUITestKit

/// Edits to the sample logbook's settings and the audit they trigger.
@MainActor
@Suite(.terminatesApp)
struct `Logbook settings` {
  private static let proficiencyCheck = "no_proficiency_check"
  private static let flightsWithViolations = 4
  private static let allViolationsSummary = "8 violations on 4 flights"
  private static let withoutProficiencySummary = "7 violations on 4 flights"

  @Test
  func `turns a rule off, then back on through its remedy`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    await window.showViolations()
    await window.assertShowsViolations(onFlights: Self.flightsWithViolations)
    await window.assertSummary(Self.allViolationsSummary)

    let rules = await window.openLogbookSettings().choosePage("rules")
    await rules.setRule(Self.proficiencyCheck, on: false).done()
    await window.showRule(Self.proficiencyCheck)
    await window.assertRuleNotChecked(offering: "Turn On Rule…")
    await window.showViolations()
    await window.assertSummary(Self.withoutProficiencySummary)

    await window.showRule(Self.proficiencyCheck)
    let settings = await window.openSettingsForUncheckedRule()
    #expect(settings.page == "rules")
    await settings.assertRule(Self.proficiencyCheck, isOn: false)
    await settings.setRule(Self.proficiencyCheck, on: true).done()

    await window.assertShowsViolations(onFlights: 1)
    await window.assertRuleChecked()
    await window.showViolations()
    await window.assertShowsViolations(onFlights: Self.flightsWithViolations)
    await window.assertSummary(Self.allViolationsSummary)
  }

  @Test
  func `discards edits on cancel`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    let rules = await window.openLogbookSettings().choosePage("rules")
    await rules.setRule(Self.proficiencyCheck, on: false).cancel()

    let reopened = await window.openLogbookSettings().choosePage("rules")
    await reopened.assertRule(Self.proficiencyCheck, isOn: true)
  }

  @Test
  func `sends IFR currency to the pilot profile when the instrument rating is removed`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    await window.showRule("no_iFRCurrency")
    await window.assertShowsLimitations()

    let pilot = await window.openLogbookSettings()
    await pilot.setAirplaneInstrumentRating(on: false).done()
    await window.assertRuleNotChecked(offering: "Edit Pilot Profile…")
    #expect(await window.openSettingsForUncheckedRule().page == "pilot")
  }

  @Test
  func `removes the findings of a consistency check that is switched off`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    let times = await window.showChecks("times")
    #expect(times.rowCount == 1)
    await window.assertSummary("1 of 1 to review")

    let rules = await window.openLogbookSettings().choosePage("rules")
    let settings = await rules.expandChecks("times")
    await settings.setRule("seat_time", on: false).done()

    await times.assertShowsNoTable()
    await window.assertSummary("No findings")
  }
}
