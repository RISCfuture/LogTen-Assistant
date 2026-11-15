import SwiftUI

/// A status that is still under way, such as “Uploading…”, with a small spinner before it.
struct ActivityLabel: View {
  let title: String

  var body: some View {
    Label {
      Text(title)
    } icon: {
      ProgressView().controlSize(.small)
    }
  }

  /// Creates a label for an activity's status.
  init(_ title: String) {
    self.title = title
  }
}

#Preview("Activity Label") {
  ActivityLabel("Uploading…")
    .foregroundStyle(.secondary)
    .padding()
}
