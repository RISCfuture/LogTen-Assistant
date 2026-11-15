import AppKit
import AuditWorkflow
import LogbookModel
import LogbookStore
import SwiftUI

/**
 A floating panel over LogTen that lists what to change in an entry, so the user can copy values
 into LogTen without leaving it.

 The panel doesn't activate LogTen Assistant, so clicking in it leaves LogTen in front. It
 closes when any app other than LogTen comes forward. Only one panel is open at a time.
 */
@MainActor
final class LogTenEditOverlay: NSObject, NSWindowDelegate {
  private static let size = NSSize(width: 400, height: 460)
  private static let screenMargin: CGFloat = 16

  private var panel: NSPanel?
  private var activationObserver: (any NSObjectProtocol)?

  /// Whether the panel is open.
  var isShown: Bool { panel != nil }

  private static func makePanel<Content: View>(title: String, content: Content) -> NSPanel {
    let panel = NSPanel(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.title = title
    panel.level = .floating
    panel.hidesOnDeactivate = false
    panel.becomesKeyOnlyIfNeeded = true
    panel.isReleasedWhenClosed = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.contentView = NSHostingView(rootView: content)
    return panel
  }

  /// The panel's origin at the top-trailing corner of LogTen's window, or of the main screen
  /// when LogTen's window can't be read.
  private static func topTrailingOrigin(of panel: NSPanel) -> NSPoint {
    let screen = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
    let area = logTenWindowFrame() ?? screen
    return NSPoint(
      x: area.maxX - panel.frame.width - screenMargin,
      y: area.maxY - panel.frame.height - screenMargin
    )
  }

  /// LogTen's main window in screen coordinates, whose origin is the bottom left of the primary
  /// display, unlike the Accessibility API's.
  private static func logTenWindowFrame() -> NSRect? {
    guard let primary = NSScreen.screens.first,
      let app = NSRunningApplication.runningApplications(
        withBundleIdentifier: LogTenModel.bundleIdentifier
      ).first,
      let frame = LogTenWindow(processIdentifier: app.processIdentifier)?.frame
    else { return nil }
    return NSRect(
      x: frame.minX,
      y: primary.frame.height - frame.maxY,
      width: frame.width,
      height: frame.height
    )
  }

  /// Opens the panel with some content, replacing the one already open.
  func show<Content: View>(title: String, content: Content) {
    close()
    let panel = Self.makePanel(title: title, content: content)
    panel.delegate = self
    panel.setFrameOrigin(Self.topTrailingOrigin(of: panel))
    panel.orderFrontRegardless()
    self.panel = panel
    observeActivations()
  }

  /// Closes the panel, if it is open.
  func close() {
    panel?.close()
  }

  func windowWillClose(_: Notification) {
    stopObservingActivations()
    panel?.delegate = nil
    panel = nil
  }

  private func observeActivations() {
    activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification,
      object: nil,
      queue: .main
    ) { [weak self] notification in
      let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
      let bundleIdentifier = (app as? NSRunningApplication)?.bundleIdentifier
      MainActor.assumeIsolated { self?.closeUnlessLogTen(bundleIdentifier) }
    }
  }

  private func stopObservingActivations() {
    activationObserver.map(NSWorkspace.shared.notificationCenter.removeObserver)
    activationObserver = nil
  }

  private func closeUnlessLogTen(_ bundleIdentifier: String?) {
    if bundleIdentifier != LogTenModel.bundleIdentifier { close() }
  }
}

/// The content of the Edit in LogTen panel: the entry's name and what to change in it.
struct LogTenEditOverlayContent: View {
  let heading: String
  let entry: HandFixList.Entry
  let customFields: [CustomFieldDefinition]

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(heading)
          .font(.headline)
        HandFixFlightActions(entry: entry, cleared: nil, customFields: customFields)
      }
      .padding()
    }
    .accessibilityIdentifier("apply.editOverlay")
  }
}
