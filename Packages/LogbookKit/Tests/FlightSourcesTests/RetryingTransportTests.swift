import Foundation
import Networking
import Testing

@testable import FlightSources

/// An ``HTTPTransport`` that plays back a script of outcomes, repeating the last one.
private final class ScriptedTransport: HTTPTransport, @unchecked Sendable {
  private let lock = NSLock()
  private var outcomes: [Outcome]
  private var attempts = 0
  var attemptCount: Int { lock.withLock { attempts } }

  init(_ outcomes: [Outcome]) {
    self.outcomes = outcomes
  }

  private func next() throws -> HTTPURLResponse {
    let outcome = lock.withLock {
      attempts += 1
      return outcomes.count > 1 ? outcomes.removeFirst() : outcomes[0]
    }
    switch outcome {
      case .failure(let code):
        throw URLError(code)
      case let .status(status, headers):
        return HTTPURLResponse(
          url: URL(string: "https://example.com")!,
          statusCode: status,
          httpVersion: nil,
          headerFields: headers
        )!
    }
  }

  // swiftlint:disable async_without_await
  func data(for _: URLRequest) async throws -> (Data, HTTPURLResponse) {
    (Data(), try next())
  }

  func stream(
    for _: URLRequest
  ) async throws -> (AsyncThrowingStream<Data, any Error>, HTTPURLResponse) {
    (AsyncThrowingStream { $0.finish() }, try next())
  }
  // swiftlint:enable async_without_await

  enum Outcome {
    case status(Int, headers: [String: String] = [:])
    case failure(URLError.Code)
  }
}

/// Records the delays a policy sleeps for.
private final class SleepLog: @unchecked Sendable {
  private let lock = NSLock()
  private var recorded = [Duration]()
  var delays: [Duration] { lock.withLock { recorded } }

  func record(_ delay: Duration) { lock.withLock { recorded.append(delay) } }
}

@Suite
struct `Retrying transport` {
  private static let request = URLRequest(url: URL(string: "https://example.com")!)
  private static let clock = Date(timeIntervalSince1970: 1_741_132_800)

  private func transport(
    _ outcomes: [ScriptedTransport.Outcome],
    log: SleepLog = SleepLog(),
    jitter: Double = 1,
    maximumRetries: Int = 3
  ) -> (RetryingTransport, ScriptedTransport) {
    let scripted = ScriptedTransport(outcomes)
    let policy = RetryPolicy(
      maximumRetries: maximumRetries,
      jitter: { jitter },
      sleep: { log.record($0) },
      now: { Self.clock }
    )
    return (RetryingTransport(scripted, policy: policy), scripted)
  }

  @Test(arguments: [
    URLError.Code.timedOut, .networkConnectionLost, .notConnectedToInternet, .dnsLookupFailed
  ])
  func `retries a transient connection failure`(code: URLError.Code) async throws {
    let (transport, scripted) = transport([.failure(code), .status(200)])

    let (_, response) = try await transport.data(for: Self.request)

    #expect(response.statusCode == 200)
    #expect(scripted.attemptCount == 2)
  }

  @Test(arguments: [500, 502, 503])
  func `retries a server error`(status: Int) async throws {
    let (transport, scripted) = transport([.status(status), .status(200)])

    let (_, response) = try await transport.stream(for: Self.request)

    #expect(response.statusCode == 200)
    #expect(scripted.attemptCount == 2)
  }

  @Test(arguments: [400, 401, 403, 404, 410])
  func `returns other client errors without retrying`(status: Int) async throws {
    let (transport, scripted) = transport([.status(status), .status(200)])

    let (_, response) = try await transport.data(for: Self.request)

    #expect(response.statusCode == status)
    #expect(scripted.attemptCount == 1)
  }

  @Test
  func `rethrows an error that is not transient`() async {
    let (transport, scripted) = transport([.failure(.badURL), .status(200)])

    await #expect(throws: URLError.self) { try await transport.data(for: Self.request) }
    #expect(scripted.attemptCount == 1)
  }

  @Test
  func `gives up after the most retries and returns the last response`() async throws {
    let (transport, scripted) = transport([.status(503)], maximumRetries: 2)

    let (_, response) = try await transport.data(for: Self.request)

    #expect(response.statusCode == 503)
    #expect(scripted.attemptCount == 3)
  }

  @Test
  func `doubles the backoff within the jitter bounds and caps it`() async throws {
    let fullLog = SleepLog()
    let halfLog = SleepLog()
    let (full, _) = transport([.status(503)], log: fullLog, jitter: 1, maximumRetries: 6)
    let (half, _) = transport([.status(503)], log: halfLog, jitter: 0, maximumRetries: 6)

    _ = try await full.data(for: Self.request)
    _ = try await half.data(for: Self.request)

    #expect(fullLog.delays == [1, 2, 4, 8, 16, 30].map { Duration.seconds($0) })
    #expect(halfLog.delays == [0.5, 1, 2, 4, 8, 15].map { Duration.seconds($0) })
  }

  @Test
  func `waits a 429's Retry-After seconds`() async throws {
    let log = SleepLog()
    let (transport, _) = transport(
      [.status(429, headers: ["Retry-After": "7"]), .status(200)],
      log: log
    )

    _ = try await transport.data(for: Self.request)

    #expect(log.delays == [.seconds(7)])
  }

  @Test
  func `waits a 429's Retry-After date`() async throws {
    let log = SleepLog()
    let date = Self.clock.addingTimeInterval(12).formatted(.http)
    let (transport, _) = transport(
      [.status(429, headers: ["Retry-After": date]), .status(200)],
      log: log
    )

    _ = try await transport.data(for: Self.request)

    #expect(log.delays == [.seconds(12)])
  }

  @Test(arguments: ["3600", "999999999999999999999", "1e300"])
  func `returns a 429 whose Retry-After is longer than the policy waits`(
    _ header: String
  ) async throws {
    let (transport, scripted) = transport([.status(429, headers: ["Retry-After": header])])

    let (_, response) = try await transport.data(for: Self.request)

    #expect(response.statusCode == 429)
    #expect(scripted.attemptCount == 1)
  }

  @Test
  func `backs off a 429 that gives no Retry-After`() async throws {
    let log = SleepLog()
    let (transport, _) = transport([.status(429), .status(200)], log: log)

    _ = try await transport.data(for: Self.request)

    #expect(log.delays == [.seconds(1)])
  }

  @Test
  func `stops without another attempt when its task is cancelled`() async {
    let scripted = ScriptedTransport([.failure(.timedOut)])
    let policy = RetryPolicy(sleep: { _ in throw CancellationError() })
    let transport = RetryingTransport(scripted, policy: policy)

    await #expect(throws: CancellationError.self) {
      try await transport.data(for: Self.request)
    }
    #expect(scripted.attemptCount == 1)
  }

  @Test
  func `does not start when its task is already cancelled`() async {
    let (transport, scripted) = transport([.status(200)])

    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return try await transport.data(for: Self.request)
    }

    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(scripted.attemptCount == 0)
  }
}

@Suite
struct `Retry-After header` {
  private func response(_ headers: [String: String]) -> HTTPURLResponse {
    HTTPURLResponse(
      url: URL(string: "https://example.com")!,
      statusCode: 429,
      httpVersion: nil,
      headerFields: headers
    )!
  }

  @Test
  func `reads seconds`() {
    #expect(response(["Retry-After": "30"]).retryAfter() == 30)
  }

  @Test
  func `reads an HTTP date relative to now`() {
    let now = Date(timeIntervalSince1970: 1_741_132_800)
    let header = now.addingTimeInterval(90).formatted(.http)

    #expect(response(["Retry-After": header]).retryAfter(now: now) == 90)
  }

  @Test
  func `treats an HTTP date in the past as no wait`() {
    let now = Date(timeIntervalSince1970: 1_741_132_800)
    let header = now.addingTimeInterval(-90).formatted(.http)

    #expect(response(["Retry-After": header]).retryAfter(now: now) == 0)
  }

  @Test
  func `prefers the rate-limit header and rejects nonsense`() {
    let both = response(["X-Rate-Limit-Retry-After-Seconds": "5", "Retry-After": "30"])

    #expect(both.retryAfter() == 5)
    #expect(response(["Retry-After": "-3"]).retryAfter() == nil)
    #expect(response(["Retry-After": "soon"]).retryAfter() == nil)
    #expect(response([:]).retryAfter() == nil)
  }
}
