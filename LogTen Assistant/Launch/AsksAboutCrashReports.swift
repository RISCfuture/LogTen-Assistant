import SwiftUI

/// Asks, the first time a reporting build opens a window, whether to send crash reports.
///
/// Every window that can open first carries it, and the first to appear asks; the others stay
/// quiet. A window that closes unanswered leaves the question for the next launch.
struct AsksAboutCrashReports: ViewModifier {
  private static var isAsked = false

  @State private var isAsking = false

  func body(content: Content) -> some View {
    content
      .task { claimQuestion() }
      .onDisappear { releaseQuestion() }
      .alert("Send Crash Reports?", isPresented: $isAsking) {
        Button("Send Crash Reports") { CrashReporting.setSending(true) }
        Button("Don’t Send", role: .cancel) { CrashReporting.setSending(false) }
      } message: {
        Text(
          """
          If LogTen Assistant crashes or hits an error, it can send a report to help fix the bug. \
          Reports describe the app, not you: names, registrations, flights and file paths are \
          redacted on your Mac before anything is sent. You can change this any time in Settings ▸ \
          Privacy.
          """
        )
      }
  }

  private func claimQuestion() {
    guard CrashReporting.needsConsent, !Self.isAsked else { return }
    Self.isAsked = true
    isAsking = true
  }

  private func releaseQuestion() {
    if isAsking { Self.isAsked = false }
  }
}
