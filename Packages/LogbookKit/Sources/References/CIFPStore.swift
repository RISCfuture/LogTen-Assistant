import os
import Diagnostics
public import Foundation
public import Networking
import SwiftNASR
import ZIPFoundation

/// Keeps the FAA's CIFP file, FAACIFP18, in a folder and downloads the cycle in effect when it
/// isn't the one saved.
///
/// The FAA publishes CIFP on the same 28-day AIRAC cycles as NASR, as `CIFP_YYMMDD.zip` named
/// for the cycle's effective date.
public struct CIFPStore: Sendable {
  /// Fetches a URL into a file and returns that file's location.
  public typealias Loader = @Sendable (URL) async throws -> URL

  /// Fetches a URL into a file, reporting the bytes received to a progress, and returns that
  /// file's location.
  private typealias ProgressLoader = @Sendable (URL, ProgressManager?) async throws -> URL

  private static let fileName = "FAACIFP18"
  private static let cycleFileName = "cycle.txt"
  private static let archiveFolder = URL(string: "https://aeronav.faa.gov/Upload_313-d/cifp/")!

  /// The share of `download(covering:progress:)`'s progress the download fills, extracting the
  /// file taking the rest.
  private static let downloadShare = 9
  private static let extractShare = 1

  private let directory: URL
  private let loader: ProgressLoader

  /// Where the CIFP file is kept.
  public var fileURL: URL { directory.appending(path: Self.fileName) }

  /// Whether a CIFP file is saved, whether downloaded or placed there by hand.
  public var hasFile: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

  /// The effective date of the downloaded cycle, or `nil` if none was downloaded.
  public var savedCycle: Date? {
    guard hasFile, let text = try? String(contentsOf: cycleFileURL, encoding: .utf8) else {
      return nil
    }
    return try? Date(
      text.trimmingCharacters(in: .whitespacesAndNewlines),
      strategy: .iso8601.year().month().day()
    )
  }

  private var cycleFileURL: URL { directory.appending(path: Self.cycleFileName) }

  /// Creates a store.
  ///
  /// - Parameters:
  ///   - directory: The folder the CIFP file is kept in; it is created when a cycle is saved.
  ///   - transport: The network layer the default download goes through.
  ///   - loader: Fetches a URL into a file; when `nil`, a download through `transport` that
  ///     fails on an HTTP error status and reports the bytes received.
  public init(
    directory: URL,
    transport: any HTTPTransport = RetryingTransport(),
    loader: Loader? = nil
  ) {
    self.directory = directory
    self.loader =
      loader.map(Self.ignoringProgress) ?? { @Sendable url, progress in
        try await Self.download(url, using: transport, progress: progress)
      }
  }

  private static func ignoringProgress(_ loader: @escaping Loader) -> ProgressLoader {
    { url, _ in try await loader(url) }
  }

  static func archiveURL(for cycle: Date) -> URL {
    let day = cycle.formatted(
      Date.VerbatimFormatStyle(
        format: "\(year: .twoDigits)\(month: .twoDigits)\(day: .twoDigits)",
        timeZone: .gmt,
        calendar: Calendar(identifier: .gregorian)
      )
    )
    return archiveFolder.appending(path: "CIFP_\(day).zip")
  }

  private static func download(
    _ url: URL,
    using transport: any HTTPTransport,
    progress: ProgressManager?
  ) async throws -> URL {
    let (chunks, response) = try await transport.stream(for: URLRequest(url: url))
    if response.statusCode != 200 {
      throw ReferenceDataError.cifpDownloadFailed(statusCode: response.statusCode)
    }
    if response.expectedContentLength > 0 {
      progress?.setCounts { _, total in total = Int(response.expectedContentLength) }
    }
    let file = FileManager.default.temporaryDirectory
      .appending(path: "cifp-\(UUID().uuidString).zip")
    do {
      try await write(chunks, to: file, progress: progress)
    } catch {
      LogbookLog.references.error(
        "CIFP download failed: \(error.localizedDescription, privacy: .private)"
      )
      try? FileManager.default.removeItem(at: file)
      throw error
    }
    return file
  }

  private static func write(
    _ chunks: AsyncThrowingStream<Data, any Swift.Error>,
    to file: URL,
    progress: ProgressManager?
  ) async throws {
    FileManager.default.createFile(atPath: file.path, contents: nil)
    let handle = try FileHandle(forWritingTo: file)
    defer { try? handle.close() }
    var written = 0
    for try await chunk in chunks {
      try handle.write(contentsOf: chunk)
      written += chunk.count
      progress?.setCounts { completed, total in
        completed = written
        if let known = total, known < written { total = written }
      }
    }
    progress?.setCounts { completed, total in (completed, total) = (written, written) }
  }

  /**
   Downloads the cycle in effect on a date unless it is the saved one.

   - Parameters:
     - date: A date.
     - progress: Reports download and extraction progress.
   - Returns: The effective date of the cycle now saved.
   - Throws: ``ReferenceDataError/noCycle(_:)`` if no cycle covers the date,
     ``ReferenceDataError/cifpDownloadFailed(statusCode:)`` or
     ``ReferenceDataError/cifpFileMissing``, or the download or file error.
   */
  @discardableResult
  public func download(covering date: Date, progress: consuming Subprogress? = nil)
    async throws -> Date
  {
    guard let cycle = Cycle.effectiveCycle(for: date)?.effectiveDate else {
      throw ReferenceDataError.noCycle(date)
    }
    if savedCycle == cycle { return cycle }
    let manager = progress?.start(totalCount: Self.downloadShare + Self.extractShare)
    let downloading = manager?.subprogress(assigningCount: Self.downloadShare)
      .start(totalCount: nil)
    let archive = try await loader(Self.archiveURL(for: cycle), downloading)
    defer { try? FileManager.default.removeItem(at: archive) }
    try save(extractingFrom: archive, cycle: cycle)
    manager?.complete(count: Self.extractShare)
    return cycle
  }

  private func save(extractingFrom archive: URL, cycle: Date) throws {
    let fileManager = FileManager.default
    let scratch = fileManager.temporaryDirectory.appending(path: "cifp-\(UUID().uuidString)")
    try fileManager.createDirectory(at: scratch, withIntermediateDirectories: true)
    defer { try? fileManager.removeItem(at: scratch) }
    let extracted = scratch.appending(path: Self.fileName)
    let zip = try Archive(url: archive, accessMode: .read)
    guard let entry = zip.first(where: { $0.path.split(separator: "/").last == "FAACIFP18" })
    else { throw ReferenceDataError.cifpFileMissing }
    _ = try zip.extract(entry, to: extracted)
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    if fileManager.fileExists(atPath: fileURL.path) { try fileManager.removeItem(at: fileURL) }
    try fileManager.moveItem(at: extracted, to: fileURL)
    try cycle.formatted(.iso8601.year().month().day())
      .write(to: cycleFileURL, atomically: true, encoding: .utf8)
  }
}
