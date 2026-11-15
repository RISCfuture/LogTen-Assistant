import AppKit
import AuditWorkflow
import Corrections
import LogbookModel
import SwiftUI

/// The wizard's first step: every approved fix in an outline table, whether it can be imported,
/// and what to change by hand when it can't.
struct ReviewChangesPage: View {
  let plan: ApplyPlan
  let session: LogbookSession
  let model: ApplyModel

  @State private var showsOnlyManualChanges = false

  var body: some View {
    VStack(alignment: .leading) {
      ReviewExplanation(hasExcluded: !plan.preflight.excluded.isEmpty)
      VStack {
        PlanTable(rows: shownRows)
        HStack {
          if hasBothKinds {
            Toggle("Show only changes to make by hand", isOn: $showsOnlyManualChanges)
              .accessibilityIdentifier("apply.showsOnlyManualChanges")
          }
          Spacer()
          if !plan.preflight.ready.isEmpty {
            Text(
              "\(plan.preflight.readyChanges.count) changes to \(plan.flightCount) flights"
            )
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("apply.summary")
          }
        }
        .font(.callout)
      }
      if model.sendsToLogTen {
        ForEach(plan.preflight.warnings, id: \.self) { warning in
          InfoNote { Text(warning.explanation) }
            .accessibilityIdentifier("apply.warning")
        }
      }
      if plan.preflight.ready.isEmpty {
        InfoNote {
          Text(
            "None of these fixes can be imported into LogTen. Expand each one for the values to change by hand."
          )
        }
        .accessibilityIdentifier("apply.nothingToImport")
      }
      if let latest = recordedDates.max() {
        InfoNote {
          RecordedBeforeNote(
            count: recordedDates.count,
            latest: latest,
            sendsToLogTen: model.sendsToLogTen
          )
        }
        .accessibilityIdentifier("apply.recordedNote")
      }
    }
  }

  private var recordedDates: [Date] { Array(model.recordedBefore.values) }

  private var hasBothKinds: Bool {
    !plan.preflight.ready.isEmpty && !plan.preflight.excluded.isEmpty
  }

  private var shownRows: [PlanRow] {
    let rows = PlanRow.rows(for: plan, in: session, recordedDates: model.recordedBefore)
    return showsOnlyManualChanges ? rows.filter(\.isExcluded) : rows
  }
}

/// How to read the review table.
private struct ReviewExplanation: View {
  let hasExcluded: Bool

  var body: some View {
    VStack(alignment: .leading) {
      Text("Check each fix before it’s applied. Expand a fix to see the fields it changes.")
      if hasExcluded {
        Text(
          "LogTen can’t import fixes marked “Can’t import”; hold the pointer over the mark to see why. Expand one for the values to change by hand."
        )
      }
    }
    .foregroundStyle(.secondary)
  }
}

/// Says that some of the fixes were recorded before and never sent, and what applying them
/// again does.
private struct RecordedBeforeNote: View {
  let count: Int
  let latest: Date
  let sendsToLogTen: Bool

  var body: some View {
    VStack(alignment: .leading) {
      RecordedFixesNote(count: count, latest: latest)
      if sendsToLogTen {
        Text(
          "Recording didn’t change the logbook, so they’re still approved. Applying sends them to LogTen now."
        )
        .foregroundStyle(.secondary)
      } else {
        Text(
          "Recording doesn’t change the logbook, so they’re still approved. Applying records new packages for them."
        )
        .foregroundStyle(.secondary)
      }
    }
  }
}

/// The approved fixes as an outline: one row per fix, with its field changes, or what to change
/// by hand when LogTen can't import it, beneath.
private struct PlanTable: View {
  let rows: [PlanRow]

  var body: some View {
    Table(rows, children: \.children) {
      TableColumn("Flight") { row in PlanFlightCell(content: row.content) }
        .width(min: 160, ideal: 220)
      TableColumn("Change") { row in PlanChangeCell(content: row.content) }
        .width(min: 160, ideal: 220)
      TableColumn("Status") { row in PlanStatusCell(content: row.content) }
        .width(min: 100, ideal: 125)
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .accessibilityIdentifier("apply.planTable")
  }
}

/// A row's flight, or for a detail row the field it concerns.
private struct PlanFlightCell: View {
  let content: PlanRow.Content

  var body: some View {
    switch content {
      case .fix(let flight, _, _): Text(flight).help(flight)
      case let .change(field, _), let .manualChange(field, _, _): Text(field)
    }
  }
}

/// What a row changes: the fix's description or a field's values.
private struct PlanChangeCell: View {
  let content: PlanRow.Content

  var body: some View {
    switch content {
      case .fix(_, let message, _):
        Text(message).help(message)
      case .change(_, let values):
        Text(values).monospacedDigit().textSelection(.enabled)
      case let .manualChange(_, values, newValue):
        HStack {
          Text(values).monospacedDigit().textSelection(.enabled)
          CopyValueButton(value: newValue)
        }
    }
  }
}

/// Whether a fix will be applied, or that a field must be changed by hand.
private struct PlanStatusCell: View {
  let content: PlanRow.Content

  var body: some View {
    Group {
      switch content {
        case .fix(_, _, .ready):
          Text("Ready")
        case .fix(_, _, .recorded(let date)):
          Text("Recorded \(date, format: .dateTime.month().day())")
            .help(RecordedFixText.note(recordedAt: date))
            .accessibilityIdentifier("apply.operation.recorded")
        case .fix(_, _, .excluded(let reasons)):
          Label("Can’t import", systemImage: "exclamationmark.triangle.fill")
            .symbolRenderingMode(.multicolor)
            .help(reasons)
            .accessibilityIdentifier("apply.operation.excluded")
        case .manualChange:
          Text("Change by hand")
        case .change:
          EmptyView()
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
    .accessibilityIdentifier("apply.checklistItem.copy")
  }
}

/// A row of the review table: an approved fix, or a detail disclosed beneath it.
struct PlanRow: Identifiable {
  let id: String
  let content: Content

  /// The details beneath a fix; `nil` for a detail row.
  var children: [Self]?

  /// Whether the row is a fix LogTen can't import.
  var isExcluded: Bool {
    if case .fix(_, _, .excluded) = content { true } else { false }
  }

  /**
   The rows for a plan: the fixes that will be applied, each with its field changes, then those
   LogTen can't import, each with the changes to make by hand.

   - Parameters:
     - plan: The plan.
     - session: The session, whose logbook names the flights and fields.
     - recordedDates: When fixes in the plan were recorded by an earlier apply, by finding.
   - Returns: The top-level rows.
   */
  static func rows(
    for plan: ApplyPlan,
    in session: LogbookSession,
    recordedDates: [FindingID: Date]
  ) -> [Self] {
    let labels = LogbookLabels(session: session)
    let ready = plan.preflight.ready.map { operation in
      Self(
        id: operation.id,
        content: .fix(
          flight: labels.flight(of: operation.recordIDs),
          message: operation.message,
          status: recordedDates[operation.findingID].map(Status.recorded) ?? .ready
        ),
        children: operation.changes.map { change in
          Self(
            id: "\(operation.id)/\(change.recordID.rawValue)/\(change.field.rawValue)",
            content: .change(field: labels.field(change.field), values: labels.values(of: change))
          )
        }
      )
    }
    let excluded = plan.preflight.excluded.map { excluded in
      let operation = excluded.operation
      let manualChanges = plan.preflight.checklist.items
        .filter { $0.operationID == operation.id }
        .map { item in
          Self(
            id: item.id,
            content: .manualChange(
              field: labels.field(item.change.field),
              values: "\(item.oldValue) → \(item.newValue)",
              newValue: item.newValue
            )
          )
        }
      return Self(
        id: operation.id,
        content: .fix(
          flight: labels.flight(of: operation.recordIDs),
          message: operation.message,
          status: .excluded(excluded.issues.map(\.explanation).joined(separator: "\n"))
        ),
        children: manualChanges
      )
    }
    return ready + excluded
  }

  /// What a row shows.
  enum Content {
    /// A fix: its flight, what it resolves, and whether it will be applied.
    case fix(flight: String, message: String, status: Status)
    /// A field a fix changes, with its current and new values.
    case change(field: String, values: String)
    /// A field to change by hand in LogTen, with its values and the new value to copy.
    case manualChange(field: String, values: String, newValue: String)
  }

  /// Whether a fix will be applied.
  enum Status {
    /// It will be applied.
    case ready
    /// It will be applied, and an earlier apply recorded it on a date without sending it.
    case recorded(Date)
    /// LogTen can't import it, for the reasons given, so it must be made by hand.
    case excluded(String)
  }
}
