import os
import Diagnostics
import Foundation
import LogbookModel
import Observation
import PilotLookup
import SwiftAirmen

/// Looks up the pilot in the FAA's releasable airmen database, so their certificates can fill
/// in the pilot settings.
@Observable
final class AirmenLookupModel {
  /// The first name to look for.
  var firstName = ""

  /// The last name to look for.
  var lastName = ""

  /// Where the lookup is.
  private(set) var phase: Phase

  /// Whether the names are enough to search for.
  var canSearch: Bool {
    !lastName.trimmingCharacters(in: .whitespaces).isEmpty && !phase.isWorking
  }

  /// Creates a lookup, optionally already at a phase.
  init(phase: Phase = .idle) {
    self.phase = phase
  }

  private static func downloadDirectory() throws -> URL {
    let directory = URL.cachesDirectory.appending(path: "Airmen", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  @concurrent
  private static func airmen(in folder: URL, firstName: String, lastName: String) async throws
    -> [AirmanMatch]
  {
    let (airmen, _) = try await Parser(directory: folder).parse(files: [.pilotBasic, .pilotCert])
    return airmen.values
      .filter {
        matches(firstName: $0.firstName, lastName: $0.lastName, query: (firstName, lastName))
      }
      .map(AirmanMatch.init)
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  /**
   Whether an airman's names match a search.

   The FAA records middle names in the first-name field and pads names with spaces, so the last
   name must match in full and the searched first names must match the record's leading given
   names: "Timothy" finds "TIMOTHY JOHN". Case and diacritics are ignored.

   - Parameters:
     - firstName: The record's given names.
     - lastName: The record's last name.
     - query: The first names, possibly empty, and last name searched for.
   */
  nonisolated static func matches(
    firstName: String?,
    lastName: String?,
    query: (firstName: String, lastName: String)
  ) -> Bool {
    guard let lastName, words(lastName) == words(query.lastName) else { return false }
    let wanted = words(query.firstName)
    return words(firstName ?? "").starts(with: wanted)
  }

  nonisolated private static func words(_ name: String) -> [String] {
    name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
      .split(whereSeparator: \.isWhitespace)
      .map(String.init)
  }

  /// Downloads the current database from the FAA and searches it.
  func downloadAndSearch() async {
    let progress = ProgressManager(totalCount: 1)
    phase = .downloading(progress.reporter)
    do {
      let folder = try await Downloader(workingDirectory: Self.downloadDirectory())
        .download(progress: progress.subprogress(assigningCount: 1))
      await search(in: folder)
    } catch {
      LogbookLog.references.error("Airmen download failed: \(error.userMessage, privacy: .private)")
      phase = .failed(error.userMessage)
    }
  }

  private func search(in folder: URL) async {
    phase = .searching
    do {
      let matches = try await Self.airmen(
        in: folder,
        firstName: firstName.trimmingCharacters(in: .whitespaces),
        lastName: lastName.trimmingCharacters(in: .whitespaces)
      )
      phase = .results(matches)
    } catch {
      LogbookLog.references.error("Airmen search failed: \(error.userMessage, privacy: .private)")
      phase = .failed(error.userMessage)
    }
  }

  /// Where a lookup is.
  enum Phase {
    case idle
    case downloading(ProgressReporter)
    case searching
    case results([AirmanMatch])
    case failed(String)

    var isWorking: Bool {
      switch self {
        case .downloading, .searching: true
        default: false
      }
    }
  }
}

/// An airman whose name matched, with the certificates the pilot settings can use.
nonisolated struct AirmanMatch: Identifiable, Sendable {
  let id: String
  let name: String
  let location: String?
  let certificates: AirmanCertificates

  /// A one-line description of the certificates.
  var summary: String {
    let level = certificates.certificateLevel?.title ?? String(localized: "No pilot certificate")
    let ratings =
      certificates.categoryClassRatings.map(\.title).sorted()
      + certificates.instrumentRatings.map(\.title).sorted()
      + certificates.typeRatings.sorted()
    let instructor =
      certificates.instructorRatings.isEmpty ? [] : [String(localized: "Flight Instructor")]
    return ([level] + ratings + instructor).joined(separator: " · ")
  }

  init(_ airman: Airman) {
    id = airman.id
    name = airman.name ?? airman.id
    location = airman.address?.cityState
    certificates = AirmanCertificates(airman.certificates)
  }

  init(id: String, name: String, location: String?, certificates: AirmanCertificates) {
    self.id = id
    self.name = name
    self.location = location
    self.certificates = certificates
  }
}
