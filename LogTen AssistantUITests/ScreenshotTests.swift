import XCTest
import XCUITestKit

/**
 Captures the images the Help book and the website show, so they are a build product of the app
 rather than pictures someone retakes by hand.

 Not part of an ordinary test run: it skips unless `CAPTURE_SCREENSHOTS=1` reaches the runner,
 which `fastlane screenshots` arranges with a `TEST_RUNNER_` environment variable. A Mac whose display or accessibility settings would change what is drawn skips the whole class
 rather than quietly producing different images.

 Every image is taken twice, once per appearance, and attached under a slug that
 `Scripts/export-screenshots.sh` maps to the files the pages reference.
 */
final class ScreenshotTests: XCTestCase {
  /// The review queue row of the sample's Seat Time finding, which the window and the inspector
  /// show selected.
  private static let seatTimeRow = 1

  override func setUpWithError() throws {
    continueAfterFailure = false
    try XCTSkipUnless(
      ProcessInfo.processInfo.environment["CAPTURE_SCREENSHOTS"] == "1",
      "Screenshots are taken by `fastlane screenshots`, not by an ordinary test run."
    )
    if let unmet = ScreenshotPreconditions.unmetRequirement {
      throw XCTSkip("Screenshots need a capture-ready Mac: \(unmet).")
    }
  }

  @MainActor
  func testCapturesLightAppearance() { captureEverything(in: .light) }

  @MainActor
  func testCapturesDarkAppearance() { captureEverything(in: .dark) }

  /// Every image, with one launch for each window or sheet that the others can't be taken from.
  @MainActor
  private func captureEverything(in appearance: ScreenshotAppearance) {
    captureLogbookWindow(in: appearance)
    captureLogbookSettings(in: appearance)
    captureSetup(in: appearance)
    captureAppSettings(in: appearance)
  }

  /// The logbook window's pages and inspector, then the Apply sheet's first two steps, in one
  /// launch of the sample logbook.
  @MainActor
  private func captureLogbookWindow(in appearance: ScreenshotAppearance) {
    let window = LogbookWindowScreen.launchWithSampleLogbook(
      windowSize: ScreenshotAppearance.windowSize,
      extraArguments: appearance.launchArguments
    )
    let frame = window.logbookWindow
    _ = window.showQueue("logbook_consistency").selectRow(Self.seatTimeRow)

    parkPointer(beside: frame)
    capture(appearance.slug("logbook-window"), of: frame)
    capture(
      appearance.slug("finding-inspector"),
      of: frame,
      region: window.inspectorColumn(in: frame)
    )

    window.showViolations()
    capture(appearance.slug("violations"), of: frame)

    _ = window.showDataSources()
    capture(appearance.slug("data-sources"), of: frame)

    let queue = window.showQueue("logbook_consistency").selectRow(Self.seatTimeRow)
    queue.chooseCorrection(0).markForCorrection()
    let review = window.showApproved().applyApprovedFixesFromToolbar()
    capture(appearance.slug("apply-review"), of: window.sheet)
    _ = review.continueToBackUp()
    capture(appearance.slug("apply-backup"), of: window.sheet)
    window.app.terminate()
  }

  /// The Logbook Settings sheet's Pilot and Rules pages.
  @MainActor
  private func captureLogbookSettings(in appearance: ScreenshotAppearance) {
    let window = LogbookWindowScreen.launchWithSampleLogbook(
      windowSize: ScreenshotAppearance.windowSize,
      extraArguments: appearance.launchArguments
    )
    let settings = window.openLogbookSettings()
    parkPointer(beside: window.logbookWindow)
    capture(appearance.slug("logbook-settings"), of: window.sheet)

    settings.choosePage("rules")
    capture(appearance.slug("logbook-rules"), of: window.sheet)
    window.app.terminate()
  }

  /// The Aircraft step of Logbook Setup.
  @MainActor
  private func captureSetup(in appearance: ScreenshotAppearance) {
    let setup = LogbookSetupScreen.launchWithSampleLogbook(
      extraArguments: appearance.captureArguments
    )
    setup.continue().continue().assertShowsStep("Aircraft")
    parkPointer(beside: setup.sheet)
    capture(appearance.slug("setup-aircraft"), of: setup.sheet)
    setup.app.terminate()
  }

  /// The app-wide Settings window, on its Accounts tab with FlySto set up.
  @MainActor
  private func captureAppSettings(in appearance: ScreenshotAppearance) {
    let open = OpenLogbookScreen.launch(
      extraArguments: ["-UITestStubs", "flysto"] + appearance.captureArguments
    )
    let settings = open.openSettings().showAccounts()
    parkPointer(beside: settings.window)
    capture(appearance.slug("app-settings"), of: settings.window)
    open.app.terminate()
  }
}
