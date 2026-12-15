import Testing
import XCUIAutomation
import XCUITestKit

/// The Open Logbook window, shown at launch when no logbook window is restored.
@MainActor
struct OpenLogbookScreen {
  let app: XCUIApplication

  private var openDefaultButton: XCUIElement {
    app.buttons["openDefaultLogbookButton"]
  }

  /// Launches the app without restoring earlier windows, with crash reporting and update checks
  /// off, and waits for the Open Logbook window. Further launch arguments, such as an appearance,
  /// follow the standard ones.
  static func launch(extraArguments: [String] = []) async -> Self {
    let app = XCUIApplication()
    app.launchArguments += ["-ApplePersistenceIgnoreState", "YES", "-UITestRun", "YES"]
    app.launchArguments += extraArguments
    await app.launchAndWaitUntilReady { $0.buttons["openDefaultLogbookButton"] }
    return Self(app: app)
  }

  /// Fails the test unless the window offers to open LogTen's logbook.
  func assertOffersDefaultLogbook(sourceLocation: SourceLocation = #_sourceLocation) async {
    await openDefaultButton.assertExists(sourceLocation: sourceLocation)
  }

  /// Opens the app-wide Settings window with its shortcut.
  func openSettings() async -> AppSettingsScreen {
    app.typeKey(",", modifierFlags: .command)
    let settings = AppSettingsScreen(app: app)
    await settings.window.assertExists()
    return settings
  }

  /// Chooses About LogTen Assistant from the app menu.
  func openAbout() async -> AboutScreen {
    await app.clickMenuItem("About LogTen Assistant", in: "LogTen Assistant")
    return AboutScreen(app: app)
  }
}
