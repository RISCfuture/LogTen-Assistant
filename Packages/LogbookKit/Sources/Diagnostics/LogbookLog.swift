public import os

/**
 The unified-logging loggers used throughout LogTen Assistant and LogbookKit, all under
 the `codes.tim.LogTenAssistant` subsystem so `log stream` and `log show` can filter on one
 predicate.

 ## Privacy

 Every sysdiagnose captures the whole unified log, so treat each interpolation as
 something a stranger may end up reading:

 - Anything that identifies the pilot or their records — names, tail numbers, flight
   identifiers, file and folder paths, account names, credentials, and error values that
   interpolate them — is `privacy: .private`. It still renders in a live `log stream` on
   the developer's own machine and is redacted in captured logs.
 - Only values that say nothing about the user stay `privacy: .public`: counts,
   durations, HTTP statuses, retry delays, step names, and fixed message text.

 An interpolation without an explicit privacy level is private for strings and public
 for numbers; state the level anyway, so the choice is visible where the line is written.
 */
public enum LogbookLog {
  /// The subsystem every logger files under, and the one a `log show` predicate filters on.
  public static let subsystem = "codes.tim.LogTenAssistant"

  /// Opening, snapshotting and reading logbooks and their stores.
  public static let store = logger(.store)
  /// Planning, delivering, verifying and reverting corrections, and logbook backups.
  public static let apply = logger(.apply)
  /// HTTP traffic to flight-data and reference services: retries and failures.
  public static let network = logger(.network)
  /// The on-disk workspace that keeps decisions, evidence and the apply journal.
  public static let workspace = logger(.workspace)
  /// Update checks against GitHub releases.
  public static let updates = logger(.updates)
  /// Audit runs, review decisions and finding exports.
  public static let audit = logger(.audit)
  /// ADS-B, FlySto and other flight-data source imports and downloads.
  public static let sources = logger(.sources)
  /// Reference data such as airports and approaches, and pilot certificate lookups.
  public static let references = logger(.references)
  /// Keychain reads and writes for stored credentials.
  public static let credentials = logger(.credentials)
  /// App lifecycle: launch, crash reporting and settings.
  public static let app = logger(.app)

  private static func logger(_ category: Category) -> Logger {
    Logger(subsystem: subsystem, category: category.rawValue)
  }

  /// The categories the loggers are filed under.
  public enum Category: String, CaseIterable, Sendable {
    case store
    case apply
    case network
    case workspace
    case updates
    case audit
    case sources
    case references
    case credentials
    case app
  }
}
