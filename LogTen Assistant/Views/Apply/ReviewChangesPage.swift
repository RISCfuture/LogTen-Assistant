import AuditWorkflow
import Corrections
import LogbookModel
import SwiftUI

/// The wizard's first step: every fix LogTen can import, in an outline table with the fields
/// each changes, and how many findings are left to fix by hand afterward.
struct ReviewChangesPage: View {
  let plan: ApplyPlan
  let session: LogbookSession
  let model: ApplyModel

  var body: some View {
    VStack(alignment: .leading) {
      Text("Check each fix before it’s applied. Expand a fix to see the fields it changes.")
        .foregroundStyle(.secondary)
      VStack {
        PlanTable(rows: rows)
        HStack {
          Spacer()
          Text(
            "\(plan.preflight.readyChanges.count) changes to \(plan.flightCount) flights"
          )
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("apply.summary")
        }
        .font(.callout)
      }
      if let handFixCount = model.handFixes?.items.count, handFixCount > 0 {
        InfoNote {
          Text("After applying, fix \(handFixCount) more findings in LogTen.")
        }
        .accessibilityIdentifier("apply.handFixesNote")
      }
      if model.sendsToLogTen {
        ForEach(plan.preflight.warnings, id: \.self) { warning in
          InfoNote { Text(warning.explanation) }
            .accessibilityIdentifier("apply.warning")
        }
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

  private var rows: [PlanRow] {
    PlanRow.rows(for: plan, in: session, recordedDates: model.recordedBefore)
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

/// The fixes to apply as an outline: one row per fix, with its field changes beneath.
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
      case .change(let field, _): Text(field)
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
    }
  }
}

/// Whether a fix will be applied, or was recorded before.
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
        case .change:
          EmptyView()
      }
    }
    .foregroundStyle(.secondary)
  }
}

/// A row of the review table: an approved fix, or a detail disclosed beneath it.
struct PlanRow: Identifiable {
  let id: String
  let content: Content

  /// The details beneath a fix; `nil` for a detail row.
  var children: [Self]?

  /**
   The rows for a plan: the fixes that will be applied, each with its field changes.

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
    return plan.preflight.ready.map { operation in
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
  }

  /// What a row shows.
  enum Content {
    /// A fix: its flight, what it resolves, and whether it will be applied.
    case fix(flight: String, message: String, status: Status)
    /// A field a fix changes, with its current and new values.
    case change(field: String, values: String)
  }

  /// Whether a fix will be applied.
  enum Status {
    /// It will be applied.
    case ready
    /// It will be applied, and an earlier apply recorded it on a date without sending it.
    case recorded(Date)
  }
}
