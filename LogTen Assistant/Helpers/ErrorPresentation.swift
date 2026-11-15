import Foundation

nonisolated extension Error {
  /**
   The failure reason and recovery suggestion, when the error carries them.

   Bridging through `NSError` picks up `LocalizedError`'s `failureReason` and
   `recoverySuggestion`, so any `LocalizedError` renders consistently and a plain
   Foundation error contributes whatever its domain supplies.
   */
  var userDetail: String {
    let error = self as NSError
    return [error.localizedFailureReason, error.localizedRecoverySuggestion]
      .compactMap(\.self).joined(separator: " ")
  }

  /**
   A single user-facing string combining the error's headline description with its
   failure reason and recovery suggestion when present.
   */
  var userMessage: String {
    [(self as NSError).localizedDescription, userDetail]
      .filter { !$0.isEmpty }.joined(separator: " ")
  }
}
