import SwiftUI

/// How approved fixes reach the logbook.
nonisolated enum WriterMode: String, CaseIterable {
  /// Packages are written to disk for inspection and never sent to LogTen.
  case recordPackages = "record_packages"

  /// Packages are sent to LogTen through `logten://` links, after a backup.
  case sendToLogTen = "send_to_logten"

  /// Sending in release builds; development builds record until a disposable logbook is declared.
  static var `default`: Self {
    #if DEBUG
      .recordPackages
    #else
      .sendToLogTen
    #endif
  }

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
  private var writerMode = WriterMode.default

  #if DEBUG
    @AppStorage(WriterPolicy.disposableLogbookKey)
    private var hasDisposableLogbook = false
  #endif

  private var canSendToLogTen: Bool {
    #if DEBUG
      hasDisposableLogbook
    #else
      true
    #endif
  }

  /// Where recorded packages go, and why sending is unavailable when it is.
  private var writerModeDescription: LocalizedStringResource? {
    if !canSendToLogTen {
      "Each batch of fixes is saved as a package, a LogTen import file, in the logbook’s workspace folder for review. Sending needs a disposable test logbook open in LogTen."
    } else if writerMode == .recordPackages {
      "Each batch of fixes is saved as a package, a LogTen import file, in the logbook’s workspace folder for review."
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
              .selectionDisabled(mode == .sendToLogTen && !canSendToLogTen)
          }
        } label: {
          Text("When applying fixes")
          if let writerModeDescription {
            Text(writerModeDescription)
          }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("settings.writerMode")
        #if DEBUG
          Toggle(isOn: $hasDisposableLogbook) {
            Text("LogTen has a disposable test logbook open")
            Text("Development builds send fixes to LogTen only while this is on.")
          }
          .accessibilityIdentifier("settings.disposableLogbook")
        #endif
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

#Preview("Sending") {
  SettingsPanePreview { AdvancedSettingsView() }
    .defaultAppStorage(PreviewHelper.advancedSettings(writerMode: .sendToLogTen))
}

#Preview("Recording") {
  SettingsPanePreview { AdvancedSettingsView() }
    .defaultAppStorage(PreviewHelper.advancedSettings(writerMode: .recordPackages))
}

extension PreviewHelper {
  /**
   Advanced settings kept in a defaults domain of their own for each mode, emptied first.

   - Parameter writerMode: How approved fixes reach the logbook.
   */
  fileprivate static func advancedSettings(writerMode: WriterMode) -> UserDefaults {
    let domain = "AdvancedSettingsPreview.\(writerMode.rawValue)"
    UserDefaults.standard.removePersistentDomain(forName: domain)
    let defaults = UserDefaults(suiteName: domain) ?? .standard
    defaults.set(writerMode.rawValue, forKey: AppSettingsKey.writerMode)
    #if DEBUG
      defaults.set(true, forKey: WriterPolicy.disposableLogbookKey)
    #endif
    return defaults
  }
}
