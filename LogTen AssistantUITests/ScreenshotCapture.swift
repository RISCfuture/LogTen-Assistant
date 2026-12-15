import AppKit
import Foundation
import Testing
import XCUIAutomation

/// The appearance a screenshot run pins the app to.
enum ScreenshotAppearance: CaseIterable {
  case light
  case dark

  /// The size of the logbook window in the published images.
  static let windowSize = CGSize(width: 1100, height: 700)

  /// The launch arguments that pin the app's appearance.
  var launchArguments: [String] {
    switch self {
      case .light: ["-NSRequiresAquaSystemAppearance", "YES"]
      case .dark: ["-AppleInterfaceStyle", "Dark"]
    }
  }

  /// The launch arguments for a run in this appearance.
  var captureArguments: [String] { Self.windowSize.logbookWindowSizeArguments + launchArguments }

  /// The name an image is filed under: the light one is the slug itself, and the dark one is that
  /// slug with a `-dark` suffix, which is how the Help pages and the site pair their images.
  func slug(_ name: String) -> String {
    switch self {
      case .light: name
      case .dark: "\(name)-dark"
    }
  }
}

/// Whether this Mac draws the app the way the published images are drawn.
enum ScreenshotPreconditions {
  /// The first requirement this Mac fails, for the skip message to name; `nil` when it meets
  /// them all.
  static var unmetRequirement: String? {
    let workspace = NSWorkspace.shared
    let requirements: [(name: String, isMet: Bool)] = [
      ("a 2× Retina display as the main display", NSScreen.main?.backingScaleFactor == 2),
      (
        "the multicolour accent colour",
        UserDefaults.standard.object(forKey: "AppleAccentColor") == nil
      ),
      ("Reduce Transparency off", !workspace.accessibilityDisplayShouldReduceTransparency),
      ("Increase Contrast off", !workspace.accessibilityDisplayShouldIncreaseContrast),
      ("Reduce Motion off", !workspace.accessibilityDisplayShouldReduceMotion)
    ]
    return requirements.first { !$0.isMet }?.name
  }
}

/// A screenshot failure that ends the run, since the images after it would be taken from a
/// state the capture no longer trusts.
enum ScreenshotError: Error, CustomStringConvertible {
  case notASlug(String)
  case notAnImage
  case missing(String)
  case regionOutsideCapture(CGRect)
  case neverSettled(String)

  var description: String {
    switch self {
      case .notASlug(let slug): "“\(slug)” is not a bare slug"
      case .notAnImage: "The capture is not an image"
      case .missing(let element): "The element to capture is not on screen: \(element)"
      case .regionOutsideCapture(let region): "The region \(region) is not inside the capture"
      case .neverSettled(let element): "The element never stopped changing: \(element)"
    }
  }
}

/// What a screenshot suite needs to capture elements and attach them to the run.
protocol ScreenshotCapturing {}

extension ScreenshotCapturing {
  /// How long to wait between the two captures a stability check compares.
  private static var settleInterval: TimeInterval { 0.4 }

  /// How many comparisons to make before calling an element unsettled.
  private static var settleAttempts: Int { 15 }

  /**
   Attaches a capture of an element to the test's result bundle under a slug.

   The capture waits until two captures in a row are byte-identical, so a scrollbar fading out or
   a sheet finishing its slide never ends up in an image. The attachment is kept even though the
   test passes, which is how `Scripts/export-screenshots.sh` finds it.

   - Parameters:
     - slug: A name of lowercase letters, digits and hyphens.
     - element: The window, sheet or other element to capture.
     - region: The part of the element to keep, in points from its top-left corner, or `nil` for
       all of it.
   - Throws: A ``ScreenshotError`` when the slug is malformed, the element is not on screen or it
     never settles.
   */
  @MainActor
  func capture(_ slug: String, of element: XCUIElement, region: CGRect? = nil) async throws {
    guard slug.range(of: "^[a-z0-9-]+$", options: .regularExpression) != nil else {
      throw ScreenshotError.notASlug(slug)
    }
    guard element.exists else { throw ScreenshotError.missing("\(element)") }
    var png = try await settledCapture(of: element)
    if let region { png = try cropped(png, to: region, framedBy: element.frame) }
    Attachment.record(png, named: "\(slug).png")
  }

  /// Moves the pointer off an element, so no hover state shows in what is captured of it.
  @MainActor
  func parkPointer(beside element: XCUIElement) {
    element.coordinate(withNormalizedOffset: CGVector(dx: 1.05, dy: 0.5)).hover()
  }

  private func cropped(_ png: Data, to region: CGRect, framedBy frame: CGRect) throws -> Data {
    guard let image = NSBitmapImageRep(data: png), let cgImage = image.cgImage else {
      throw ScreenshotError.notAnImage
    }
    let scale = CGFloat(cgImage.width) / frame.width
    let pixels = CGRect(
      x: region.minX * scale,
      y: region.minY * scale,
      width: region.width * scale,
      height: region.height * scale
    )
    guard let part = cgImage.cropping(to: pixels),
      let data = NSBitmapImageRep(cgImage: part).representation(using: .png, properties: [:])
    else { throw ScreenshotError.regionOutsideCapture(region) }
    return data
  }

  @MainActor
  private func settledCapture(of element: XCUIElement) async throws -> Data {
    var previous = element.screenshot().pngRepresentation
    for _ in 0..<Self.settleAttempts {
      try await Task.sleep(for: .seconds(Self.settleInterval))
      let current = element.screenshot().pngRepresentation
      if current == previous { return current }
      previous = current
    }
    throw ScreenshotError.neverSettled("\(element)")
  }
}
