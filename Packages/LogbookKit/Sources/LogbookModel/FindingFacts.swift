/**
 What a rule found about the records a finding involves, and how to describe it to the pilot.

 Each rule declares its own facts type beside the check that produces it. The facts' encoded
 form is part of the finding's identity, so it holds what the conclusion rests on: values that
 change the conclusion when they change. The description is computed from the facts, never
 stored.
 */
public protocol FindingFacts: Encodable, Hashable, Sendable {
  /// A localized, one-line description of the problem.
  var message: String { get }

  /// A localized paragraph on why the data is questioned, if the rule gives one.
  var explanation: String? { get }

  /// A localized paragraph on what the pilot should do about it, if the rule gives one.
  var recommendation: String? { get }
}

extension FindingFacts {
  /// No explanation, by default.
  public var explanation: String? { nil }

  /// No recommendation, by default.
  public var recommendation: String? { nil }

  /// Whether these facts equal another finding's, whatever its facts type.
  func isEqual(to other: any FindingFacts) -> Bool {
    (other as? Self) == self
  }
}
