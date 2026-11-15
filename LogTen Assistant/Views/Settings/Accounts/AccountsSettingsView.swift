import Credentials
import SwiftUI

/// Settings ▸ Accounts: a table of the services the app signs in to, whether each is set up, and
/// the sheet that edits the selected one's credentials. The credentials are kept in the Keychain.
struct AccountsSettingsView: View {
  @State private var model: AccountsModel
  @State private var selection: AccountsModel.Service? = AccountsModel.Service.allCases.first
  @State private var editedService: AccountsModel.Service?

  var body: some View {
    VStack(alignment: .leading) {
      Text(
        "Credentials for the services LogTen Assistant connects to. They’re kept in your Keychain and sent only to the service they belong to."
      )
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      AccountsTable(model: model, selection: $selection) { editedService = $0 }
      EditAccountButton(model: model, service: selection) { editedService = selection }
    }
    .padding()
    .onAppear { model.load() }
    .sheet(item: $editedService) { service in
      AccountCredentialsSheet(model: model, service: service)
    }
  }

  /// Creates the pane for credentials kept by a model.
  init(model: AccountsModel = AccountsModel()) {
    _model = State(initialValue: model)
  }
}

/// One row per service: its name, what its credentials are called, and whether they're set up.
/// Double-clicking a row edits it.
private struct AccountsTable: View {
  private static let height: CGFloat = 80

  let model: AccountsModel
  @Binding var selection: AccountsModel.Service?
  let edit: (AccountsModel.Service) -> Void

  var body: some View {
    Table(AccountsModel.Service.allCases, selection: $selection) {
      TableColumn("Service") { service in Text(service.title) }
        .width(130)
      TableColumn("Credentials") { service in Text(service.credentialTitle) }
        .width(90)
      TableColumn("Status") { service in
        AccountStateText(isConfigured: model.isConfigured(service), status: model.status[service])
      }
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .contextMenu(forSelectionType: AccountsModel.Service.self) { services in
      if let service = services.first {
        EditAccountMenuItem(isConfigured: model.isConfigured(service)) { edit(service) }
      }
    } primaryAction: { services in
      if let service = services.first { edit(service) }
    }
    .frame(height: Self.height)
    .accessibilityIdentifier("settings.accounts")
  }
}

/// Whether a service is set up, connected once a test has passed, or what reading its
/// credentials failed on.
private struct AccountStateText: View {
  let isConfigured: Bool
  let status: AccountsModel.ConnectionStatus?

  var body: some View {
    switch status {
      case .testing:
        ActivityLabel(String(localized: "Testing…"))
      case .connected:
        Text("Connected")
      case .failed(let message):
        Label {
          Text(message).lineLimit(1)
        } icon: {
          Image(systemName: "exclamationmark.triangle.fill")
            .symbolRenderingMode(.multicolor)
            .accessibilityHidden(true)
        }
        .help(message)
      default:
        if isConfigured {
          Text("Saved in Keychain")
        } else {
          Text("Not set up")
        }
    }
  }
}

/// The button under the table that edits the selected service's credentials.
private struct EditAccountButton: View {
  let model: AccountsModel
  let service: AccountsModel.Service?
  let edit: () -> Void

  var body: some View {
    Group {
      if let service, model.isConfigured(service) {
        Button("Change…") { edit() }
      } else {
        Button("Set Up…") { edit() }
      }
    }
    .disabled(service == nil)
    .accessibilityIdentifier("settings.accounts.edit")
  }
}

/// The context-menu item that edits a service's credentials.
private struct EditAccountMenuItem: View {
  let isConfigured: Bool
  let edit: () -> Void

  var body: some View {
    if isConfigured {
      Button("Change…") { edit() }
    } else {
      Button("Set Up…") { edit() }
    }
  }
}

extension AccountsModel.Service: Identifiable {
  var id: Self { self }

  /// The service's name.
  var title: String {
    switch self {
      case .flySto: String(localized: "FlySto")
      case .openSky: String(localized: "OpenSky Network")
    }
  }

  /// What the service's credentials are called.
  var credentialTitle: String {
    switch self {
      case .flySto: String(localized: "API Token")
      case .openSky: String(localized: "API Client")
    }
  }

  /// The prefix of the accessibility identifiers of the service's controls.
  var identifierPrefix: String {
    switch self {
      case .flySto: "settings.flySto"
      case .openSky: "settings.openSky"
    }
  }
}

#Preview("Not Set Up") {
  SettingsPanePreview {
    AccountsSettingsView(model: AccountsModel(secrets: InMemorySecretStore()))
  }
}

#Preview("Set Up") {
  SettingsPanePreview {
    AccountsSettingsView(model: PreviewHelper.accountsModel())
  }
}

#Preview("Testing") {
  let model = PreviewHelper.accountsModel()
  model.showForPreview(.testing, for: .flySto)
  return SettingsPanePreview { AccountsSettingsView(model: model) }
}

#Preview("Couldn’t Read Keychain") {
  let model = PreviewHelper.accountsModel()
  model.showForPreview(
    .failed("Couldn’t read the FlySto API token. The Keychain is locked."),
    for: .flySto
  )
  return SettingsPanePreview { AccountsSettingsView(model: model) }
}

extension PreviewHelper {
  /// An accounts model with both services' credentials stored.
  fileprivate static func accountsModel() -> AccountsModel {
    AccountsModel(
      secrets: InMemorySecretStore([
        .flyStoAPIToken: "token",
        .openSkyClientID: "pilot-api-client",
        .openSkyClientSecret: "secret"
      ])
    )
  }
}
