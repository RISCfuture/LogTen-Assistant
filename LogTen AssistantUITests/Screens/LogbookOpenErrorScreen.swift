import Testing
import XCUIAutomation
import XCUITestKit

/// A logbook window that couldn't open its logbook.
@MainActor
struct LogbookOpenErrorScreen {
  let app: XCUIApplication

  private var retryButton: XCUIElement { app.buttons["retryOpenButton"] }

  /// Launches the app with a sample logbook that doesn't exist, so its window fails to open,
  /// and waits for the window's Try Again button.
  static func launch(extraArguments: [String] = []) async -> Self {
    let app = XCUIApplication()
    app.launchArguments += ["-ApplePersistenceIgnoreState", "YES", "-UITestFixture", "missing"]
    app.launchArguments += extraArguments
    await app.launchAndWaitUntilReady { $0.buttons["retryOpenButton"] }
    return Self(app: app)
  }

  /// Fails the test unless the window says it couldn't open the logbook and gives the reason.
  func assertExplainsTheFailure(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.staticTexts["Couldn’t open the logbook."].assertExists(sourceLocation: sourceLocation)
    await app.staticTexts["There’s no sample logbook named “missing”."]
      .assertExists(sourceLocation: sourceLocation)
  }

  /// Fails the test unless the logbook's sidebar isn't showing.
  func assertShowsNoLogbook(sourceLocation: SourceLocation = #_sourceLocation) async {
    await app.descendant(id: "sidebar.violations").assertHidden(sourceLocation: sourceLocation)
  }

  /// Clicks Try Again, which fails the same way, and waits for the window to settle on the
  /// failure again.
  func tryAgain(sourceLocation: SourceLocation = #_sourceLocation) async {
    await retryButton.assertExists(sourceLocation: sourceLocation).click()
    await retryButton.assertExists(sourceLocation: sourceLocation)
  }
}
