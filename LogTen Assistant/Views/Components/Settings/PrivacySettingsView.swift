import SwiftUI

/// Settings ▸ Privacy: whether the app sends redacted crash reports.
struct PrivacySettingsView: View {
  @AppStorage(CrashReporting.consentKey)
  private var sendsCrashReports = false

  var body: some View {
    Form {
      Toggle(
        isOn: Binding(get: { sendsCrashReports }, set: CrashReporting.setSending)
      ) {
        Text("Send crash reports")
        Text(
          "Reports describe the app, not you. Names, registrations, flights and file paths are redacted on your Mac before anything is sent."
        )
      }
      .accessibilityIdentifier("settings.sendCrashReports")
    }
    .formStyle(.grouped)
    .scrollDisabled(true)
    .fixedSize(horizontal: false, vertical: true)
  }
}

#Preview("Privacy") {
  SettingsPanePreview { PrivacySettingsView() }
}
