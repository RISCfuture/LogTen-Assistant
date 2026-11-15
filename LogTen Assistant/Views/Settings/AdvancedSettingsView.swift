import SwiftUI

/// How approved fixes reach the logbook.
nonisolated enum WriterMode: String, CaseIterable {
  /// Packages are written to disk for inspection and never sent to LogTen.
  case recordPackages = "record_packages"

  /// Packages are sent to LogTen through `logten://` links, after a backup.
  case sendToLogTen = "send_to_logten"

  var title: String {
    switch self {
      case .recordPackages: String(localized: "Record the import packages")
      case .sendToLogTen: String(localized: "Send them to LogTen")
    }
  }
}

/// Settings ▸ Advanced.
struct AdvancedSettingsView: View {
  @AppStorage(AppSettingsKey.showsFindingIDs)
  private var showsFindingIDs = false
  @AppStorage(AppSettingsKey.writerMode)
  private var writerMode = WriterMode.recordPackages
  @AppStorage(WriterPolicy.disposableLogbookKey)
  private var hasDisposableLogbook = false

  /// Where recorded packages go, and why sending is unavailable when it is.
  private var writerModeDescription: LocalizedStringResource? {
    if !hasDisposableLogbook {
      "Packages are recorded in the logbook’s workspace folder for review. Sending needs a disposable test logbook open in LogTen."
    } else if writerMode == .recordPackages {
      "Packages are recorded in the logbook’s workspace folder for review."
    } else {
      nil
    }
  }

  var body: some View {
    Form {
      Section {
        Picker(selection: $writerMode) {
          ForEach(WriterMode.allCases, id: \.self) { mode in
            Text(mode.title)
              .tag(mode)
              .disabled(mode == .sendToLogTen && !hasDisposableLogbook)
          }
        } label: {
          Text("When applying fixes")
          if let writerModeDescription {
            Text(writerModeDescription)
          }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("settings.writerMode")
      }
      Section("Troubleshooting") {
        Toggle(isOn: $showsFindingIDs) {
          Text("Show finding IDs")
          Text("Adds each finding’s identifier to the inspector.")
        }
        .accessibilityIdentifier("settings.showsFindingIDs")
      }
    }
    .formStyle(.grouped)
    .scrollDisabled(true)
    .fixedSize(horizontal: false, vertical: true)
  }
}

#Preview("Recording Only") {
  SettingsPanePreview { AdvancedSettingsView() }
    .defaultAppStorage(PreviewHelper.advancedSettings(hasDisposableLogbook: false))
}

#Preview("Sending Available") {
  SettingsPanePreview { AdvancedSettingsView() }
    .defaultAppStorage(PreviewHelper.advancedSettings(hasDisposableLogbook: true))
}

#Preview("Sending") {
  SettingsPanePreview { AdvancedSettingsView() }
    .defaultAppStorage(
      PreviewHelper.advancedSettings(hasDisposableLogbook: true, writerMode: .sendToLogTen)
    )
}

extension PreviewHelper {
  /**
   Advanced settings kept in a defaults domain of their own for each combination, emptied
   first.

   - Parameters:
     - hasDisposableLogbook: Whether a disposable test logbook is declared open.
     - writerMode: How approved fixes reach the logbook.
   */
  fileprivate static func advancedSettings(
    hasDisposableLogbook: Bool,
    writerMode: WriterMode = .recordPackages
  ) -> UserDefaults {
    let domain = "AdvancedSettingsPreview.\(hasDisposableLogbook).\(writerMode.rawValue)"
    UserDefaults.standard.removePersistentDomain(forName: domain)
    let defaults = UserDefaults(suiteName: domain) ?? .standard
    defaults.set(hasDisposableLogbook, forKey: WriterPolicy.disposableLogbookKey)
    defaults.set(writerMode.rawValue, forKey: AppSettingsKey.writerMode)
    return defaults
  }
}
