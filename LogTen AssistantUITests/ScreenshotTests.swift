import Foundation
import Testing
import XCUIAutomation
import XCUITestKit

/**
 Captures the images the Help book and the website show, so they are a build product of the app
 rather than pictures someone retakes by hand.

 Not part of an ordinary test run: it skips unless `CAPTURE_SCREENSHOTS=1` reaches the runner,
 which `fastlane screenshots` arranges with a `TEST_RUNNER_` environment variable. A Mac whose
 display or accessibility settings would change what is drawn skips the whole suite rather than
 quietly producing different images.

 Every image is taken twice, once per appearance, and attached under a slug that
 `Scripts/export-screenshots.sh` maps to the files the pages reference.
 */
@MainActor
struct Screenshots: ScreenshotCapturing {
  /// The review queue row of the sample's Seat Time finding, which the window and the inspector
  /// show selected.
  private static let seatTimeRow = 1

  init() throws {
    guard ProcessInfo.processInfo.environment["CAPTURE_SCREENSHOTS"] == "1" else {
      try Test.cancel(
        "Screenshots are taken by `fastlane screenshots`, not by an ordinary test run."
      )
    }
    if let unmet = ScreenshotPreconditions.unmetRequirement {
      try Test.cancel("Screenshots need a capture-ready Mac: \(unmet).")
    }
  }

  @Test
  func `captures the light appearance`() async throws { try await captureEverything(in: .light) }

  @Test
  func `captures the dark appearance`() async throws { try await captureEverything(in: .dark) }

  /// Every image, with one launch for each window or sheet that the others can't be taken from.
  private func captureEverything(in appearance: ScreenshotAppearance) async throws {
    try await captureLogbookWindow(in: appearance)
    try await captureLogbookSettings(in: appearance)
    try await captureSetup(in: appearance)
    try await captureAppSettings(in: appearance)
  }

  /// The logbook window's pages and inspector, then the Apply sheet's first two steps, in one
  /// launch of the sample logbook.
  private func captureLogbookWindow(in appearance: ScreenshotAppearance) async throws {
    let window = await LogbookWindowScreen.launchWithSampleLogbook(
      windowSize: ScreenshotAppearance.windowSize,
      extraArguments: appearance.launchArguments
    )
    let frame = window.logbookWindow
    _ = await window.showQueue("logbook_consistency").selectRow(Self.seatTimeRow)

    parkPointer(beside: frame)
    try await capture(appearance.slug("logbook-window"), of: frame)
    try await capture(
      appearance.slug("finding-inspector"),
      of: frame,
      region: window.inspectorColumn(in: frame)
    )

    await window.showViolations()
    try await capture(appearance.slug("violations"), of: frame)

    _ = await window.showDataSources()
    try await capture(appearance.slug("data-sources"), of: frame)

    let queue = await window.showQueue("logbook_consistency").selectRow(Self.seatTimeRow)
    await queue.chooseCorrection(0).fix()
    let review = await window.showApproved().applyApprovedFixesFromToolbar()
    try await capture(appearance.slug("apply-review"), of: window.sheet)
    _ = await review.continueToBackUp()
    try await capture(appearance.slug("apply-backup"), of: window.sheet)
    window.app.terminate()
  }

  /// The Logbook Settings sheet's Pilot and Rules pages.
  private func captureLogbookSettings(in appearance: ScreenshotAppearance) async throws {
    let window = await LogbookWindowScreen.launchWithSampleLogbook(
      windowSize: ScreenshotAppearance.windowSize,
      extraArguments: appearance.launchArguments
    )
    let settings = await window.openLogbookSettings()
    parkPointer(beside: window.logbookWindow)
    try await capture(appearance.slug("logbook-settings"), of: window.sheet)

    await settings.choosePage("rules")
    try await capture(appearance.slug("logbook-rules"), of: window.sheet)
    window.app.terminate()
  }

  /// The Aircraft step of Logbook Setup.
  private func captureSetup(in appearance: ScreenshotAppearance) async throws {
    let setup = await LogbookSetupScreen.launchWithSampleLogbook(
      extraArguments: appearance.captureArguments
    )
    await setup.continue().continue().assertShowsStep("Aircraft")
    parkPointer(beside: setup.sheet)
    try await capture(appearance.slug("setup-aircraft"), of: setup.sheet)
    setup.app.terminate()
  }

  /// The app-wide Settings window, on its Accounts tab with FlySto set up.
  private func captureAppSettings(in appearance: ScreenshotAppearance) async throws {
    let open = await OpenLogbookScreen.launch(
      extraArguments: ["-UITestStubs", "flysto"] + appearance.captureArguments
    )
    let settings = await open.openSettings().showAccounts()
    parkPointer(beside: settings.window)
    try await capture(appearance.slug("app-settings"), of: settings.window)
    open.app.terminate()
  }
}
