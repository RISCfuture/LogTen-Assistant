import Foundation
import Sentry

/// Crash and error reporting for a shipped launch.
///
/// A logbook holds a pilot's name, certificate numbers, tail numbers, airports and the paths of
/// the folders it lives in, so nothing the SDK collects leaves the Mac unredacted:
/// `sendDefaultPii` stays off, breadcrumbs keep only their category and level, and every event
/// string passes through ``ReportRedaction``. The only thing a report carries about the person is
/// a random installation identifier, minted on this Mac and tied to nothing else.
///
/// Nothing is sent until the person agrees, in the first-launch prompt or in Settings ▸ Privacy.
nonisolated enum CrashReporting {
  /// The user-defaults key holding the person's answer, which is absent until they are asked.
  static let consentKey = "SendsCrashReports"

  /// The user-defaults key holding the random installation identifier.
  static let installationIdentifierKey = "CrashReportingInstallationID"

  /// The project's Sentry DSN, which is write-only: it authorizes sending an event and nothing
  /// else.
  private static let dsn =
    "https://36857d1a2d57dd85ec0bd37a7cd2d888@o4510156629475328.ingest.us.sentry.io/4512433352278017"

  /// The `component` tag every event carries.
  private static let component = "app"

  /// How much work is traced and profiled.
  private static let performanceSampleRate: Float = 0.2

  /// Whether this build can report at all. A debug build's hangs come from the debugger, and
  /// previews and tests have no telemetry worth sending.
  static var isAvailable: Bool {
    #if DEBUG
      false
    #else
      LaunchEnvironment.allowsBackgroundNetworking
    #endif
  }

  /// Whether the person has yet to say if they want to send crash reports, in a build that could.
  static var needsConsent: Bool {
    isAvailable && consent() == .undecided
  }

  /// The person's recorded answer.
  ///
  /// - Parameter defaults: Where the answer is kept.
  static func consent(in defaults: UserDefaults = .standard) -> Consent {
    switch defaults.object(forKey: consentKey) as? Bool {
      case true: .granted
      case false: .declined
      case nil: .undecided
    }
  }

  /// The identifier that repeated reports from this Mac are attributed to, minted on first use.
  ///
  /// - Parameter defaults: Where the identifier is kept.
  static func installationIdentifier(in defaults: UserDefaults = .standard) -> String {
    if let stored = defaults.string(forKey: installationIdentifierKey) { return stored }
    let minted = UUID().uuidString
    defaults.set(minted, forKey: installationIdentifierKey)
    return minted
  }

  /// Starts reporting if the person agreed to it, in a build that reports.
  static func start() {
    guard isAvailable, consent() == .granted, !SentrySDK.isEnabled else { return }
    SentrySDK.start { options in configure(options) }
    SentrySDK.configureScope { scope in
      scope.setTag(value: component, key: "component")
      scope.setUser(User(userId: installationIdentifier()))
    }
  }

  /// Records the person's answer, then starts reporting or shuts it down to match.
  ///
  /// - Parameter sends: Whether the person agreed to send crash reports.
  static func setSending(_ sends: Bool) {
    UserDefaults.standard.set(sends, forKey: consentKey)
    if sends {
      start()
    } else if SentrySDK.isEnabled {
      SentrySDK.close()
    }
  }

  private static func configure(_ options: Sentry.Options) {
    options.dsn = dsn
    options.debug = false
    options.sendDefaultPii = false
    options.enableCaptureFailedRequests = false
    options.tracesSampleRate = NSNumber(value: performanceSampleRate)
    options.configureProfiling = {
      $0.sessionSampleRate = performanceSampleRate
      $0.lifecycle = .trace
    }
    options.beforeSend = { ReportRedaction.redacting($0) }
    options.beforeBreadcrumb = { ReportRedaction.redacting($0) }
  }
}

extension CrashReporting {
  /// Whether the person has agreed to send crash reports.
  nonisolated enum Consent: Sendable {
    /// They have not been asked.
    case undecided

    /// They chose to send reports.
    case granted

    /// They chose not to.
    case declined
  }
}
