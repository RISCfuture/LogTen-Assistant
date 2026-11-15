import os
import Diagnostics
public import Corrections
public import FlightSources
public import Foundation
public import Review
public import Workspace

/// The decisions saved for a logbook, with the run they were made against.
public struct ReviewState: WorkspaceDocument {
  /// The collection review state is stored in.
  public static let collection = "review"

  /// Version 2.
  public static let formatVersion = 2

  /// Version 2; decisions saved by earlier versions name findings this version doesn't produce.
  public static let oldestReadableFormatVersion = 2

  private static let currentID = "current"

  /// The run the decisions were made against.
  public var audit: ReviewedAudit

  /// The decisions.
  public var decisions: [ReviewRecord]

  public var documentID: String { Self.currentID }

  /// Creates review state.
  public init(audit: ReviewedAudit, decisions: [ReviewRecord]) {
    self.audit = audit
    self.decisions = decisions
  }

  /// Loads the saved state from a workspace.
  public static func load(from workspace: Workspace) async throws -> Self? {
    try await workspace.document(Self.self, id: currentID)
  }
}

/// A logbook's apply journal, as saved in its workspace.
public struct JournalDocument: WorkspaceDocument {
  /// The collection journals are stored in.
  public static let collection = "apply_journal"

  private static let currentID = "journal"

  /// The journal.
  public var journal: ApplyJournal

  public var documentID: String { Self.currentID }

  /// Creates the document for a journal.
  public init(journal: ApplyJournal) {
    self.journal = journal
  }

  /// Loads the saved journal from a workspace.
  public static func load(from workspace: Workspace) async throws -> ApplyJournal? {
    try await workspace.document(Self.self, id: currentID)?.journal
  }
}

/**
 A logbook's apply journal as read from its workspace.

 A journal that couldn't be read is kept apart from one never saved: recording a delivery or a
 backup in a new journal would save it over the unreadable one and lose the history of what was
 applied, so ``recordable(storeUUID:)`` refuses.
 */
public enum SavedJournal: Sendable {
  /// No journal is saved yet.
  case absent
  /// The saved journal.
  case loaded(ApplyJournal)
  /// The saved journal couldn't be read.
  case unreadable(JournalUnreadableError)

  /// The journal, if one was read.
  public var journal: ApplyJournal? {
    guard case .loaded(let journal) = self else { return nil }
    return journal
  }

  /// The reason the saved journal couldn't be read, if it couldn't.
  public var error: JournalUnreadableError? {
    guard case .unreadable(let error) = self else { return nil }
    return error
  }

  /// Reads the journal saved in a workspace.
  public static func load(from workspace: Workspace) async -> Self {
    do {
      return try await JournalDocument.load(from: workspace).map(Self.loaded) ?? .absent
    } catch {
      LogbookLog.workspace.error(
        "Couldn’t read the apply journal: \(error.localizedDescription, privacy: .private)"
      )
      return .unreadable(JournalUnreadableError(underlying: error))
    }
  }

  /**
   The journal to record a delivery or a backup in.

   - Parameter storeUUID: The logbook a new journal belongs to.
   - Returns: The saved journal, or a new one if none is saved yet.
   - Throws: The reason the saved journal couldn't be read, if it couldn't.
   */
  public func recordable(storeUUID: UUID) throws(JournalUnreadableError) -> ApplyJournal {
    switch self {
      case .absent: ApplyJournal(storeUUID: storeUUID)
      case .loaded(let journal): journal
      case .unreadable(let error): throw error
    }
  }
}

/// The saved apply journal couldn't be read, so nothing can be recorded in it.
public struct JournalUnreadableError: Error {
  /// Why reading the journal failed.
  public var underlying: any Error

  /// Creates the error for a failure to read the journal.
  public init(underlying: any Error) {
    self.underlying = underlying
  }
}

extension JournalUnreadableError: LocalizedError {
  public var errorDescription: String? {
    String(localized: "Applied History couldn’t be read.", bundle: .module)
  }

  public var failureReason: String? {
    String(
      localized:
        "\(underlying.localizedDescription) Applying fixes, reverting and backing up are unavailable until it can be read, so its record of what was applied isn’t replaced.",
      bundle: .module
    )
  }

  public var recoverySuggestion: String? {
    String(localized: "Close the logbook’s window and open it again.", bundle: .module)
  }
}

/// One FlySto record saved in a logbook's workspace.
struct FlyStoRecordDocument: WorkspaceDocument {
  static let collection = "flysto_records"

  var record: FlyStoRecord

  var documentID: String { record.id }
}

/// Where FlySto syncing stands for a logbook.
public struct FlyStoSyncState: WorkspaceDocument, Hashable {
  /// The collection sync state is stored in.
  public static let collection = "flysto_sync"

  static let currentID = "api"

  /// The cursor to sync from next time, from FlySto's last response.
  public var cursor: String?

  /// When the last sync finished.
  public var lastSyncedAt: Date?

  /// When an export was last imported.
  public var lastImportedAt: Date?

  public var documentID: String { Self.currentID }

  /// Creates sync state.
  public init(cursor: String? = nil, lastSyncedAt: Date? = nil, lastImportedAt: Date? = nil) {
    self.cursor = cursor
    self.lastSyncedAt = lastSyncedAt
    self.lastImportedAt = lastImportedAt
  }
}
