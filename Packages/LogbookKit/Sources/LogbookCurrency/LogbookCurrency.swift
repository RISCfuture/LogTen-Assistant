import Foundation
import LogbookModel
import LogbookStore
import Regulations
import Workspace

/// Writes the pilot's currency as JSON, for the iPhone currency widget.
///
/// It reads a snapshot of the logbook with the settings saved by LogTen Assistant, and writes
/// only counts and days: no flights, places, people or registrations.
@main
struct LogbookCurrency {
  private static let usage = """
    Usage: logbook-currency [--types SF50,RV7,SR22,CJ6] [--output FILE] [--logbook FOLDER]

      --types    Type designators to report on, in order. Default: the four most flown.
      --output   The file to write. Default: standard output.
      --logbook  LogTen's data folder. Default: the one LogTen used last.
    """

  static func main() async {
    do {
      let options = try Options(arguments: Array(CommandLine.arguments.dropFirst()))
      if options.showsHelp {
        print(usage)
        return
      }
      try await run(options)
    } catch {
      FileHandle.standardError.write(Data("logbook-currency: \(error.localizedDescription)\n".utf8))
      exit(EXIT_FAILURE)
    }
  }

  private static func run(_ options: Options) async throws {
    let folder = FileManager.default.temporaryDirectory
      .appending(path: "logbook-currency-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: folder) }
    let snapshot = try await LogbookSnapshotter()
      .snapshot(of: location(in: options.logbook), into: folder)
    let reader = try LogbookReader(snapshot: snapshot)
    let settings = try await savedSettings(for: reader.identity.storeUUID)
    let logbook = try await reader.read()

    let report = CurrencyReport(flights: logbook.flights, settings: settings, types: options.types)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(report)
    guard let output = options.output else {
      FileHandle.standardOutput.write(data)
      return
    }
    try FileManager.default.createDirectory(
      at: output.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    try data.write(to: output, options: .atomic)
  }

  private static func location(in folder: URL) throws -> LogbookLocation {
    let logbooks = try LogbookLocation.logbooks(in: folder)
    let newest = logbooks.max { modificationDate(of: $0) < modificationDate(of: $1) }
    guard let newest else { throw LogbookStoreError.noLogbookFound(folder) }
    return newest
  }

  /// When a store last changed, going by its write-ahead log, where changes land first.
  private static func modificationDate(of logbook: LogbookLocation) -> Date {
    logbook.storeFileURLs
      .compactMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]) }
      .compactMap(\.contentModificationDate)
      .max() ?? .distantPast
  }

  /// The settings saved by the app. Without them the custom fields that hold night full stops
  /// and 61.58 checks are unknown, and the report would be wrong.
  private static func savedSettings(for storeUUID: UUID) async throws -> LogbookSettings {
    let directory = Workspace.defaultRoot
      .appending(path: storeUUID.uuidString, directoryHint: .isDirectory)
    guard FileManager.default.fileExists(atPath: directory.path(percentEncoded: false)),
      let settings = try await Workspace(storeUUID: storeUUID).savedSettings()
    else { throw CurrencyExportError.logbookNotSetUp }
    return settings
  }
}

/// What the command line asks for.
private struct Options {
  var types = [String]()
  var output: URL?
  var logbook = LogbookLocation.defaultGroupContainerURL
  var showsHelp = false

  init(arguments: [String]) throws {
    var remaining = arguments[...]
    while let name = remaining.popFirst() {
      if name == "--help" {
        showsHelp = true
        return
      }
      guard ["--types", "--output", "--logbook"].contains(name) else {
        throw CurrencyExportError.unknownOption(name)
      }
      guard let value = remaining.popFirst() else { throw CurrencyExportError.missingValue(name) }
      switch name {
        case "--types": types = value.split(separator: ",").map(String.init)
        case "--output": output = URL(filePath: value)
        default: logbook = URL(filePath: value, directoryHint: .isDirectory)
      }
    }
  }
}

/// Why a report couldn't be written.
private enum CurrencyExportError: LocalizedError {
  case logbookNotSetUp
  case unknownOption(String)
  case missingValue(String)

  var errorDescription: String? {
    switch self {
      case .logbookNotSetUp: "Open this logbook in LogTen Assistant and finish its setup first."
      case .unknownOption(let name): "Unknown option \(name). Try --help."
      case .missingValue(let name): "\(name) needs a value. Try --help."
    }
  }
}
