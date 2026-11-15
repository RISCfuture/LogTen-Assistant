import SwiftUI

@main
struct LogTenAssistantApp: App {
  @State private var library: LogbookLibrary
  @State private var updates: GitHubUpdates
  @State private var undoMenu = UndoMenuState()

  var body: some Scene {
    Window("Open Logbook", id: LogbookOpener.openWindowID) {
      OpenLogbookView()
        .modifier(OpensLaunchFixture())
        .modifier(AsksAboutCrashReports())
        .modifier(OpensRequestedLogbooks())
        .modifier(ProvidesLogbookOpener())
        .environment(library)
    }
    .defaultSize(width: 640, height: 400)
    .windowResizability(.contentSize)
    .restorationBehavior(.disabled)
    .defaultLaunchBehavior(LaunchEnvironment.isRunningForPreviews ? .suppressed : .automatic)
    .commands {
      LogbookCommands(library: library)
      UndoCommands(menu: undoMenu)
      AppInfoCommands(updates: updates)
    }

    WindowGroup(for: LogbookReference.self) { $reference in
      LogbookWindowRoot(reference: $reference)
        .modifier(AsksAboutCrashReports())
        .modifier(OpensRequestedLogbooks())
        .modifier(ProvidesLogbookOpener())
        .environment(library)
    }
    .defaultSize(LaunchEnvironment.logbookWindowSize ?? LogbookSplitView.defaultWindowSize)
    .restorationBehavior(LaunchEnvironment.logbookWindowSize == nil ? .automatic : .disabled)
    .defaultLaunchBehavior(.suppressed)

    Window("About LogTen Assistant", id: AboutWindow.id) {
      AboutView()
    }
    .windowResizability(.contentSize)
    .restorationBehavior(.disabled)
    .defaultLaunchBehavior(.suppressed)

    Settings {
      AppSettingsView(updates: updates)
    }
  }

  init() {
    SandboxContainerMigration.runOnce()
    _library = State(initialValue: LogbookLibrary())
    let updates = GitHubUpdates()
    _updates = State(initialValue: updates)
    guard LaunchEnvironment.allowsBackgroundNetworking else { return }
    CrashReporting.start()
    updates.startAutomaticChecks()
  }
}

/// A logbook window's root, which falls back to the Open view if it has no logbook.
private struct LogbookWindowRoot: View {
  @Binding var reference: LogbookReference?

  var body: some View {
    if let binding = Binding($reference) {
      LogbookWindow(reference: binding)
    } else {
      OpenLogbookView()
    }
  }
}

/// Opens the sample logbook named by the `-UITestFixture` launch argument, in debug builds. A name
/// that is no sample logbook opens a window that fails to load.
private struct OpensLaunchFixture: ViewModifier {
  private static let argumentName = "UITestFixture"

  @Environment(\.openLogbook)
  private var openLogbook

  func body(content: Content) -> some View {
    content.task {
      #if DEBUG
        guard let name = UserDefaults.standard.string(forKey: Self.argumentName) else { return }
        let reference =
          SampleLogbook(named: name) == nil
          ? LogbookReference(fixture: name, displayName: SampleLogbook.reference.displayName)
          : SampleLogbook.reference
        openLogbook?(.reference(reference))
      #endif
    }
  }
}
