import AuditWorkflow
import FlightSources
import LogbookModel
import SwiftUI

/// The gap between the page's sections, wider than the gap within one.
private let sectionSpacing = 24.0

/// Audit & Fix ▸ Data Sources: the running task or the last one's result at the top, then how
/// much of each aircraft's flying the evidence covers, then each source, how fresh it is, and the
/// buttons that update it, on one scrolling page.
///
/// The coverage table scrolls its own rows under the pointer; the page scrolls everywhere else.
struct DataSourcesView: View {
  let session: LogbookSession

  /// The widest the page's content grows, so values and their buttons stay close to their
  /// labels in a wide content column.
  @ScaledMetric private var contentMaxWidth = 640.0

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: sectionSpacing) {
        DataTaskStatus(session: session)
        CoverageSection(session: session)
        SourcesSections(session: session)
      }
      .padding()
      .frame(maxWidth: contentMaxWidth)
      .frame(maxWidth: .infinity)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("dataSources")
  }
}

/// The running task with Stop, or the last task's result, shown only while there is one.
private struct DataTaskStatus: View {
  let session: LogbookSession

  var body: some View {
    if let activity = session.activity {
      HStack {
        ActivityProgress(activity: activity, fraction: session.activityFraction)
        if session.dataTask != nil {
          Button("Stop") { session.stopDataTask() }
            .accessibilityIdentifier("dataSources.stop")
        }
      }
    } else if let status = session.dataSourceStatus {
      InfoNote {
        Text(status)
          .accessibilityIdentifier("dataSources.status")
      }
    }
  }
}

/// A running data-source task's progress bar.
private struct ActivityProgress: View {
  let activity: Activity
  let fraction: Double?

  var body: some View {
    ProgressView(activity.title, value: fraction).progressViewStyle(.linear)
  }
}

/// A section's title and what it shows.
private struct SectionHeading: View {
  let title: LocalizedStringKey
  let explanation: LocalizedStringKey

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
      Text(explanation)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

/// How much of each aircraft's flying the evidence covers.
private struct CoverageSection: View {
  let session: LogbookSession

  private var coverage: [AircraftCoverage] {
    guard let logbook = session.logbook else { return [] }
    return session.auditRun?.coverage(of: logbook) ?? []
  }

  var body: some View {
    VStack(alignment: .leading) {
      SectionHeading(
        title: "Coverage",
        explanation:
          "A flight without FlySto or ADS-B evidence can’t be compared with what the aircraft did."
      )
      if coverage.isEmpty {
        Text("No aircraft flown.")
          .foregroundStyle(.secondary)
      } else {
        CoverageTable(coverage: coverage, timeZone: session.settings.pilot.homeTimeZone)
      }
    }
  }
}

/// Each aircraft's coverage in a sortable table of fixed height that scrolls its own rows, so a
/// logbook with many aircraft doesn't push the sources below it down the page.
private struct CoverageTable: View {
  let coverage: [AircraftCoverage]
  let timeZone: TimeZone

  @ScaledMetric private var height = 180.0
  @State private var sortOrder = [KeyPathComparator(\AircraftCoverage.flightCount, order: .reverse)]

  private var rows: [AircraftCoverage] { coverage.sorted(using: sortOrder) }

  var body: some View {
    Table(rows, sortOrder: $sortOrder) {
      TableColumn("Aircraft", value: \.registration)
        .width(min: 64, ideal: 72)
      TableColumn("Flights", value: \.flightCount) { aircraft in
        Text(aircraft.flightCount, format: .number).monospacedDigit()
      }
      .width(min: 48, ideal: 56)
      .alignment(.trailing)
      TableColumn("FlySto", value: \.flyStoCount) { aircraft in
        Text(aircraft.flyStoCount, format: .number).monospacedDigit()
      }
      .width(min: 48, ideal: 56)
      .alignment(.trailing)
      TableColumn("ADS-B", value: \.adsbCount) { aircraft in
        Text(aircraft.adsbCount, format: .number).monospacedDigit()
      }
      .width(min: 48, ideal: 56)
      .alignment(.trailing)
      TableColumn("Flown") { aircraft in
        CoverageDates(coverage: aircraft, timeZone: timeZone)
      }
      .width(min: 180, ideal: 200)
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .frame(height: height)
    .accessibilityIdentifier("dataSources.coverage")
  }
}

/// The span of an aircraft's entries.
private struct CoverageDates: View {
  let coverage: AircraftCoverage
  let timeZone: TimeZone

  var body: some View {
    if let first = coverage.firstFlight, let last = coverage.lastFlight {
      Text("\(LogbookFormat.date(first, in: timeZone)) – \(LogbookFormat.date(last, in: timeZone))")
        .foregroundStyle(.secondary)
    }
  }
}

/// FlySto, ADS-B and airport data, each explained above a table of what it holds and the
/// buttons that update it.
private struct SourcesSections: View {
  let session: LogbookSession

  var body: some View {
    VStack(alignment: .leading, spacing: sectionSpacing) {
      VStack(alignment: .leading) {
        SectionHeading(
          title: "FlySto",
          explanation:
            "FlySto parses the aircraft’s data logs. **Sync Now** fetches logs added since the last sync; you can also drop a CSV export and its web archive on the window."
        )
        SourceTable(facts: FlyStoFact.facts(hasToken: session.hasFlyStoToken)) { fact in
          FlyStoValue(fact: fact, session: session)
        } action: { fact in
          FlyStoAction(fact: fact, session: session)
        }
        .accessibilityIdentifier("dataSources.flySto")
      }
      VStack(alignment: .leading) {
        SectionHeading(
          title: "ADS-B",
          explanation:
            "Traces come from the adsb.lol archive, under the Open Database License (ODbL)."
        )
        ADSBDownloadRow(job: session.adsbDownload)
        SourceTable(facts: ADSBFact.allCases) { fact in
          ADSBValue(fact: fact, session: session)
        } action: { fact in
          ADSBAction(fact: fact, session: session)
        }
        .accessibilityIdentifier("dataSources.adsb")
      }
      VStack(alignment: .leading) {
        SectionHeading(
          title: "Airport Data",
          explanation:
            "FAA data for checking airports, approaches and night, published in 28-day cycles."
        )
        SourceTable(facts: ReferenceFact.allCases) { fact in
          ReferenceValue(fact: fact, session: session)
        } action: { fact in
          ReferenceAction(fact: fact, session: session)
        }
        .accessibilityIdentifier("dataSources.airportData")
      }
    }
  }
}

/// A fact about a source: a row of its table.
private protocol SourceFact: Identifiable {
  /// The fact's name in the table's first column.
  var label: LocalizedStringKey { get }
}

/// A source's facts in an alternating-row table without headers, with each fact's name, its
/// value, and the button that updates it on the trailing edge. Every source's table has the same
/// columns, so the tables line up down the page.
private struct SourceTable<Fact: SourceFact, Value: View, Action: View>: View {
  let facts: [Fact]
  @ViewBuilder let value: (Fact) -> Value
  @ViewBuilder let action: (Fact) -> Action

  /// The height of a small button, which every row is given so all rows match and the table's
  /// height follows from the number of rows.
  @ScaledMetric private var contentHeight = 22.0
  /// The space a row adds around its content.
  @ScaledMetric private var rowPadding = 7.0
  @ScaledMetric private var labelWidth = 120.0
  @ScaledMetric private var actionWidth = 110.0

  var body: some View {
    Table(facts) {
      TableColumn("Item") { fact in
        Text(fact.label)
          .foregroundStyle(.secondary)
          .frame(minHeight: contentHeight)
      }
      .width(labelWidth)
      TableColumn("Value") { fact in value(fact) }
      TableColumn("Action") { fact in
        action(fact)
          .buttonStyle(.bordered)
          .controlSize(.small)
      }
      .width(actionWidth)
      .alignment(.trailing)
    }
    .tableColumnHeaders(.hidden)
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .scrollDisabled(true)
    .frame(height: (contentHeight + rowPadding) * Double(facts.count) + 2)
  }
}

/// What the app holds from FlySto.
nonisolated private enum FlyStoFact: SourceFact, CaseIterable {
  case account
  case records
  case lastSynced
  case lastImported
  case dataLogs

  var id: Self { self }

  var label: LocalizedStringKey {
    switch self {
      case .account: "Account"
      case .records: "Records"
      case .lastSynced: "Last Synced"
      case .lastImported: "Last Imported"
      case .dataLogs: "Data Logs"
    }
  }

  /// The facts to show, with the account only while it isn't set up.
  static func facts(hasToken: Bool) -> [Self] {
    hasToken ? allCases.filter { $0 != .account } : allCases
  }
}

/// A FlySto fact's value.
private struct FlyStoValue: View {
  let fact: FlyStoFact
  let session: LogbookSession

  var body: some View {
    switch fact {
      case .account:
        Text("Not set up")
          .accessibilityIdentifier("dataSources.flyStoAccount")
      case .records:
        Text(session.flyStoRecordCount, format: .number)
          .accessibilityIdentifier("dataSources.flyStoRecords")
      case .lastSynced:
        DateOrNever(date: session.flyStoState.lastSyncedAt)
      case .lastImported:
        DateOrNever(date: session.flyStoState.lastImportedAt)
      case .dataLogs:
        EmptyView()
    }
  }
}

/// A date and time, or “Never”.
private struct DateOrNever: View {
  let date: Date?

  var body: some View {
    if let date {
      Text(date.formatted(date: .abbreviated, time: .shortened))
    } else {
      Text("Never")
    }
  }
}

/// The button that updates a FlySto fact.
private struct FlyStoAction: View {
  let fact: FlyStoFact
  let session: LogbookSession

  var body: some View {
    switch fact {
      case .account:
        SetUpFlyStoButton()
      case .records:
        EmptyView()
      case .lastSynced:
        Button("Sync Now") { Task { await session.syncFlySto() } }
          .disabled(!session.canStartDataTask)
          .accessibilityIdentifier("dataSources.syncFlySto")
      case .lastImported:
        Button("Import…") {
          let files = FilePanels.chooseFlyStoExports()
          Task { await session.importFlyStoExport(files) }
        }
        .disabled(!session.canStartDataTask)
        .accessibilityIdentifier("dataSources.importFlySto")
      case .dataLogs:
        Button("Upload…") { session.presentedSheet = .uploadLogs }
          .disabled(!session.canStartDataTask)
          .accessibilityIdentifier("dataSources.uploadLogs")
    }
  }
}

/// Opens Settings on the Accounts pane to set up FlySto.
private struct SetUpFlyStoButton: View {
  @AppStorage(SettingsTab.storageKey)
  private var settingsTab = SettingsTab.accounts
  @Environment(\.openSettings)
  private var openSettings

  var body: some View {
    Button("Set Up…") {
      settingsTab = .accounts
      openSettings()
    }
    .accessibilityIdentifier("dataSources.setUpFlySto")
  }
}

/// What the app holds from the ADS-B archive.
nonisolated private enum ADSBFact: SourceFact, CaseIterable {
  case traces
  case daysCovered

  var id: Self { self }

  var label: LocalizedStringKey {
    switch self {
      case .traces: "Traces"
      case .daysCovered: "Days Covered"
    }
  }
}

/// An ADS-B fact's value, or that the traces couldn't be read.
private struct ADSBValue: View {
  let fact: ADSBFact
  let session: LogbookSession

  var body: some View {
    if let error = session.adsbTracesError {
      Text("Couldn’t read")
        .help(error.userMessage)
    } else {
      switch fact {
        case .traces: Text(session.adsbTraces.count, format: .number)
        case .daysCovered: Text(Set(session.adsbTraces.map(\.day)).count, format: .number)
      }
    }
  }
}

/// The button that fetches more ADS-B traces.
private struct ADSBAction: View {
  let fact: ADSBFact
  let session: LogbookSession

  var body: some View {
    if fact == .daysCovered {
      Button("Fetch…") { session.presentedSheet = .fetchADSB }
        .disabled(!session.canFetchADSB)
        .accessibilityIdentifier("dataSources.fetchADSB")
    }
  }
}

/// The FAA data cycles the app holds.
nonisolated private enum ReferenceFact: SourceFact, CaseIterable {
  case nasr
  case cifp

  var id: Self { self }

  var label: LocalizedStringKey {
    switch self {
      case .nasr: "NASR Cycle"
      case .cifp: "CIFP Cycle"
    }
  }
}

/// A data cycle's effective date, or that it isn't downloaded.
private struct ReferenceValue: View {
  let fact: ReferenceFact
  let session: LogbookSession

  var body: some View {
    switch fact {
      case .nasr:
        if let cycle = session.airportCycle {
          CycleDate(date: cycle)
        } else {
          Text("Not downloaded")
        }
      case .cifp:
        if let cycle = session.approachCycle {
          CycleDate(date: cycle)
        } else {
          Text(session.hasApproachData ? "Added by hand" : "Not downloaded")
        }
    }
  }
}

/// A cycle's effective date, in UTC.
private struct CycleDate: View {
  let date: Date

  var body: some View {
    Text(date, format: LogbookFormat.cycleDate)
      .environment(\.timeZone, .gmt)
  }
}

/// The button that downloads a data cycle's latest edition.
private struct ReferenceAction: View {
  let fact: ReferenceFact
  let session: LogbookSession

  var body: some View {
    switch fact {
      case .nasr:
        Button("Update") { Task { await session.updateNASR() } }
          .disabled(!session.canStartDataTask)
          .accessibilityIdentifier("dataSources.updateNASR")
      case .cifp:
        Button("Update") { Task { await session.updateApproachData() } }
          .disabled(!session.canStartDataTask)
          .accessibilityIdentifier("dataSources.updateCIFP")
    }
  }
}

#Preview("Idle", traits: .sampleSession { $0.sidebarSelection = .audit(.dataSources) }) {
  @Environment(LogbookSession.self)
  @Previewable var session
  PageColumnPreview(session: session)
}

#Preview(
  "Syncing, No FlySto Account",
  traits: .sampleSession { session in
    session.sidebarSelection = .audit(.dataSources)
    session.hasFlyStoToken = false
    session.activity = Activity(title: String(localized: "Syncing FlySto…"))
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  PageColumnPreview(session: session)
}

#Preview(
  "After a Sync",
  traits: .sampleSession { session in
    session.sidebarSelection = .audit(.dataSources)
    session.hasFlyStoToken = true
    session.flyStoRecordCount = 3
    session.flyStoState.lastSyncedAt = .now.addingTimeInterval(-90)
    session.dataSourceStatus = String(localized: "Synced 3 FlySto logs.")
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  PageColumnPreview(session: session)
}
