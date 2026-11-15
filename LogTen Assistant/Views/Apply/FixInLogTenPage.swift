import AppKit
import AuditWorkflow
import Corrections
import LogbookModel
import SwiftUI

/// The wizard's last step: what to fix by hand in LogTen, by entry, with a button that shows each
/// entry in LogTen and, after Check Again, which findings the changes cleared.
struct FixInLogTenPage: View {
  let session: LogbookSession
  let model: ApplyModel

  var body: some View {
    VStack(alignment: .leading) {
      FixInLogTenSummary(model: model)
        .foregroundStyle(.secondary)
      if let handFixes = model.handFixes {
        List {
          ForEach(handFixes.entries) { entry in
            HandFixEntrySection(session: session, entry: entry, cleared: model.cleared)
          }
        }
        .listStyle(.bordered)
        .alternatingRowBackgrounds()
        .accessibilityIdentifier("apply.handFixes")
      }
    }
  }
}

/// What to do on the page, or once checked, how many findings cleared.
private struct FixInLogTenSummary: View {
  let model: ApplyModel

  private var total: Int { model.handFixes?.items.count ?? 0 }

  var body: some View {
    Group {
      if model.isChecking {
        HStack {
          ProgressView().controlSize(.small)
          Text("Auditing the logbook…")
        }
      } else if let cleared = model.cleared {
        Text("\(cleared.count) of \(total) findings cleared.")
          .accessibilityIdentifier("apply.clearedSummary")
      } else {
        Text(
          "LogTen Assistant can’t make these changes. Show each entry in LogTen, edit it there, then click Check Again to see which findings your changes cleared."
        )
      }
    }
  }
}

/// One entry's hand fixes, headed by the entry and a button that shows it in LogTen.
private struct HandFixEntrySection: View {
  let session: LogbookSession
  let entry: HandFixList.Entry
  let cleared: Set<FindingID>?

  private var heading: String {
    LogbookLabels(session: session).flight(entry.recordID)
      ?? entry.items.first.map { RuleDisplay.title(of: $0.finding.rule) } ?? ""
  }

  var body: some View {
    Section {
      ForEach(entry.items) { item in
        HandFixRow(item: item, status: HandFixStatus(item: item, cleared: cleared))
      }
    } header: {
      HStack {
        Text(heading)
        Spacer()
        if let flight = session.flight(entry.recordID) {
          ShowInLogTenButton(
            session: session,
            flight: flight,
            accessibilityIdentifier: "apply.handFix.showInLogTen"
          )
          .buttonStyle(.link)
        }
      }
    }
  }
}

/// One finding to fix by hand: the problem, the user's note, the values to enter, and whether
/// the last check cleared it.
private struct HandFixRow: View {
  let item: HandFixList.Item
  let status: HandFixStatus

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      VStack(alignment: .leading, spacing: 4) {
        Text(item.finding.message)
        if !item.note.isEmpty {
          Text(item.note)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("apply.handFix.note")
        }
        ForEach(item.changes) { change in
          HandFixChange(change: change)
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
  let change: ManualChecklistItem

  var body: some View {
    HStack {
      Text("\(change.fieldTitle): \(change.oldValue) → \(change.newValue)")
        .monospacedDigit()
        .textSelection(.enabled)
      CopyValueButton(value: change.newValue)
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
private enum HandFixStatus {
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
}

/// A hand fix's status, once checked.
private struct HandFixStatusLabel: View {
  let status: HandFixStatus

  var body: some View {
    switch status {
      case .pending:
        EmptyView()
      case .cleared:
        Label("Cleared", systemImage: "checkmark.circle.fill")
          .foregroundStyle(.green)
          .accessibilityIdentifier("apply.handFix.cleared")
      case .stillFlagged:
        Label("Still flagged", systemImage: "exclamationmark.circle")
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("apply.handFix.stillFlagged")
    }
  }
}
