import AppKit
import XCTest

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

extension XCTestCase {
  /// How long to wait between the two captures a stability check compares.
  private static let settleInterval: TimeInterval = 0.4

  /// How many comparisons to make before calling an element unsettled.
  private static let settleAttempts = 15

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
   */
  @MainActor
  func capture(_ slug: String, of element: XCUIElement, region: CGRect? = nil) {
    XCTAssertNotNil(
      slug.range(of: "^[a-z0-9-]+$", options: .regularExpression),
      "“\(slug)” is not a bare slug"
    )
    var png = settledCapture(of: element)
    if let region { png = cropped(png, to: region, framedBy: element.frame) }
    let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
    attachment.name = slug
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  /// Moves the pointer off an element, so no hover state shows in what is captured of it.
  @MainActor
  func parkPointer(beside element: XCUIElement) {
    element.coordinate(withNormalizedOffset: CGVector(dx: 1.05, dy: 0.5)).hover()
  }

  private func cropped(_ png: Data, to region: CGRect, framedBy frame: CGRect) -> Data {
    guard let image = NSBitmapImageRep(data: png), let cgImage = image.cgImage else {
      XCTFail("The capture is not an image")
      return png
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
    else {
      XCTFail("The region \(region) is not inside the capture")
      return png
    }
    return data
  }

  @MainActor
  private func settledCapture(of element: XCUIElement) -> Data {
    var previous = element.screenshot().pngRepresentation
    for _ in 0..<Self.settleAttempts {
      RunLoop.current.run(until: .now.addingTimeInterval(Self.settleInterval))
      let current = element.screenshot().pngRepresentation
      if current == previous { return current }
      previous = current
    }
    XCTFail("The element never stopped changing: \(element)")
    return previous
  }
}
