import Testing
import XCUIAutomation
import XCUITestKit

/// The About window and its Acknowledgements sheet.
@MainActor
struct AboutScreen {
  let app: XCUIApplication

  private var window: XCUIElement { app.windows["About LogTen Assistant"] }

  /// Fails the test unless the window shows the version and links to the website and the issue
  /// tracker.
  func assertShowsIdentityAndLinks(sourceLocation: SourceLocation = #_sourceLocation) async {
    await window.assertExists(sourceLocation: sourceLocation)
    await window.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "Version "))
      .firstMatch.assertExists(sourceLocation: sourceLocation)
    await app.descendant(id: "about.website").assertExists(sourceLocation: sourceLocation)
    await app.descendant(id: "about.reportIssue").assertExists(sourceLocation: sourceLocation)
  }

  /// Opens the Acknowledgements sheet.
  func openAcknowledgements() async {
    await app.descendant(id: "about.acknowledgements").assertExists().click()
    await app.descendant(id: "about.acknowledgements.done").assertExists()
  }

  /// Fails the test unless the Acknowledgements sheet lists its two sections.
  func assertAcknowledgementsSections(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.staticTexts["Swift Packages"].assertExists(sourceLocation: sourceLocation)
    await app.staticTexts["Data Sources"].assertExists(sourceLocation: sourceLocation)
  }
}
