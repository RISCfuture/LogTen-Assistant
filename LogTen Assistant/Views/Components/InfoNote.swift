import SwiftUI

/// A note set apart on a rounded background and marked with an info icon.
struct InfoNote<Content: View>: View {
  private let content: Content

  var body: some View {
    Label {
      content
    } icon: {
      Image(systemName: "info.circle").foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(10)
    .background(.fill.quaternary, in: .rect(cornerRadius: 8))
  }

  /// Creates a note around its content.
  init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }
}

#Preview("Info Note") {
  InfoNote {
    VStack(alignment: .leading) {
      Text("3 fixes recorded Nov 25 — not sent to LogTen")
      Text("Recording doesn’t change the logbook, so they’re still approved.")
        .foregroundStyle(.secondary)
    }
  }
  .padding()
  .frame(width: 480)
}
