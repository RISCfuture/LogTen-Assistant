public import Foundation

/// Why a logbook's workspace can't be opened or read.
public enum WorkspaceFailure: Error, Sendable, Equatable {
  /// The workspace folder or database couldn't be opened or migrated.
  case couldNotOpen(detail: String)

  /// A newer build of the app migrated the database past what this build understands.
  case schemaFromNewerBuild

  /// A document was saved in a format newer than this build reads.
  case documentFromNewerFormat(collection: String, version: Int)
}

extension WorkspaceFailure: LocalizedError {
  public var errorDescription: String? {
    switch self {
      case .couldNotOpen, .schemaFromNewerBuild:
        String(localized: "The logbook’s workspace can’t be opened.", bundle: .module)
      case .documentFromNewerFormat:
        String(localized: "A saved document can’t be read.", bundle: .module)
    }
  }

  public var failureReason: String? {
    switch self {
      case .couldNotOpen(let detail):
        String(localized: "The workspace database reported: \(detail)", bundle: .module)
      case .schemaFromNewerBuild:
        String(
          localized: """
            A newer version of LogTen Assistant saved this logbook’s workspace, so this version \
            can’t read it safely.
            """,
          bundle: .module
        )
      case let .documentFromNewerFormat(collection, version):
        String(
          localized: """
            A newer version of LogTen Assistant saved “\(collection)” in format \
            \(version, format: .number.grouping(.never)), which this version doesn’t understand.
            """,
          bundle: .module
        )
    }
  }

  public var recoverySuggestion: String? {
    switch self {
      case .couldNotOpen:
        String(
          localized: "Check that the disk has free space and that the app can write to it.",
          bundle: .module
        )
      case .schemaFromNewerBuild, .documentFromNewerFormat:
        String(localized: "Install the newest version of LogTen Assistant.", bundle: .module)
    }
  }
}
