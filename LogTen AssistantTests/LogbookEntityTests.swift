import Foundation
import LogbookStore
import Testing

@testable import LogTen_Assistant

struct LogbookEntityTests {
  private static let folder = URL(filePath: "/Volumes/Pilots/Logbooks", directoryHint: .isDirectory)

  private func reference(_ name: String, displayName: String) -> LogbookReference {
    var reference = LogbookReference(
      logbook: LogbookLocation(
        directory: Self.folder.appending(path: name, directoryHint: .isDirectory)
      ),
      in: Self.folder,
      bookmark: Data([1])
    )
    reference.displayName = displayName
    return reference
  }

  @Test
  func `finds logbooks by name or folder in their existing order`() {
    let recents = [
      reference("LogTenProData_A", displayName: "Tim Morgan"),
      reference("LogTenProData_B", displayName: "Sam Rivera")
    ]
    #expect(LogbookEntity.matching("rivera", in: recents).map(\.title) == ["Sam Rivera"])
    #expect(
      LogbookEntity.matching("pilots", in: recents).map(\.title) == ["Tim Morgan", "Sam Rivera"]
    )
    #expect(LogbookEntity.matching("nobody", in: recents).isEmpty)
  }
}
