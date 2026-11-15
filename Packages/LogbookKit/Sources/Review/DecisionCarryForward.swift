public import LogbookModel

/**
 Carries review decisions from one audit run to the next, keeping a decision only while the
 data it was made about is unchanged.

 A decision carries forward when every record its finding involves has the same fingerprint in
 both runs and the new run produced a finding with the same identifier, which is derived from
 the rule, records and facts. A reviewed finding the new run no longer produces, whose records
 are unchanged and which no other finding of the same rule and records replaces, is kept as a
 retired finding so the decision stays reachable without reappearing as a new alert. Any other
 decision is dropped, and the finding must be reviewed again.

 An approved correction carries forward only while the new finding still offers the option that
 was chosen; otherwise the finding must be reviewed again, so a different option is never
 applied in its place.
 */
public enum DecisionCarryForward {
  /**
   Carries decisions from a previous run to the current one.

   - Parameters:
     - decisions: The decisions made against `previous`.
     - previous: The run the decisions were made against.
     - current: The new run.
   - Returns: The decisions that still apply, and retired findings.
   */
  public static func carry(
    _ decisions: [ReviewRecord],
    from previous: ReviewedAudit,
    to current: ReviewedAudit
  ) -> CarryForwardResult {
    let old = Dictionary(previous.findings.map { ($0.id, $0) }) { first, _ in first }
    let new = Dictionary(current.findings.map { ($0.id, $0) }) { first, _ in first }
    var result = CarryForwardResult(sourceAuditID: previous.identity)

    for decision in decisions {
      guard let finding = old[decision.findingID],
        recordsUnchanged(finding, previous: previous, current: current)
      else { continue }
      if let replacement = new[finding.id] {
        if decision.isOffered(by: replacement) { result.decisions[finding.id] = decision }
      } else if !isSuperseded(finding, in: new.values) {
        result.retired.append(RetiredFinding(finding: finding, decision: decision))
      }
    }
    return result
  }

  private static func recordsUnchanged(
    _ finding: ReviewedFinding,
    previous: ReviewedAudit,
    current: ReviewedAudit
  ) -> Bool {
    finding.recordIDs.allSatisfy { id in
      guard let before = previous.recordFingerprints[id], let after = current.recordFingerprints[id]
      else { return false }
      return before == after
    }
  }

  private static func isSuperseded(
    _ finding: ReviewedFinding,
    in current: some Sequence<ReviewedFinding>
  ) -> Bool {
    current.contains { $0.rule == finding.rule && $0.recordIDs == finding.recordIDs }
  }
}

extension ReviewRecord {
  /// Whether the record's chosen correction option, if it has one, is among a finding's.
  fileprivate func isOffered(by finding: ReviewedFinding) -> Bool {
    guard let correctionOptionID else { return true }
    return finding.correctionOptionIDs.contains(correctionOptionID)
  }
}

/// The decisions carried from one audit run to the next.
public struct CarryForwardResult: Hashable, Sendable {
  /// The run the decisions were made against.
  public var sourceAuditID: AuditIdentity

  /// The decisions that still apply, by finding in the current run.
  public var decisions: [FindingID: ReviewRecord]

  /// Reviewed findings the current run no longer produces, kept with their decisions.
  public var retired: [RetiredFinding]

  /// Creates an empty result.
  public init(sourceAuditID: AuditIdentity) {
    self.sourceAuditID = sourceAuditID
    decisions = [:]
    retired = []
  }
}

/// A reviewed finding that a later run no longer produces although its records are unchanged.
public struct RetiredFinding: Hashable, Sendable {
  /// The finding as it was reviewed.
  public var finding: ReviewedFinding

  /// The decision made about it.
  public var decision: ReviewRecord

  /// Creates a retired finding.
  public init(finding: ReviewedFinding, decision: ReviewRecord) {
    self.finding = finding
    self.decision = decision
  }
}
