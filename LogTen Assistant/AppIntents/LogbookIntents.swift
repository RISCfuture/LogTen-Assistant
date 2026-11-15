import AppIntents
import AuditWorkflow
import Foundation
import Regulations

/// The logbook sessions of the open windows, most recently active last, for App Intents to
/// act on.
final class OpenLogbooks {
  /// The app's open logbooks.
  static let shared = OpenLogbooks()

  private var sessions = [WeakSession]()

  /// The most recently active open logbook.
  var current: LogbookSession? {
    sessions.removeAll { $0.session == nil }
    return sessions.last?.session
  }

  /// The open logbook with an identifier.
  func session(for id: LogbookReference.ID) -> LogbookSession? {
    sessions.removeAll { $0.session == nil }
    return sessions.last { $0.session?.reference.id == id }?.session
  }

  /// Notes that a window's logbook became active.
  func activate(_ session: LogbookSession) {
    sessions.removeAll { $0.session == nil || $0.session === session }
    sessions.append(WeakSession(session: session))
  }

  private struct WeakSession {
    weak var session: LogbookSession?
  }
}

/// Why an intent couldn't run.
nonisolated enum LogbookIntentError: Error, CustomLocalizedStringResourceConvertible {
  /// No logbook window is open.
  case noOpenLogbook

  /// The chosen logbook is no longer in Recents.
  case logbookNotFound(String)

  /// The logbook's window didn't finish opening.
  case openTimedOut(String)

  /// The logbook has no saved settings yet.
  case needsSetup(String)

  var localizedStringResource: LocalizedStringResource {
    switch self {
      case .noOpenLogbook: "Open a logbook in LogTen Assistant first."
      case .logbookNotFound(let title): "“\(title)” isn’t in LogTen Assistant’s recent logbooks."
      case .openTimedOut(let title): "“\(title)” didn’t finish opening."
      case .needsSetup(let title): "Open “\(title)” in LogTen Assistant to set it up first."
    }
  }
}

/// Takes a fresh snapshot of a logbook and audits it.
struct RunAuditIntent: AppIntent {
  static let title: LocalizedStringResource = "Run Audit"
  static let description = IntentDescription(
    "Takes a fresh snapshot of a logbook, checks it against the regulations and audits it. Returns the number of findings left to review."
  )

  static var parameterSummary: some ParameterSummary {
    Summary("Run an audit in \(\.$logbook)")
  }

  /// The logbook to audit; the most recently active open logbook if omitted.
  @Parameter(title: "Logbook")
  var logbook: LogbookEntity?

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
    let session = try await LogbookIntentResolver.session(for: logbook)
    await session.runAudit()
    let unreviewed = ReviewQueue.allCases.reduce(0) { count, queue in
      count + session.unreviewedCount(in: FindingList(queue: queue))
    }
    return .result(
      value: unreviewed,
      dialog:
        "\(unreviewed, format: .number) findings in \(session.reference.title) are left to review."
    )
  }
}

/// Counts the regulatory violations in a logbook.
struct CountViolationsIntent: AppIntent {
  static let title: LocalizedStringResource = "Count Violations"
  static let description = IntentDescription(
    "Returns the number of regulatory violations found in a logbook."
  )

  static var parameterSummary: some ParameterSummary {
    Summary("Count violations in \(\.$logbook)")
  }

  /// The logbook to count in; the most recently active open logbook if omitted.
  @Parameter(title: "Logbook")
  var logbook: LogbookEntity?

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
    let session = try await LogbookIntentResolver.session(for: logbook)
    let count = session.regulationReport?.violations.count ?? 0
    return .result(
      value: count,
      dialog: "\(session.reference.title) has \(count, format: .number) violations."
    )
  }
}

/// Opens a recent logbook's window, launching the app if needed.
struct OpenLogbookIntent: OpenIntent {
  static let title: LocalizedStringResource = "Open Logbook"
  static let description = IntentDescription("Opens one of the logbooks you opened recently.")
  static var supportedModes: IntentModes { .foreground }

  @Parameter(title: "Logbook")
  var target: LogbookEntity

  func perform() async throws -> some IntentResult {
    try await LogbookIntentResolver.open(target)
    return .result()
  }
}

/// The app's Shortcuts phrases.
struct LogbookShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: RunAuditIntent(),
      phrases: ["Run an audit in \(.applicationName)", "Audit my logbook with \(.applicationName)"],
      shortTitle: "Run Audit",
      systemImageName: "text.page.badge.magnifyingglass"
    )
    AppShortcut(
      intent: CountViolationsIntent(),
      phrases: ["Count violations in \(.applicationName)"],
      shortTitle: "Count Violations",
      systemImageName: "exclamationmark.triangle"
    )
    AppShortcut(
      intent: OpenLogbookIntent(),
      phrases: ["Open a logbook in \(.applicationName)"],
      shortTitle: "Open Logbook",
      systemImageName: "book"
    )
  }
}
