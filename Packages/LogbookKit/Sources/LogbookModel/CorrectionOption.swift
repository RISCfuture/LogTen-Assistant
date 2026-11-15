import Foundation

/**
 One way of resolving a finding: a named set of field changes the reviewer can choose, such as
 “Clear SIC” as an alternative to “Clear PIC”, with optional further edits the reviewer can
 include or leave out, such as setting PIC along with total time.

 An option's ``id`` is derived from its base ``changes`` alone, so the same edits keep the same
 identifier from one audit run to the next however the option is titled or whichever optional
 edits it offers, and a reviewer's choice carries forward while the option is still offered.
 The changes an approved option makes are its base changes followed by those of the optional
 edits the reviewer's ``OptionalEditChoices`` include, as ``changes(including:)`` lists them.
 */
public struct CorrectionOption: Identifiable, Hashable, Codable, Sendable {
  /// The content-addressed identifier.
  public let id: CorrectionOptionID

  /// A localized, short imperative title, such as “Clear SIC”.
  public var title: String

  /// A localized line spelling out the effect, such as “SIC becomes 0:00, leaving PIC as
  /// logged.”
  public var detail: String?

  /// The edits the option always makes.
  public let changes: [FieldChange]

  /// Further edits the reviewer can include or leave out, in the order to offer them.
  public let optionalEdits: [OptionalEdit]

  /// Whether the option offers optional edits.
  public var hasOptionalEdits: Bool { !optionalEdits.isEmpty }

  /// Every change the option can make: its base changes, then every optional edit's.
  public var everyChange: [FieldChange] { changes + optionalEdits.flatMap(\.changes) }

  /**
   Creates an option and derives its identifier.

   - Parameters:
     - title: A localized short imperative title.
     - detail: A localized line spelling out the effect.
     - changes: The edits the option always makes.
     - optionalEdits: Further edits the reviewer can include or leave out.
   */
  public init(
    title: String,
    detail: String? = nil,
    changes: [FieldChange],
    optionalEdits: [OptionalEdit] = []
  ) {
    id = CorrectionOptionID(changes: changes)
    self.title = title
    self.detail = detail
    self.changes = changes
    self.optionalEdits = optionalEdits
  }

  /// The optional edits a reviewer's choices include, in offering order.
  public func optionalEdits(includedBy choices: OptionalEditChoices) -> [OptionalEdit] {
    optionalEdits.filter(choices.includes)
  }

  /// The edits the option makes under a reviewer's choices: its base changes, then the changes
  /// of each optional edit the choices include.
  public func changes(including choices: OptionalEditChoices) -> [FieldChange] {
    changes + optionalEdits(includedBy: choices).flatMap(\.changes)
  }
}

/**
 A further edit a ``CorrectionOption`` offers alongside its base changes, which the reviewer
 includes or leaves out, such as “Also Set PIC to 1.5” when total time changes.

 Its ``id`` is derived from its changes, so a reviewer's choice about it carries forward with
 the option.
 */
public struct OptionalEdit: Identifiable, Hashable, Codable, Sendable {
  /// The content-addressed identifier.
  public let id: OptionalEditID

  /// A localized, short imperative title, such as “Also Set PIC to 1.5”.
  public var title: String

  /// The edits made when the reviewer includes this one.
  public let changes: [FieldChange]

  /// Whether the edit is included until the reviewer leaves it out.
  public let isOnByDefault: Bool

  /**
   Creates an optional edit and derives its identifier.

   - Parameters:
     - title: A localized short imperative title.
     - changes: The edits made when the reviewer includes this one.
     - isOnByDefault: Whether the edit is included until the reviewer leaves it out.
   */
  public init(title: String, changes: [FieldChange], isOnByDefault: Bool = true) {
    id = OptionalEditID(changes: changes)
    self.title = title
    self.changes = changes
    self.isOnByDefault = isOnByDefault
  }
}

/**
 A reviewer's choices about the optional edits of correction options: the edits switched away
 from their defaults, so every other edit keeps its own default.

 The choices are keyed by ``OptionalEditID``, which is derived from an edit's changes, so they
 apply to whichever of a finding's options offers the edit.
 */
public struct OptionalEditChoices: Hashable, Codable, Sendable {
  private var overrides: [OptionalEditID: Bool]

  /// Whether every edit keeps its default.
  public var isEmpty: Bool { overrides.isEmpty }

  /// Choices that leave every edit at its default.
  public init() {
    overrides = [:]
  }

  public init(from decoder: any Decoder) throws {
    overrides = try decoder.singleValueContainer().decode([OptionalEditID: Bool].self)
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(overrides)
  }

  /// Whether an edit is included: as the reviewer chose, otherwise as the edit defaults.
  public func includes(_ edit: OptionalEdit) -> Bool {
    overrides[edit.id] ?? edit.isOnByDefault
  }

  /// Includes an edit or leaves it out.
  public mutating func set(_ edit: OptionalEdit, included: Bool) {
    overrides[edit.id] = included == edit.isOnByDefault ? nil : included
  }

  /// The choices with an edit included or left out.
  public func setting(_ edit: OptionalEdit, included: Bool) -> Self {
    var choices = self
    choices.set(edit, included: included)
    return choices
  }
}

/// The content-addressed identifier of a ``CorrectionOption``: the first 20 hexadecimal digits
/// of the SHA-256 digest of the canonical JSON array of its base changes.
public struct CorrectionOptionID: RawRepresentable, Hashable, Comparable, Codable, Sendable,
  CustomStringConvertible
{
  public let rawValue: String

  public var description: String { rawValue }

  public init(rawValue: String) {
    self.rawValue = rawValue
  }

  /// Derives the identifier of a set of changes.
  public init(changes: [FieldChange]) {
    rawValue = changes.contentAddress
  }

  public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// The content-addressed identifier of an ``OptionalEdit``: the first 20 hexadecimal digits of
/// the SHA-256 digest of the canonical JSON array of its changes.
public struct OptionalEditID: RawRepresentable, Hashable, Comparable, Codable,
  CodingKeyRepresentable, Sendable, CustomStringConvertible
{
  public let rawValue: String

  public var description: String { rawValue }

  public init(rawValue: String) {
    self.rawValue = rawValue
  }

  /// Derives the identifier of a set of changes.
  public init(changes: [FieldChange]) {
    rawValue = changes.contentAddress
  }

  public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

extension [FieldChange] {
  private static let contentAddressLength = 20

  /// The first 20 hexadecimal digits of the SHA-256 digest of the changes' canonical JSON array.
  fileprivate var contentAddress: String {
    String(CanonicalJSON.sha256(of: .array(map(\.canonicalJSON))).prefix(Self.contentAddressLength))
  }
}

/// Why a finding's corrections can only be made by hand in LogTen: a record they would change
/// can't be edited as it stands.
public enum CorrectionRestriction: String, Codable, Sendable {
  /// A flight is signed; unlocking it to make the change removes the signature.
  case signed
  /// A flight is locked against editing.
  case locked

  /// A localized warning about the flight itself, whether or not any correction is offered: what
  /// editing it in LogTen takes.
  public var flightWarning: String {
    switch self {
      case .signed:
        String(
          localized:
            "This flight is signed. Editing it in LogTen removes the signature, so it will need signing again.",
          bundle: .module
        )
      case .locked:
        String(
          localized:
            "This flight is locked in LogTen. Unlock it in LogTen to make changes.",
          bundle: .module
        )
    }
  }

  /// The restriction for a set of flights: signed if any is signed, otherwise locked if any is
  /// locked, otherwise none.
  public init?(protecting flights: some Sequence<Flight>) {
    let flights = Array(flights)
    if flights.contains(where: \.isSigned) {
      self = .signed
    } else if flights.contains(where: \.isLocked) {
      self = .locked
    } else {
      return nil
    }
  }
}
