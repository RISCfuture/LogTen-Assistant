import os
import Diagnostics
import Foundation

/**
 Carries over what LogTen Assistant 1.0 kept in its sandbox container (logbook workspaces,
 downloaded FAA data, caches and preferences) the first time the app runs outside the sandbox.

 A folder is copied only when nothing is at its destination yet, and preferences fill only the
 keys that aren't set, so nothing current is overwritten. The container is left as it was.
 */
nonisolated enum SandboxContainerMigration {
  /// The folders carried over, relative to the user's Library folder.
  static let folders = [
    "Application Support/Logbooks",
    "Application Support/LogTen Assistant",
    "Caches/ADS-B",
    "Caches/Airmen"
  ]

  private static let completedKey = "migratedSandboxContainer"

  /// Carries over the container's contents once, unless the app runs sandboxed, in a preview or
  /// under tests.
  @MainActor
  static func runOnce() {
    let environment = ProcessInfo.processInfo.environment
    guard let bundleID = Bundle.main.bundleIdentifier,
      environment["APP_SANDBOX_CONTAINER_ID"] == nil,
      environment["XCTestConfigurationFilePath"] == nil,
      !LaunchEnvironment.isRunningForPreviews, !LaunchEnvironment.isRunningUITests,
      !UserDefaults.standard.bool(forKey: completedKey)
    else { return }
    let container = URL.homeDirectory.appending(
      path: "Library/Containers/\(bundleID)/Data/Library",
      directoryHint: .isDirectory
    )
    migrate(from: container, to: .libraryDirectory, defaults: .standard, domain: bundleID)
    UserDefaults.standard.set(true, forKey: completedKey)
  }

  /**
   Copies a container's folders and preferences.

   - Parameters:
     - container: The container's Library folder.
     - library: The Library folder to copy into.
     - defaults: The defaults to fill.
     - domain: The preferences domain, which names the container's preferences file.
   */
  static func migrate(from container: URL, to library: URL, defaults: UserDefaults, domain: String)
  {
    for folder in folders {
      copy(container.appending(path: folder), to: library.appending(path: folder))
    }
    let preferences = container.appending(path: "Preferences/\(domain).plist")
    guard let data = try? Data(contentsOf: preferences),
      let carried = try? unsafe PropertyListSerialization.propertyList(from: data, format: nil)
        as? [String: Any]
    else { return }
    let current = defaults.persistentDomain(forName: domain) ?? [:]
    defaults.setPersistentDomain(
      current.merging(carried) { current, _ in current },
      forName: domain
    )
  }

  private static func copy(_ source: URL, to destination: URL) {
    let files = FileManager.default
    guard files.fileExists(atPath: source.path), !files.fileExists(atPath: destination.path)
    else { return }
    do {
      try files.createDirectory(
        at: destination.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      try files.copyItem(at: source, to: destination)
    } catch {
      LogbookLog.workspace.error(
        "Couldn’t carry over \(source.lastPathComponent, privacy: .public) from the sandbox container: \(error.localizedDescription, privacy: .public)"
      )
    }
  }
}
