import Corrections
import SwiftUI

/// The wizard's second step: the app's copy of the logbook and the user's own backup in LogTen.
struct BackUpPage: View {
  @Bindable var model: ApplyModel

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      Text(
        "Back up the logbook before anything changes, so it can be restored if something goes wrong. Making both backups is safest."
      )
      .foregroundStyle(.secondary)

      BackupItem(
        title: "Copy the Logbook",
        explanation:
          "LogTen Assistant copies the logbook’s folder. Choose **Apply ▸ Show Backups in Finder** to find the copies later."
      ) {
        AppBackupStatus(model: model)
      }

      BackupItem(
        title: "Back Up in LogTen",
        explanation:
          "In LogTen, choose **View ▸ Backups** and click **+**. LogTen’s backups are the supported way to restore, since LogTen syncs changes to your other devices."
      ) {
        LogTenBackupToggle(
          isOn: $model.confirmsLogTenBackup,
          identifier: "apply.confirmsLogTenBackup"
        )
      }
    }
  }
}

/// One of the backups: what it is and how to make it, above the control that makes or confirms
/// it.
private struct BackupItem<Control: View>: View {
  let title: LocalizedStringKey
  let explanation: LocalizedStringKey
  let control: Control

  var body: some View {
    VStack(alignment: .leading) {
      Text(title).font(.headline)
      Text(explanation).foregroundStyle(.secondary)
      control
    }
  }

  init(
    title: LocalizedStringKey,
    explanation: LocalizedStringKey,
    @ViewBuilder control: () -> Control
  ) {
    self.title = title
    self.explanation = explanation
    self.control = control()
  }
}

/// The app's copy of the logbook: the button that makes it, its progress, or what it holds.
private struct AppBackupStatus: View {
  let model: ApplyModel

  var body: some View {
    if let backup = model.backup {
      Label(
        "Backed up \(backup.files.count) files, \(backup.createdAt.formatted(date: .abbreviated, time: .standard))",
        systemImage: "checkmark.circle"
      )
      .accessibilityIdentifier("apply.backupDone")
    } else if model.isBackingUp {
      ProgressView("Backing up the logbook…", value: model.backupFraction)
        .progressViewStyle(.linear)
    } else {
      Button("Back Up Logbook") { Task { await model.backUp() } }
        .accessibilityIdentifier("apply.backUp")
    }
  }
}

/// The acknowledgement that the user backed up in LogTen’s Backups view.
struct LogTenBackupToggle: View {
  @Binding var isOn: Bool
  let identifier: String

  var body: some View {
    Toggle("I made a backup in LogTen’s Backups view", isOn: $isOn)
      .accessibilityIdentifier(identifier)
  }
}
