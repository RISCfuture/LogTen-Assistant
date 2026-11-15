public import Foundation

extension HTTPURLResponse {
  private static func wait(from text: String, now: Date) -> TimeInterval? {
    if let seconds = Double(text) {
      return seconds.isFinite && seconds >= 0 ? seconds : nil
    }
    return (try? Date(text, strategy: .http)).map { max(0, $0.timeIntervalSince(now)) }
  }

  /**
   How long the server asked callers to wait before trying again.

   Reads `X-Rate-Limit-Retry-After-Seconds` when present, then `Retry-After`, which is
   either a number of seconds or an HTTP date.

   - Parameter now: The time an HTTP date is measured from.
   - Returns: The wait in seconds, never negative, or `nil` if no header gives one.
   */
  public func retryAfter(now: Date = Date()) -> TimeInterval? {
    let text =
      value(forHTTPHeaderField: "X-Rate-Limit-Retry-After-Seconds")
      ?? value(forHTTPHeaderField: "Retry-After")
    return text.flatMap { Self.wait(from: $0.trimmingCharacters(in: .whitespaces), now: now) }
  }
}
