import Testing
import XCUITestKit

@MainActor
@Suite(.terminatesApp)
struct `Violations page` {
  private static let flightsWithViolations = 4
  private static let uncheckedRules = 2

  @Test
  func `shows the sample logbook’s violations`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    await window.showViolations()
    await window.assertShowsViolations(onFlights: Self.flightsWithViolations)

    await window.selectFlight(withRegistration: "N529SF")
    await window.assertInspectorCites("14 CFR 61.58(a)(1)")

    await window.showRule("no_proficiency_check")
    await window.assertShowsViolations(onFlights: 1)
    let summary = await window.summary
    #expect(summary.contains("14 CFR 61.58"), "\(summary)")
  }

  @Test
  func `checks the rule that didn’t run once the missing field is mapped`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    await window.showViolations()
    await window.assertUncheckedRules(count: Self.uncheckedRules)

    let settings = await window.openSettingsForUncheckedRuleInPageBar("no_nVGCurrency")
    #expect(settings.page == "customFields")
    await settings.assertShowsFieldPicker(for: "night_vision_goggle_proficiency_check")
    await settings.mapField(role: "night_vision_goggle_proficiency_check", to: "Checkride").done()

    await window.assertUncheckedRules(count: 0)
  }

  @Test
  func `narrows violations to matching flights when searched`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()
    await window.showViolations()

    await window.search("N529SF")
    await window.assertShowsViolations(onFlights: 1)
    let summary = await window.summary
    #expect(summary.hasSuffix("on 1 flight"), "\(summary)")

    await window.search("ZZZZ")
    await window.assertShowsNoMatches()
    #expect(await window.summary == "No matches")
  }
}
