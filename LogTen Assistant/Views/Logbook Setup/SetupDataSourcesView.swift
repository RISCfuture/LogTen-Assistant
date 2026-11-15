import LogbookModel
import SwiftUI

/// Logbook Setup ▸ Data Sources: the FlySto token and the downloads the audit can use, each
/// optional, with a spinner on the row whose task is running and the result of the last one.
struct SetupDataSourcesView: View {
  let session: LogbookSession

  var body: some View {
    Form {
      SetupStatusSection(session: session)
      SetupFlyStoSection(session: session)
      SetupAirportDataSection(session: session)
    }
    .formStyle(.grouped)
    .accessibilityIdentifier("logbookSetup.dataSources")
  }
}

/// The last task's result, shown only while there is one and no task is running.
private struct SetupStatusSection: View {
  let session: LogbookSession

  var body: some View {
    if session.activity == nil, let status = session.dataSourceStatus {
      Section {
        Text(status)
          .foregroundStyle(.secondary)
          .accessibilityIdentifier("logbookSetup.status")
      }
    }
  }
}

/// A row's value, or a spinner in its place while the row's task and the audit after it run.
private struct DataTaskValue<Value: View>: View {
  let session: LogbookSession
  let kind: Activity.Kind
  @ViewBuilder let value: Value

  var body: some View {
    if let activity = session.activity, activity.kind == kind {
      ProgressView(value: session.activityFraction)
        .progressViewStyle(.circular)
        .controlSize(.small)
        .help(activity.title)
        .accessibilityLabel(activity.title)
    } else {
      value
    }
  }
}

/// The FlySto token, and syncing the logs it gives access to.
private struct SetupFlyStoSection: View {
  let session: LogbookSession

  @State private var accounts = AccountsModel()
  @State private var isEditingToken = false

  var body: some View {
    Section {
      LabeledContent("API Token") {
        HStack {
          Text(session.hasFlyStoToken ? "Saved in Keychain" : "Not set up")
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("logbookSetup.flyStoToken")
          Button(session.hasFlyStoToken ? "Change…" : "Set Up…") { isEditingToken = true }
            .accessibilityIdentifier("logbookSetup.setUpFlySto")
        }
      }
      LabeledContent("Records") {
        HStack {
          DataTaskValue(session: session, kind: .flyStoSync) {
            Text(session.flyStoRecordCount, format: .number)
          }
          Button("Sync Now") { Task { await session.syncFlySto() } }
            .disabled(!session.canStartDataTask || !session.hasFlyStoToken)
            .accessibilityIdentifier("logbookSetup.syncFlySto")
        }
      }
    } header: {
      Text("FlySto")
    } footer: {
      Text("FlySto parses your aircraft’s data logs. The audit compares them with your entries.")
    }
    .onAppear { accounts.load() }
    .sheet(isPresented: $isEditingToken, onDismiss: session.refreshFlyStoAccount) {
      AccountCredentialsSheet(model: accounts, service: .flySto)
    }
  }
}

/// The FAA's airport and approach data.
private struct SetupAirportDataSection: View {
  let session: LogbookSession

  var body: some View {
    Section {
      LabeledContent("NASR Cycle") {
        HStack {
          DataTaskValue(session: session, kind: .nasrUpdate) {
            if let cycle = session.airportCycle {
              Text(cycle, format: LogbookFormat.cycleDate)
                .environment(\.timeZone, .gmt)
            } else {
              Text("Not downloaded")
            }
          }
          Button("Update") { Task { await session.updateNASR() } }
            .disabled(!session.canStartDataTask)
            .accessibilityIdentifier("logbookSetup.updateNASR")
        }
      }
      LabeledContent("CIFP Cycle") {
        HStack {
          DataTaskValue(session: session, kind: .approachDataUpdate) {
            if let cycle = session.approachCycle {
              Text(cycle, format: LogbookFormat.cycleDate)
                .environment(\.timeZone, .gmt)
            } else {
              Text(session.hasApproachData ? "Added by hand" : "Not downloaded")
            }
          }
          Button("Update") { Task { await session.updateApproachData() } }
            .disabled(!session.canStartDataTask)
            .accessibilityIdentifier("logbookSetup.updateCIFP")
        }
      }
    } header: {
      Text("Airport Data")
    } footer: {
      Text(
        "Airport data lets the audit check your places, and approach data lets it check the approaches you logged."
      )
    }
  }
}

#Preview("Not Set Up", traits: .sampleSession { $0.hasFlyStoToken = false }) {
  @Environment(LogbookSession.self)
  @Previewable var session
  SetupDataSourcesView(session: session)
}

#Preview(
  "Updating NASR",
  traits: .sampleSession { session in
    session.activity = Activity(
      title: String(localized: "Updating NASR data…"),
      kind: .nasrUpdate
    )
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  SetupDataSourcesView(session: session)
}
