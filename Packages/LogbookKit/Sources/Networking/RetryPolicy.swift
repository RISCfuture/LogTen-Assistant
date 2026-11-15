public import Foundation

/// When and how long to wait before repeating a request that failed for a transient reason.
///
/// Connection timeouts and drops, DNS failures, and HTTP 5xx statuses retry after an
/// exponentially growing, jittered delay. HTTP 429 retries after the server's `Retry-After`,
/// or the same backoff when it gives none, unless the server asks for longer than
/// ``maximumRetryAfter``. Other statuses and errors never retry.
public struct RetryPolicy: Sendable {
  private static let transientURLErrors: Set<URLError.Code> = [
    .timedOut, .networkConnectionLost, .notConnectedToInternet, .dnsLookupFailed,
    .cannotFindHost, .cannotConnectToHost
  ]
  private static let rateLimited = 429
  private static let serverErrors = 500..<600
  private static let minimumJitterShare = 0.5

  /// The most retries after the first attempt.
  public var maximumRetries: Int
  /// The backoff before the first retry; each later retry doubles it.
  public var baseDelay: Duration
  /// The longest backoff.
  public var maximumDelay: Duration
  /// The longest `Retry-After` the policy waits out rather than reporting the rate limit.
  public var maximumRetryAfter: Duration
  /// Returns a random number from 0 through 1 that scales each backoff between half and all
  /// of its length.
  public var jitter: @Sendable () -> Double
  /// Waits between attempts; throws `CancellationError` if the task is cancelled.
  public var sleep: @Sendable (Duration) async throws -> Void
  /// The clock `Retry-After` dates are measured from.
  public var now: @Sendable () -> Date

  /// Creates a policy.
  public init(
    maximumRetries: Int = 3,
    baseDelay: Duration = .seconds(1),
    maximumDelay: Duration = .seconds(30),
    maximumRetryAfter: Duration = .seconds(60),
    jitter: @escaping @Sendable () -> Double = { .random(in: 0...1) },
    sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
    now: @escaping @Sendable () -> Date = { Date() }
  ) {
    self.maximumRetries = maximumRetries
    self.baseDelay = baseDelay
    self.maximumDelay = maximumDelay
    self.maximumRetryAfter = maximumRetryAfter
    self.jitter = jitter
    self.sleep = sleep
    self.now = now
  }

  /// How long to wait before retrying after an error, or `nil` to give up.
  func delay(after error: any Error, retries: Int) -> Duration? {
    guard let error = error as? URLError, Self.transientURLErrors.contains(error.code)
    else { return nil }
    return backoff(retries: retries)
  }

  /// How long to wait before retrying after a response, or `nil` to accept it.
  func delay(after response: HTTPURLResponse, retries: Int) -> Duration? {
    switch response.statusCode {
      case Self.rateLimited:
        guard let wait = response.retryAfter(now: now()) else { return backoff(retries: retries) }
        guard wait <= maximumRetryAfter / .seconds(1), retries < maximumRetries else { return nil }
        return .seconds(wait)
      case Self.serverErrors:
        return backoff(retries: retries)
      default:
        return nil
    }
  }

  private func backoff(retries: Int) -> Duration? {
    guard retries < maximumRetries else { return nil }
    let grown = baseDelay * Double(1 << min(retries, Int.bitWidth - 2))
    let capped = min(grown, maximumDelay)
    return capped * (Self.minimumJitterShare + (1 - Self.minimumJitterShare) * jitter())
  }
}
