/**
 A problem or question about one or more logbook records, produced by an audit or regulation
 rule.

 A finding's ``id`` is content-addressed: it is derived from the rule, the records involved and
 the ``facts`` the rule found, so re-running an audit over unchanged data yields the same
 identifiers, and review decisions can carry forward. Different facts produce a new identifier.
 The severity and corrections are not part of the identifier.

 A finding offers zero or more ``corrections``, alternative ways of resolving it from which the
 reviewer picks one. When a flight a correction would change is signed or locked, the
 correction can't be applied through LogTen's import, and ``correctionRestriction`` says why;
 approving it adds the change to the manual checklist instead.
 */
public struct Finding: Identifiable, Hashable, Sendable {
  /// The content-addressed identifier.
  public let id: FindingID

  /// The rule that produced the finding.
  public let rule: RuleID

  /// The records involved, sorted.
  public let recordIDs: [RecordID]

  /// How serious the problem is.
  public var severity: Severity

  /// What the rule found, which also describes the finding.
  public let facts: any FindingFacts

  /// The alternative ways of resolving the finding, in the order to offer them.
  public var corrections: [CorrectionOption]

  /// Why the corrections can only be made by hand in LogTen, if a flight they involve is signed
  /// or locked.
  public var correctionRestriction: CorrectionRestriction?

  /// The regulation or document that supports the rule, such as “14 CFR 61.57(c)”.
  public var citation: String?

  /// A localized, one-line description of the problem.
  public var message: String { facts.message }

  /// A localized paragraph on why the data is questioned, if the rule gives one.
  public var explanation: String? { facts.explanation }

  /// A localized paragraph on what the pilot should do about it, if the rule gives one.
  public var recommendation: String? { facts.recommendation }

  /**
   Creates a finding and derives its identifier.

   - Parameters:
     - rule: The rule that produced the finding.
     - recordIDs: The records involved, in any order.
     - facts: What the rule found.
     - severity: How serious the problem is.
     - corrections: Alternative ways of resolving the finding.
     - citation: The supporting regulation or document.
   */
  public init(
    rule: RuleID,
    recordIDs: some Sequence<RecordID>,
    facts: some FindingFacts,
    severity: Severity = .suggestion,
    corrections: [CorrectionOption] = [],
    citation: String? = nil
  ) {
    let sortedIDs = recordIDs.sorted()
    id = FindingID(rule: rule, recordIDs: sortedIDs, facts: facts)
    self.rule = rule
    self.recordIDs = sortedIDs
    self.severity = severity
    self.facts = facts
    self.corrections = corrections
    self.citation = citation
  }

  public static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.id == rhs.id && lhs.rule == rhs.rule && lhs.recordIDs == rhs.recordIDs
      && lhs.severity == rhs.severity && lhs.corrections == rhs.corrections
      && lhs.correctionRestriction == rhs.correctionRestriction && lhs.citation == rhs.citation
      && lhs.facts.isEqual(to: rhs.facts)
  }

  /// The correction option with an identifier, if the finding offers it.
  public func correction(_ id: CorrectionOptionID?) -> CorrectionOption? {
    corrections.first { $0.id == id }
  }

  /**
   The finding as it applies to flights that may be signed or locked: with the reason its
   corrections can only be made by hand, when any flight it involves or would change is
   protected. The corrections stay, so the reviewer sees the values to enter.

   - Parameter flights: The logbook's flights, by identifier.
   - Returns: The finding, restricted if it offers corrections and a flight it touches is signed
     or locked.
   */
  public func markingCorrectionRestriction(on flights: [RecordID: Flight]) -> Self {
    guard !corrections.isEmpty else { return self }
    let touched = recordIDs + corrections.flatMap { $0.everyChange.map(\.recordID) }
    let protected = touched.compactMap { flights[$0] }
    guard let restriction = CorrectionRestriction(protecting: protected) else { return self }
    var restricted = self
    restricted.correctionRestriction = restriction
    return restricted
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(id)
    hasher.combine(severity)
    hasher.combine(corrections)
  }
}

/// The content-addressed identifier of a ``Finding``: the first 20 hexadecimal digits of the
/// SHA-256 digest of its rule, its sorted records and its facts.
public struct FindingID: RawRepresentable, Hashable, Comparable, Codable, Sendable,
  CustomStringConvertible
{
  private static let length = 20

  public let rawValue: String

  public var description: String { rawValue }

  public init(rawValue: String) {
    self.rawValue = rawValue
  }

  /// Derives the identifier for a rule, its records and its facts.
  public init(rule: RuleID, recordIDs: [RecordID], facts: some FindingFacts) {
    let key = IdentityKey(rule: rule, recordIDs: recordIDs.sorted(), facts: facts)
    rawValue = String(CanonicalJSON.sha256(encoding: key).prefix(Self.length))
  }

  public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

  private struct IdentityKey<Facts: FindingFacts>: Encodable {
    let rule: RuleID
    let recordIDs: [RecordID]
    let facts: Facts
  }
}

/// How serious a finding is.
public enum Severity: String, CaseIterable, Comparable, Codable, Sendable {
  /// The entry is unusual or incomplete, and worth a look.
  case suggestion
  /// The entry is probably wrong.
  case questionable
  /// The entry is certainly wrong.
  case discrepancy

  private static let formerNames: [String: Self] = [
    "review": .suggestion,
    "probable": .questionable,
    "warning": .questionable,
    "error": .discrepancy
  ]

  private var rank: Int {
    switch self {
      case .suggestion: 0
      case .questionable: 1
      case .discrepancy: 2
    }
  }

  /// Decodes a severity, reading the tiers' former names: `review` as ``suggestion``, `probable`
  /// and `warning` as ``questionable``, and `error` as ``discrepancy``.
  public init(from decoder: any Decoder) throws {
    let name = try decoder.singleValueContainer().decode(String.self)
    guard let severity = Self(rawValue: name) ?? Self.formerNames[name] else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Unknown severity “\(name)”")
      )
    }
    self = severity
  }

  public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

/// A proposed edit to one field of one logbook record.
public struct FieldChange: Hashable, Codable, Sendable {
  /// LogTen's import key for the flight, which a `logten://` package needs to address the
  /// entry; `nil` for records that have none.
  public var flightKey: String?

  /// The record to change.
  public var recordID: RecordID

  /// The field to change.
  public var field: LogTenFieldKey

  /// The value the record holds now, which must still match before the change is applied.
  public var old: FieldValue

  /// The value to write.
  public var new: FieldValue

  /// The change as canonical JSON, for content-addressed identifiers.
  public var canonicalJSON: JSONValue {
    [
      "flightKey": flightKey.map(JSONValue.string) ?? .null,
      "recordID": .string(recordID.rawValue),
      "field": .string(field.rawValue),
      "old": old.jsonValue,
      "new": new.jsonValue
    ]
  }

  /// Creates a field change.
  public init(
    flightKey: String?,
    recordID: RecordID,
    field: LogTenFieldKey,
    old: FieldValue,
    new: FieldValue
  ) {
    self.flightKey = flightKey
    self.recordID = recordID
    self.field = field
    self.old = old
    self.new = new
  }
}
