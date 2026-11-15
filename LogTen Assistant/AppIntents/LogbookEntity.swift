import AppIntents
import Foundation

/// A logbook from the app's Recents, for Shortcuts and Siri to choose.
///
/// Its identifier is the logbook's folder path, which is stable across launches.
nonisolated struct LogbookEntity: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Logbook"
  static let defaultQuery = LogbookEntityQuery()

  let id: LogbookReference.ID

  let title: String

  /// The logbook's folder, abbreviated for display.
  let folder: String?

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(
      title: "\(title)",
      subtitle: folder.map { "\($0)" }
    )
  }

  /// Creates the entity for a recent logbook.
  init(_ reference: LogbookReference) {
    id = reference.id
    // swiftlint:disable:next legacy_objc_type
    folder = reference.path.map { ($0 as NSString).abbreviatingWithTildeInPath }
    title = reference.title
  }

  /// The entities for the recent logbooks whose name or folder contains `search`, in their order.
  static func matching(_ search: String, in references: [LogbookReference]) -> [Self] {
    references
      .map(Self.init)
      .filter { $0.title.localizedStandardContains(search) || $0.matchesFolder(search) }
  }

  private func matchesFolder(_ search: String) -> Bool {
    folder?.localizedStandardContains(search) == true
  }
}

/// Finds logbooks among the app's Recents.
nonisolated struct LogbookEntityQuery: EntityStringQuery {
  func entities(for identifiers: [LogbookEntity.ID]) -> [LogbookEntity] {
    LogbookLibrary.storedRecents().filter { identifiers.contains($0.id) }.map(LogbookEntity.init)
  }

  func entities(matching string: String) -> [LogbookEntity] {
    LogbookEntity.matching(string, in: LogbookLibrary.storedRecents())
  }

  func suggestedEntities() -> [LogbookEntity] {
    LogbookLibrary.storedRecents().map(LogbookEntity.init)
  }
}
