import Corrections
import Foundation
import Workspace

/**
 Chooses how approved fixes reach the logbook.

 Packages are sent to LogTen when Settings ▸ Advanced says to, which is the default in release
 builds, and recorded to disk otherwise. Development builds record by default and send only
 when the user has also declared that LogTen has a disposable logbook open, which is what
 grants them a ``LiveWriteAuthorization``. The sample logbook always records, except in a debug
 build launched with `-UITestWriter`, which sends to a stand-in for LogTen.
 */
nonisolated enum WriterPolicy {
  #if DEBUG
    /// The default that declares a disposable logbook open in LogTen.
    static let disposableLogbookKey = "DisposableLogbookOpen"
  #endif

  private static let recordedPackagesFolder = "Recorded Packages"

  /**
   The writer for a logbook.

   - Parameters:
     - workspace: The logbook's workspace, whose folder recorded packages are saved in.
     - isFixture: Whether the logbook is the built-in sample.
     - defaults: Where the writer mode, and in development builds the disposable-logbook
       declaration, are read.
   - Returns: The writer, and whether it sends packages to LogTen. A recording writer saves
     into a new folder of its own, so recording the same fixes again never collides.
   */
  static func writer(
    for workspace: Workspace,
    isFixture: Bool,
    defaults: UserDefaults = .standard
  ) -> (writer: any CorrectionWriter, sendsToLogTen: Bool) {
    #if DEBUG
      if isFixture, let logTen = FakeLogTen.launched { return (logTen.writer, true) }
    #endif
    let recording = RecordingWriter(
      directory: workspace.directory
        .appending(path: recordedPackagesFolder, directoryHint: .isDirectory)
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    )
    let mode = defaults.string(forKey: AppSettingsKey.writerMode).flatMap(WriterMode.init)
    guard !isFixture, mode ?? .default == .sendToLogTen,
      let authorization = try? grantAuthorization(defaults: defaults)
    else { return (recording, false) }
    return (LogTenURLWriter(authorization: authorization), true)
  }

  private static func grantAuthorization(defaults: UserDefaults) throws(CorrectionError)
    -> LiveWriteAuthorization
  {
    #if DEBUG
      try LiveWriteAuthorization.grant(
        disposableLogbookOpen: defaults.bool(forKey: disposableLogbookKey)
      )
    #else
      try LiveWriteAuthorization.grant(disposableLogbookOpen: true)
    #endif
  }
}
