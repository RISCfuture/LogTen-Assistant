import AppKit
import SwiftUI

/// Logbook windows that App Intents asked for, which a scene opens.
///
/// Intents have no window to open from, so they queue a request here and the windows that are
/// showing carry it out.
@Observable
final class LogbookOpenQueue {
  /// The queue the app's windows watch.
  static let shared = LogbookOpenQueue()

  /// Logbooks waiting to be opened.
  private(set) var pending = [LogbookReference]()

  /// The number of windows showing that open what's queued.
  @ObservationIgnored private(set) var watcherCount = 0

  /// Whether a window is showing that will open what's queued.
  var hasWatcher: Bool { watcherCount > 0 }

  /// Notes that a window started or stopped opening what's queued.
  func watcher(isShowing: Bool) {
    watcherCount = max(0, watcherCount + (isShowing ? 1 : -1))
  }

  /// Asks for a logbook's window.
  func enqueue(_ reference: LogbookReference) {
    guard !pending.contains(reference) else { return }
    pending.append(reference)
  }

  /// Takes the logbooks waiting to be opened.
  func drain() -> [LogbookReference] {
    defer { pending = [] }
    return pending
  }
}

/// Opens the logbooks that App Intents asked for.
struct OpensRequestedLogbooks: ViewModifier {
  @Environment(\.openLogbook)
  private var openLogbook

  func body(content: Content) -> some View {
    content
      .onAppear { LogbookOpenQueue.shared.watcher(isShowing: true) }
      .onDisappear { LogbookOpenQueue.shared.watcher(isShowing: false) }
      .onChange(of: LogbookOpenQueue.shared.pending.count, initial: true) {
        guard let openLogbook else { return }
        for reference in LogbookOpenQueue.shared.drain() { openLogbook(.reference(reference)) }
      }
  }
}

/// Finds or opens the logbook an intent acts on.
enum LogbookIntentResolver {
  private static let pollInterval = Duration.milliseconds(100)
  private static let openTimeout = Duration.seconds(60)

  /// The loaded session of a logbook, opening its window first if it has none.
  ///
  /// - Parameter logbook: The logbook to act on, or `nil` for the most recently active one.
  /// - Throws: ``LogbookIntentError`` if there's no such logbook, or it doesn't open in time, or
  ///   the error that stopped it opening.
  @MainActor
  static func session(for logbook: LogbookEntity?) async throws -> LogbookSession {
    guard let logbook else {
      guard let current = OpenLogbooks.shared.current else {
        throw LogbookIntentError.noOpenLogbook
      }
      return current
    }
    if let open = OpenLogbooks.shared.session(for: logbook.id) { return try await loaded(open) }
    try open(logbook)
    return try await loaded(sessionOpening(logbook))
  }

  /// Brings a logbook's window forward, opening it if needed.
  @MainActor
  static func open(_ logbook: LogbookEntity) throws {
    guard let reference = LogbookLibrary.storedRecents().first(where: { $0.id == logbook.id })
    else { throw LogbookIntentError.logbookNotFound(logbook.title) }
    LogbookOpenQueue.shared.enqueue(reference)
    guard !LogbookOpenQueue.shared.hasWatcher else { return }
    NSWorkspace.shared.openApplication(
      at: Bundle.main.bundleURL,
      configuration: NSWorkspace.OpenConfiguration()
    )
  }

  @MainActor
  private static func sessionOpening(_ logbook: LogbookEntity) async throws -> LogbookSession {
    let clock = ContinuousClock()
    let deadline = clock.now + openTimeout
    while clock.now < deadline {
      if let session = OpenLogbooks.shared.session(for: logbook.id) { return session }
      try await clock.sleep(for: pollInterval)
    }
    throw LogbookIntentError.openTimedOut(logbook.title)
  }

  @MainActor
  private static func loaded(_ session: LogbookSession) async throws -> LogbookSession {
    let clock = ContinuousClock()
    let deadline = clock.now + openTimeout
    while clock.now < deadline {
      switch session.phase {
        case .loaded: return session
        case .failed(let error): throw error
        case .awaitingSetup: throw LogbookIntentError.needsSetup(session.reference.title)
        case .idle, .working: try await clock.sleep(for: pollInterval)
      }
    }
    throw LogbookIntentError.openTimedOut(session.reference.title)
  }
}
