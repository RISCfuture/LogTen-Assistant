public import Foundation
public import LogbookModel

/// What the user decided about a finding.
public enum ReviewDecision: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
  /// Not reviewed yet.
  case unreviewed
  /// The finding is right and its chosen correction should be applied.
  case correction
  /// The finding is right, and the pilot will correct the entry by hand in LogTen.
  case fixInLogTen = "fix_in_logten"
  /// The entry is to be kept as logged: the finding is wrong, or the record is intentional.
  case falsePositive = "false_positive"
  /// The finding can't be decided without more evidence.
  case needsEvidence = "needs_evidence"
}

/// A decision about one finding, with the user's note.
public struct ReviewRecord: Identifiable, Hashable, Codable, Sendable {
  /// The finding decided.
  public var findingID: FindingID

  /// The decision.
  public var decision: ReviewDecision

  /// The correction option chosen, for a ``ReviewDecision/correction`` decision.
  public var correctionOptionID: CorrectionOptionID?

  /// The reviewer's choices about the chosen option's optional edits.
  public var optionalEditChoices: OptionalEditChoices

  /// The user's own words about the decision, such as a reminder of what to change in LogTen.
  public var note: String

  /// When the decision was made.
  public var decidedAt: Date

  /// The record's identifier, which is its finding's.
  public var id: FindingID { findingID }

  /// Creates a review record.
  public init(
    findingID: FindingID,
    decision: ReviewDecision,
    correctionOptionID: CorrectionOptionID? = nil,
    optionalEditChoices: OptionalEditChoices = OptionalEditChoices(),
    note: String = "",
    decidedAt: Date
  ) {
    self.findingID = findingID
    self.decision = decision
    self.correctionOptionID = correctionOptionID
    self.optionalEditChoices = optionalEditChoices
    self.note = note
    self.decidedAt = decidedAt
  }

  /// Decodes a record; one without optional-edit choices leaves every edit at its default.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    findingID = try container.decode(FindingID.self, forKey: .findingID)
    decision = try container.decode(ReviewDecision.self, forKey: .decision)
    correctionOptionID = try container.decodeIfPresent(
      CorrectionOptionID.self,
      forKey: .correctionOptionID
    )
    optionalEditChoices =
      try container.decodeIfPresent(OptionalEditChoices.self, forKey: .optionalEditChoices)
      ?? OptionalEditChoices()
    note = try container.decode(String.self, forKey: .note)
    decidedAt = try container.decode(Date.self, forKey: .decidedAt)
  }
}
