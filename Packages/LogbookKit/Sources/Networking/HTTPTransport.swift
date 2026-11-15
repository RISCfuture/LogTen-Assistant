public import Foundation

/// The network layer the data-source clients talk through, so tests can substitute recorded
/// responses and the app can substitute a configured session.
public protocol HTTPTransport: Sendable {
  /// Performs a request and returns the whole response body.
  func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)

  /**
   Performs a request and returns the body as it arrives, for responses too large to hold in
   memory. Cancelling the consuming task, or ending iteration early, cancels the transfer.
   */
  func stream(
    for request: URLRequest
  ) async throws -> (AsyncThrowingStream<Data, any Error>, HTTPURLResponse)
}

/// An ``HTTPTransport`` backed by a `URLSession`.
public struct URLSessionTransport: HTTPTransport {
  private static let chunkSize = 256 * 1_024

  private let session: URLSession

  /// Creates a transport over a session.
  public init(session: URLSession = .shared) {
    self.session = session
  }

  private static func httpResponse(_ response: URLResponse) throws -> HTTPURLResponse {
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    return http
  }

  public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let (data, response) = try await session.data(for: request)
    return (data, try Self.httpResponse(response))
  }

  public func stream(
    for request: URLRequest
  ) async throws -> (AsyncThrowingStream<Data, any Error>, HTTPURLResponse) {
    let (bytes, response) = try await session.bytes(for: request)
    let http = try Self.httpResponse(response)
    let chunks = AsyncThrowingStream<Data, any Error> { continuation in
      let task = Task {
        do {
          var buffer = Data()
          buffer.reserveCapacity(Self.chunkSize)
          for try await byte in bytes {
            buffer.append(byte)
            if buffer.count >= Self.chunkSize {
              continuation.yield(buffer)
              buffer.removeAll(keepingCapacity: true)
            }
          }
          if !buffer.isEmpty { continuation.yield(buffer) }
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
    return (chunks, http)
  }
}
