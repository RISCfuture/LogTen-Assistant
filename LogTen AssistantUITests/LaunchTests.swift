import Testing
import XCUITestKit

@MainActor
@Suite(.terminatesApp)
struct `Launch` {
  @Test
  func `launches to the Open Logbook window`() async {
    let screen = await OpenLogbookScreen.launch()
    await screen.assertOffersDefaultLogbook()
  }

  @Test
  func `opens the acknowledgements from the About window`() async {
    let about = await OpenLogbookScreen.launch().openAbout()
    await about.assertShowsIdentityAndLinks()

    await about.openAcknowledgements()
    await about.assertAcknowledgementsSections()
  }
}
