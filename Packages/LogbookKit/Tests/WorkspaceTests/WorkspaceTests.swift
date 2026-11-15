import Foundation
import GRDB
import LogbookModel
import LogbookTestSupport
import Testing
import Workspace

@Suite
struct `Workspace documents` {
  private let root: TemporaryDirectory
  private let storeUUID = UUID()

  init() throws {
    root = try TemporaryDirectory()
  }

  private func openWorkspace() throws -> Workspace {
    try Workspace(storeUUID: storeUUID, root: root.url)
  }

  @Test
  func `keeps a folder per logbook`() throws {
    let workspace = try openWorkspace()
    #expect(workspace.directory.lastPathComponent == storeUUID.uuidString)
    #expect(
      FileManager.default.fileExists(
        atPath: workspace.directory.appending(path: Workspace.databaseFileName).path(
          percentEncoded: false
        )
      )
    )
  }

  @Test
  func `stores, replaces and deletes documents by collection and identifier`() async throws {
    let workspace = try openWorkspace()
    try await workspace.save([Note(id: "b", text: "second"), Note(id: "a", text: "first")])
    try await workspace.save(Tag(id: "a"))
    let created = try #require(try await workspace.modificationDate(of: Note.self, id: "b"))
    try await Task.sleep(for: .milliseconds(5))
    try await workspace.save(Note(id: "b", text: "revised"))
    let revised = try #require(try await workspace.modificationDate(of: Note.self, id: "b"))
    #expect(revised > created)

    #expect(
      try await workspace.documents(Note.self) == [
        Note(id: "a", text: "first"), Note(id: "b", text: "revised")
      ]
    )
    #expect(try await workspace.document(Tag.self, id: "a") == Tag(id: "a"))

    try await workspace.deleteDocument(Note.self, id: "a")
    #expect(try await workspace.document(Note.self, id: "a") == nil)
    #expect(try await workspace.documents(Tag.self).count == 1)

    try await workspace.deleteDocuments(Note.self)
    #expect(try await workspace.documents(Note.self).isEmpty)
  }

  @Test
  func `keeps documents and settings across reopening`() async throws {
    var settings = LogbookSettings()
    settings.pilot.typeRatings = ["SF50"]
    settings.rules.disabledRules = [RuleID(rawValue: "duplicate_flight")]

    let first = try openWorkspace()
    #expect(try await first.settings() == LogbookSettings())
    #expect(try await first.savedSettings() == nil)
    try await first.save(settings)
    try await first.save(Note(id: "a", text: "kept"))

    let reopened = try openWorkspace()
    #expect(try await reopened.settings() == settings)
    #expect(try await reopened.savedSettings() == settings)
    #expect(try await reopened.document(Note.self, id: "a")?.text == "kept")
    #expect(try await reopened.modificationDate(of: Note.self, id: "a") != nil)
  }

  @Test
  func `names snapshot folders by timestamp inside the snapshots folder`() throws {
    let workspace = try openWorkspace()

    let folder = workspace.snapshotDirectory(for: Date(timeIntervalSinceReferenceDate: 800_000_000))

    #expect(folder.deletingLastPathComponent() == workspace.snapshotsDirectory)
    #expect(folder.lastPathComponent.hasPrefix("2026-05-09T061320.000-"))
  }

  @Test
  func `refuses a document saved in a newer format and skips one older than it reads`()
    async throws
  {
    let workspace = try openWorkspace()
    try await workspace.save(NewerNote(id: "a"))
    try await workspace.save(Note(id: "b", text: "old"))

    let failure = await #expect(throws: WorkspaceFailure.self) {
      try await workspace.document(Note.self, id: "a")
    }
    #expect(failure == .documentFromNewerFormat(collection: "notes", version: 2))
    #expect(try await workspace.document(NewerNote.self, id: "b") == nil)
  }

  @Test
  func `reads a stored document that has no format version`() async throws {
    let workspace = try openWorkspace()
    try await workspace.save(Note(id: "a", text: "old"))
    let pool = try DatabasePool(
      path: workspace.directory.appending(path: Workspace.databaseFileName).path(
        percentEncoded: false
      )
    )
    try await pool.write {
      try $0.execute(
        sql: "UPDATE documents SET json = ? WHERE id = 'a'",
        arguments: [Data(#"{"id":"a","text":"old"}"#.utf8)]
      )
    }

    #expect(try await workspace.document(Note.self, id: "a")?.text == "old")
  }

  @Test
  func `refuses a database migrated by a newer build without changing it`() async throws {
    let workspace = try openWorkspace()
    let path = workspace.directory.appending(path: Workspace.databaseFileName).path(
      percentEncoded: false
    )
    let pool = try DatabasePool(path: path)
    try await pool.write {
      try $0.execute(sql: "INSERT INTO grdb_migrations (identifier) VALUES ('from-the-future')")
    }

    let failure = #expect(throws: WorkspaceFailure.self) { try openWorkspace() }
    #expect(failure == .schemaFromNewerBuild)
  }

  private struct NewerNote: WorkspaceDocument, Equatable {
    static let collection = "notes"
    static let formatVersion = 2
    static let oldestReadableFormatVersion = 2

    var id: String

    var documentID: String { id }
  }

  private struct Note: WorkspaceDocument, Equatable {
    static let collection = "notes"

    var id: String
    var text: String

    var documentID: String { id }
  }

  private struct Tag: WorkspaceDocument, Equatable {
    static let collection = "tags"

    var id: String

    var documentID: String { id }
  }
}
