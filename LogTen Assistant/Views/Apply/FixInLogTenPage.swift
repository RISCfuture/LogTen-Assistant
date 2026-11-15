import AuditWorkflow
import LogbookModel
import SwiftUI

/// The wizard's last step: what to fix by hand in LogTen, by entry, with a button that shows each
/// entry in LogTen and, after Check Again, which findings the changes cleared.
struct FixInLogTenPage: View {
  let session: LogbookSession
  let model: ApplyModel

  var body: some View {
    VStack(alignment: .leading) {
      FixInLogTenSummary(session: session, model: model)
        .foregroundStyle(.secondary)
      if let handFixes = model.handFixes {
        List(handFixes.entries) { entry in
          HandFixFlightRow(session: session, model: model, entry: entry)
        }
        .listStyle(.bordered)
        .alternatingRowBackgrounds()
        .accessibilityIdentifier("apply.handFixes")
      }
    }
    .onDisappear { model.closeOverlay() }
  }
}

/// What to do on the page, or once checked, how many findings cleared.
private struct FixInLogTenSummary: View {
  let session: LogbookSession
  let model: ApplyModel

  private var total: Int { model.handFixes?.items.count ?? 0 }

  var body: some View {
    Group {
      if model.isChecking {
        ProgressView(value: session.loadFraction) {
          Text("Auditing the logbook…")
        }
        .accessibilityIdentifier("apply.checkProgress")
      } else if let cleared = model.cleared {
        Text("\(cleared.count) of \(total) findings cleared.")
          .accessibilityIdentifier("apply.clearedSummary")
      } else {
        Text(
          "LogTen Assistant can’t make these changes. Edit each entry in LogTen, then click Check Again to see which findings your changes cleared."
        )
      }
    }
  }
}

/// One entry to fix by hand: a row naming the flight, with what to change in it below.
private struct HandFixFlightRow: View {
  let session: LogbookSession
  let model: ApplyModel
  let entry: HandFixList.Entry

  @State private var isExpanded = true

  private var customFields: [CustomFieldDefinition] { session.logbook?.customFields ?? [] }

  var body: some View {
    DisclosureGroup(isExpanded: $isExpanded) {
      HandFixFlightActions(entry: entry, cleared: model.cleared, customFields: customFields)
        .padding(.vertical, 4)
    } label: {
      HandFixFlightSummary(session: session, model: model, entry: entry)
    }
    .accessibilityIdentifier("apply.handFixFlight")
  }
}

/// A flight's date, aircraft and route, how many findings it has and where they stand, and the
/// button that edits it in LogTen.
private struct HandFixFlightSummary: View {
  let session: LogbookSession
  let model: ApplyModel
  let entry: HandFixList.Entry

  private var flight: Flight? { session.flight(entry.recordID) }

  private var details: String {
    let places = [flight?.from, flight?.to].compactMap(\.?.preferredIdentifier)
    let route = places.joined(separator: "–")
    return [flight?.aircraft?.registration, route.isEmpty ? nil : route]
      .compactMap(\.self).formatted(.list(type: .and, width: .narrow))
  }

  var body: some View {
    HStack {
      VStack(alignment: .leading) {
        Text(flight?.date.formatted(date: .abbreviated, time: .omitted) ?? "")
          .font(.headline)
        Text(details)
          .foregroundStyle(.secondary)
      }
      Spacer()
      Text("\(entry.items.count) findings")
        .foregroundStyle(.secondary)
      HandFixStatusLabel(status: HandFixStatus(entry: entry, cleared: model.cleared))
      EditInLogTenButton(model: model, recordID: entry.recordID)
    }
  }
}

/// Shows an entry in LogTen and opens the panel listing what to change in it, explaining when
/// LogTen can't show the entry.
private struct EditInLogTenButton: View {
  let model: ApplyModel
  let recordID: RecordID

  @State private var isWorking = false
  @State private var failure: String?

  var body: some View {
    Button("Edit in LogTen") {
      Task { await edit() }
    }
    .disabled(isWorking)
    .accessibilityIdentifier("apply.handFix.editInLogTen")
    .alert(
      "Couldn’t Show the Flight in LogTen",
      isPresented: .init(get: { failure != nil }, set: { if !$0 { failure = nil } })
    ) {
      Button("OK") { failure = nil }
    } message: {
      Text(failure ?? "")
    }
  }

  private func edit() async {
    isWorking = true
    defer { isWorking = false }
    failure = await model.editInLogTen(recordID).flatMap(ShowInLogTenButton.explanation)
  }
}
