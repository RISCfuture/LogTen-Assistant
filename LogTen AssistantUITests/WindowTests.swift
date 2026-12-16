import Testing
import XCUITestKit

@MainActor
@Suite(.terminatesApp)
struct `Logbook window` {
  @Test
  func `moves between pages with View menu shortcuts while the inspector follows`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()

    window.pressPageShortcut("1")
    await DataSourcesScreen(app: window.app).assertShown()
    await window.assertInspectorButton(enabled: false)
    await window.assertMenuItem("Hide Inspector", in: "View", enabled: false)

    window.pressPageShortcut("2")
    await window.assertShowsQueue("logbook_consistency")
    let queue = window.reviewQueue("logbook_consistency")
    await queue.assertInspector(isShown: true)

    window.pressPageShortcut("7")
    await window.assertShowsViolationsTable()

    window.pressPageShortcut("2")
    await window.toggleInspector()
    await queue.assertInspector(isShown: false)
    await window.assertMenuItem("Show Inspector", in: "View", enabled: true)

    window.toggleInspectorWithShortcut()
    await queue.assertInspector(isShown: true)
    await window.assertMenuItem("Hide Inspector", in: "View", enabled: true)
  }

  @Test
  func `disables window commands while a sheet is up`() async {
    let window = await LogbookWindowScreen.launchWithSampleLogbook()

    let settings = await window.openLogbookSettings()
    await window.assertMenuItem("Run Audit", in: "Audit", enabled: false)
    await window.assertMenuItem("Logbook Settings…", in: "Audit", enabled: false)
    await window.assertMenuItem("Data Sources", in: "View", enabled: false)
    await window.assertMenuItem("Find…", in: "Edit", enabled: false)

    await settings.cancel()
    await window.assertMenuItem("Run Audit", in: "Audit", enabled: true)
    await window.assertMenuItem("Logbook Settings…", in: "Audit", enabled: true)
    await window.assertMenuItem("Data Sources", in: "View", enabled: true)
    await window.assertMenuItem("Find…", in: "Edit", enabled: true)
  }
}
