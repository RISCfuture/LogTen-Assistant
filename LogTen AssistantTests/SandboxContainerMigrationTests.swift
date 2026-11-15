import Foundation
import Testing

@testable import LogTen_Assistant

struct SandboxContainerMigrationTests {
  private let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
  private let domain = "SandboxContainerMigrationTests-\(UUID().uuidString)"

  @Test
  func copiesOnlyWhatIsMissingAndKeepsCurrentSettings() throws {
    let container = root.appending(path: "Container")
    let library = root.appending(path: "Library")
    try write("old workspace", to: container.appending(path: "Application Support/Logbooks/a"))
    try write("old traces", to: container.appending(path: "Caches/ADS-B/t"))
    try write("current traces", to: library.appending(path: "Caches/ADS-B/t"))
    try write(
      ["recents": "old", "writerMode": "record"],
      to: container.appending(path: "Preferences/\(domain).plist")
    )
    let defaults = try #require(UserDefaults(suiteName: domain))
    defaults.set("send", forKey: "writerMode")
    defer {
      defaults.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: root)
    }

    SandboxContainerMigration.migrate(
      from: container,
      to: library,
      defaults: defaults,
      domain: domain
    )

    #expect(
      try text(at: library.appending(path: "Application Support/Logbooks/a")) == "old workspace"
    )
    #expect(try text(at: library.appending(path: "Caches/ADS-B/t")) == "current traces")
    #expect(defaults.string(forKey: "recents") == "old")
    #expect(defaults.string(forKey: "writerMode") == "send")
  }

  private func write(_ text: String, to file: URL) throws {
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    try text.write(to: file, atomically: true, encoding: .utf8)
  }

  private func write(_ preferences: [String: String], to file: URL) throws {
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    try PropertyListSerialization.data(fromPropertyList: preferences, format: .xml, options: 0)
      .write(to: file)
  }

  private func text(at file: URL) throws -> String {
    try String(contentsOf: file, encoding: .utf8)
  }
}
