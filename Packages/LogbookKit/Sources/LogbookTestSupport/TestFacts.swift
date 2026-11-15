public import LogbookModel

/// Facts for findings made in tests: a message, and a value standing for what the rule found.
public struct TestFacts: FindingFacts {
  public var message: String

  /// What the rule found; findings with different values have different identifiers.
  public var value: String

  /// Creates facts with a message and a value.
  public init(_ message: String = "", value: String = "") {
    self.message = message
    self.value = value
  }

  private enum CodingKeys: CodingKey {
    case value
  }
}
