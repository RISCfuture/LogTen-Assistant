import GitHubUpdateChecker
import SwiftUI

/// Settings ▸ Updates: how often the app looks for a new release, when it last looked with the
/// button to look now, and the skipped versions with the button to reconsider them.
struct UpdatesSettingsView: View {
  let updates: GitHubUpdates

  var body: some View {
    @Bindable var preferences = updates.checker.preferences
    Form {
      Picker("Check for updates", selection: $preferences.updateCadence) {
        ForEach(UpdateCadence.allCases, id: \.self) { cadence in
          Text(cadence.title).tag(cadence)
        }
      }
      .accessibilityIdentifier("settings.updateCadence")
      Toggle("Include prerelease versions", isOn: $preferences.checkForPrereleases)
        .accessibilityIdentifier("settings.updatePrereleases")
      LabeledContent("Last checked") {
        HStack {
          LastCheckedLabel(date: updates.checker.lastCheckDate)
          Button("Check Now") { Task { await updates.checkForUpdatesAndShowUI() } }
            .disabled(!updates.checker.canCheckForUpdates)
            .accessibilityIdentifier("settings.checkForUpdates")
        }
      }
      LabeledContent("Skipped versions") {
        HStack {
          SkippedVersionsLabel(versions: preferences.skippedVersions)
          Button("Reset") { preferences.resetSkippedVersions() }
            .disabled(preferences.skippedVersions.isEmpty)
            .accessibilityIdentifier("settings.resetSkippedVersions")
        }
      }
    }
    .formStyle(.grouped)
    .scrollDisabled(true)
    .fixedSize(horizontal: false, vertical: true)
  }
}

/// When the last check ran, or a dash before the first one has.
private struct LastCheckedLabel: View {
  let date: Date?

  var body: some View {
    Group {
      if let date {
        Text(date, format: .relative(presentation: .named))
      } else {
        Text(verbatim: "—")
      }
    }
    .foregroundStyle(.secondary)
  }
}

/// The versions the user chose to skip, oldest first, or “None”.
private struct SkippedVersionsLabel: View {
  let versions: Set<SemanticVersion>

  var body: some View {
    Group {
      if versions.isEmpty {
        Text("None")
      } else {
        Text(versions.sorted().map(\.description).formatted(.list(type: .and)))
      }
    }
    .foregroundStyle(.secondary)
  }
}

extension UpdateCadence {
  /// The cadence's name in the Updates picker.
  fileprivate var title: String {
    switch self {
      case .hourly: String(localized: "Hourly")
      case .daily: String(localized: "Daily")
      case .weekly: String(localized: "Weekly")
      case .never: String(localized: "Never")
    }
  }
}

#Preview("Never Checked") {
  SettingsPanePreview { UpdatesSettingsView(updates: PreviewHelper.updates()) }
}

#Preview("Checked, Versions Skipped") {
  SettingsPanePreview {
    UpdatesSettingsView(
      updates: PreviewHelper.updates(
        lastChecked: Date(timeIntervalSinceNow: -3600),
        skipped: ["1.1.0", "1.2.0"]
      )
    )
  }
}

extension PreviewHelper {
  private static let updatesDefaultsDomain = "UpdatesSettingsPreview"

  /**
   An update checker whose preferences are kept in a defaults domain of their own, emptied
   first.

   - Parameters:
     - lastChecked: When the last check ran, or `nil` if none has.
     - skipped: The versions the user chose to skip.
   */
  fileprivate static func updates(
    lastChecked: Date? = nil,
    skipped: [String] = []
  ) -> GitHubUpdates {
    UserDefaults.standard.removePersistentDomain(forName: updatesDefaultsDomain)
    let preferences = UpdatePreferences(
      defaults: UserDefaults(suiteName: updatesDefaultsDomain) ?? .standard
    )
    preferences.lastCheckTimestamp = lastChecked
    preferences.skippedVersions = Set(skipped.compactMap(SemanticVersion.init))
    return GitHubUpdates(preferences: preferences)
  }
}
