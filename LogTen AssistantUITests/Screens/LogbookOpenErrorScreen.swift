import XCTest
import XCUITestKit

/// A logbook window that couldn't open its logbook.
@MainActor
struct LogbookOpenErrorScreen {
  let app: XCUIApplication

  private var retryButton: XCUIElement { app.buttons["retryOpenButton"] }

  /// Launches the app with a sample logbook that doesn't exist, so its window fails to open,
  /// and waits for the window's Try Again button.
  static func launch(extraArguments: [String] = []) -> Self {
    let app = XCUIApplication()
    app.launchArguments += ["-ApplePersistenceIgnoreState", "YES", "-UITestFixture", "missing"]
    app.launchArguments += extraArguments
    app.launchAndWaitUntilReady { $0.buttons["retryOpenButton"] }
    return Self(app: app)
  }

  /// Fails the test unless the window says it couldn't open the logbook and gives the reason.
  func assertExplainsTheFailure(file: StaticString = #filePath, line: UInt = #line) {
    app.staticTexts["Couldn’t open the logbook."].assertExists(file: file, line: line)
    app.staticTexts["There’s no sample logbook named “missing”."]
      .assertExists(file: file, line: line)
  }

  /// Fails the test unless the logbook's sidebar isn't showing.
  func assertShowsNoLogbook(file: StaticString = #filePath, line: UInt = #line) {
    app.descendant(id: "sidebar.violations").assertHidden(file: file, line: line)
  }

  /// Clicks Try Again, which fails the same way, and waits for the window to settle on the
  /// failure again.
  func tryAgain(file: StaticString = #filePath, line: UInt = #line) {
    retryButton.assertExists(file: file, line: line).click()
    retryButton.assertExists(file: file, line: line)
  }
}
