import os
import Diagnostics
public import Foundation

/// An ``HTTPTransport`` that repeats requests that fail for transient reasons, as its
/// ``RetryPolicy`` describes.
///
/// A streamed response retries only until its headers arrive; a transfer that breaks partway
/// through is the caller's to resume.
public struct RetryingTransport: HTTPTransport {
  private let base: any HTTPTransport
  private let policy: RetryPolicy

  /// Creates a transport.
  ///
  /// - Parameters:
  ///   - base: The transport that performs each attempt.
  ///   - policy: Which failures retry and how long to wait.
  public init(_ base: any HTTPTransport = URLSessionTransport(), policy: RetryPolicy = .init()) {
    self.base = base
    self.policy = policy
  }

  public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    try await retrying { try await base.data(for: request) }
  }

  public func stream(
    for request: URLRequest
  ) async throws -> (AsyncThrowingStream<Data, any Error>, HTTPURLResponse) {
    try await retrying { try await base.stream(for: request) }
  }

  private func retrying<Body>(
    _ attempt: () async throws -> (Body, HTTPURLResponse)
  ) async throws -> (Body, HTTPURLResponse) {
    var retries = 0
    while true {
      try Task.checkCancellation()
      let delay: Duration
      do {
        let result = try await attempt()
        guard let responseDelay = policy.delay(after: result.1, retries: retries) else {
          return result
        }
        delay = responseDelay
      } catch {
        guard let errorDelay = policy.delay(after: error, retries: retries) else {
          if !(error is CancellationError) {
            LogbookLog.network.error(
              "Request failed after \(retries, privacy: .public) retries: \(error.localizedDescription, privacy: .private)"
            )
          }
          throw error
        }
        delay = errorDelay
      }
      retries += 1
      LogbookLog.network.info(
        "Retrying request (retry \(retries, privacy: .public)) after \(delay.components.seconds, privacy: .public) s"
      )
      try await policy.sleep(delay)
    }
  }
}
