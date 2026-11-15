import Foundation
import Testing

@testable import LogTen_Assistant

private struct Failure: LocalizedError {
  var errorDescription: String? { "Couldn’t do it." }
  var failureReason: String? { "The disk is full." }
  var recoverySuggestion: String? { "Free some space." }
}

private struct Bare: LocalizedError {
  var errorDescription: String? { "Couldn’t do it." }
}

@Suite
struct `Error presentation` {
  @Test
  func `joins the description, reason and suggestion`() {
    #expect(Failure().userMessage == "Couldn’t do it. The disk is full. Free some space.")
    #expect(Failure().userDetail == "The disk is full. Free some space.")
  }

  @Test
  func `omits what the error doesn't carry`() {
    #expect(Bare().userMessage == "Couldn’t do it.")
    #expect(Bare().userDetail.isEmpty)
  }
}
