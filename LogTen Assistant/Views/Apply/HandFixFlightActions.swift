import AppKit
import AuditWorkflow
import Corrections
import LogbookModel
import SwiftUI

/// What to do in LogTen about one entry: for each finding, the problem, the values to enter, the
/// user's note and why the entry can't be changed by import, with whether the last check cleared
/// it.
struct HandFixFlightActions: View {
  let entry: HandFixList.Entry
  let cleared: Set<FindingID>?
  let customFields: [CustomFieldDefinition]

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      ForEach(entry.items) { item in
        HandFixRow(
          item: item,
          status: HandFixStatus(item: item, cleared: cleared),
          customFields: customFields
        )
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// One finding to fix by hand.
private struct HandFixRow: View {
  let item: HandFixList.Item
  let status: HandFixStatus
  let customFields: [CustomFieldDefinition]

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      VStack(alignment: .leading, spacing: 4) {
        Text(item.finding.message)
        ForEach(item.changes, id: \.field.rawValue) { change in
          HandFixChange(change: change, customFields: customFields)
        }
        if let advice = item.advice {
          Text(advice)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("apply.handFix.advice")
        }
        if !item.note.isEmpty {
          Text(item.note)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("apply.handFix.note")
        }
        if let restriction = item.restriction {
          Text(restriction)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("apply.handFix.restriction")
        }
      }
      Spacer()
      HandFixStatusLabel(status: status)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("apply.handFix")
  }
}

/// A field to change by hand, with its current and new values and a button that copies the new
/// value.
private struct HandFixChange: View {
  let change: FieldChange
  let customFields: [CustomFieldDefinition]

  private var isApproachRemoval: Bool {
    change.field == .approachQuantity && change.new == .integer(0)
  }

  private var newValue: String {
    LogbookFormat.auditValue(change.new, of: change.field)
  }

  private var summary: String {
    guard !isApproachRemoval else { return String(localized: "Approach: delete") }
    let title = LogbookFormat.fieldTitle(change.field, customFields: customFields)
    let values = LogbookFormat.auditValues(change.old, change.new, of: change.field)
    return String(localized: "\(title): \(values.first) → \(values.second)")
  }

  var body: some View {
    HStack {
      Text(summary)
        .monospacedDigit()
        .textSelection(.enabled)
      if !isApproachRemoval {
        CopyValueButton(value: newValue)
      }
    }
    .foregroundStyle(.secondary)
  }
}

/// Copies a new value to paste into LogTen.
private struct CopyValueButton: View {
  let value: String

  var body: some View {
    Button("Copy New Value", systemImage: "doc.on.doc") {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(value, forType: .string)
    }
    .labelStyle(.iconOnly)
    .buttonStyle(.borderless)
    .help("Copy “\(value)” to paste into LogTen")
    .accessibilityIdentifier("apply.handFix.copy")
  }
}

/// Where a hand fix stands after the last check.
enum HandFixStatus {
  /// Not checked yet.
  case pending
  /// The audit no longer reports it.
  case cleared
  /// The audit still reports a problem of the same kind with the entry.
  case stillFlagged

  init(item: HandFixList.Item, cleared: Set<FindingID>?) {
    guard let cleared else {
      self = .pending
      return
    }
    self = cleared.contains(item.id) ? .cleared : .stillFlagged
  }

  /// An entry's status: still flagged if any finding is, cleared once every finding is.
  init(entry: HandFixList.Entry, cleared: Set<FindingID>?) {
    let statuses = entry.items.map { Self(item: $0, cleared: cleared) }
    if statuses.contains(.stillFlagged) {
      self = .stillFlagged
    } else if !statuses.isEmpty, statuses.allSatisfy({ $0 == .cleared }) {
      self = .cleared
    } else {
      self = .pending
    }
  }
}

/// A hand fix's status, once checked.
struct HandFixStatusLabel: View {
  let status: HandFixStatus

  var body: some View {
    switch status {
      case .pending:
        EmptyView()
      case .cleared:
        Label("Cleared", systemImage: "checkmark.circle.fill")
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("apply.handFix.cleared")
      case .stillFlagged:
        Label("Still flagged", systemImage: "exclamationmark.circle")
          .foregroundStyle(.red)
          .accessibilityIdentifier("apply.handFix.stillFlagged")
    }
  }
}
