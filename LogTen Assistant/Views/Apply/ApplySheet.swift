import AppKit
import AuditWorkflow
import Corrections
import LogbookModel
import Review
import SwiftUI

/// Applies the approved fixes as a wizard: review what will change, make the required backups,
/// deliver the pilot batch and the rest, verifying each, then fix by hand in LogTen what the app
/// can't change.
struct ApplySheet: View {
  private static let width = 640.0
  private static let minHeight = 480.0
  private static let idealHeight = 640.0

  let session: LogbookSession

  @Environment(\.dismiss)
  private var dismiss
  @State private var model: ApplyModel
  @State private var page: ApplyWizardPage

  var body: some View {
    VStack(spacing: 0) {
      ApplyContent(session: session, model: model, page: page)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      Divider()
      ApplyButtonBar(model: model, session: session, page: $page, dismiss: { dismiss() })
        .padding()
    }
    .frame(width: Self.width)
    .frame(minHeight: Self.minHeight, idealHeight: Self.idealHeight)
    .task {
      if model.step == .preparing { await model.prepare() }
      if !model.pages.contains(page), let first = model.pages.first { page = first }
    }
    .interactiveDismissDisabled(model.step == .applying || model.isChecking)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("applySheet")
  }

  /// Creates the sheet for a session's approved fixes, starting at the review step.
  init(session: LogbookSession) {
    self.session = session
    _model = State(initialValue: ApplyModel(session: session))
    _page = State(initialValue: .review)
  }

  /// Creates the sheet with a model that may already be past preparing, open at a step.
  init(session: LogbookSession, model: ApplyModel, page: ApplyWizardPage = .review) {
    self.session = session
    _model = State(initialValue: model)
    _page = State(initialValue: page)
  }
}

/// The steps of the Apply sheet, in order.
enum ApplyWizardPage: Int, WizardStep {
  case review
  case backUp
  case apply
  case fixInLogTen

  /// The step's name in the step indicator.
  var title: LocalizedStringResource {
    switch self {
      case .review: "Review"
      case .backUp: "Back Up"
      case .apply: "Apply"
      case .fixInLogTen: "Fix in LogTen"
    }
  }
}

extension ApplyModel {
  /// The step before one, among the steps the sheet shows.
  fileprivate func page(before page: ApplyWizardPage) -> ApplyWizardPage? {
    self.page(page, offsetBy: -1)
  }

  /// The step after one, among the steps the sheet shows.
  fileprivate func page(after page: ApplyWizardPage) -> ApplyWizardPage? {
    self.page(page, offsetBy: 1)
  }

  private func page(_ page: ApplyWizardPage, offsetBy offset: Int) -> ApplyWizardPage? {
    guard let index = pages.firstIndex(of: page), pages.indices.contains(index + offset)
    else { return nil }
    return pages[index + offset]
  }
}

/// The fresh snapshot being taken before the fixes are planned, measured once the copy starts.
private struct PreparingProgress: View {
  private static let maximumWidth: CGFloat = 360

  let fraction: Double?

  var body: some View {
    ProgressView("Taking a fresh snapshot…", value: fraction)
      .frame(maxWidth: Self.maximumWidth)
      .padding()
      .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

/// The sheet's content: preparing or its failure, then the title, step indicator and current
/// step.
private struct ApplyContent: View {
  let session: LogbookSession
  let model: ApplyModel
  let page: ApplyWizardPage

  var body: some View {
    switch model.step {
      case .preparing:
        PreparingProgress(fraction: model.preparationFraction)
      case .failed(let reason):
        ContentUnavailableView(
          "Couldn’t Prepare the Fixes",
          systemImage: "exclamationmark.triangle",
          description: Text(reason)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      case .ready, .applying, .finished:
        VStack(alignment: .leading, spacing: 16) {
          VStack(alignment: .leading) {
            ApplyHeadline(session: session, model: model)
            if model.pages.count > 1 {
              WizardStepIndicator(
                current: page,
                steps: model.pages,
                accessibilityIdentifier: "apply.stepIndicator"
              )
            }
          }
          switch page {
            case .review:
              if let plan = model.plan {
                ReviewChangesPage(plan: plan, session: session, model: model)
              }
            case .backUp: BackUpPage(model: model)
            case .apply: ApplyBatchesPage(model: model)
            case .fixInLogTen: FixInLogTenPage(session: session, model: model)
          }
        }
        .padding()
    }
  }
}

/// What the sheet does: applies fixes, or when LogTen can import none, lists them to fix by hand.
private struct ApplyHeadline: View {
  let session: LogbookSession
  let model: ApplyModel

  var body: some View {
    Group {
      if model.hasBatches {
        Text("Apply \(model.fixCount) fixes to \(session.reference.title)")
      } else {
        Text("Fix \(model.handFixes?.items.count ?? 0) findings in LogTen")
      }
    }
    .font(.headline)
  }
}

/// The sheet's buttons: help on the leading edge, then closing or stopping, going back, and
/// moving forward.
private struct ApplyButtonBar: View {
  let model: ApplyModel
  let session: LogbookSession
  @Binding var page: ApplyWizardPage
  let dismiss: () -> Void

  var body: some View {
    HStack {
      HelpTopicLink(anchor: .applyingFixes, accessibilityIdentifier: "apply.help")
      Spacer()
      CloseButton(model: model, page: page, dismiss: dismiss)
      if model.step == .ready, page != .fixInLogTen, let previous = model.page(before: page) {
        Button("Back") { page = previous }
          .accessibilityIdentifier("apply.back")
      }
      ForwardButton(model: model, session: session, page: $page, dismiss: dismiss)
    }
  }
}

/// The button that closes the sheet, or stops delivery after the current batch while applying.
private struct CloseButton: View {
  let model: ApplyModel
  let page: ApplyWizardPage
  let dismiss: () -> Void

  var body: some View {
    if model.step == .applying {
      Button("Stop After This Batch") { model.cancel() }
        .disabled(model.isCancelled)
        .accessibilityIdentifier("apply.stop")
    } else if model.step == .finished || page == .fixInLogTen {
      Button("Done") { dismiss() }
        .keyboardShortcut(.cancelAction)
        .disabled(model.isChecking)
        .accessibilityIdentifier("apply.close")
    } else {
      Button("Cancel") { dismiss() }
        .keyboardShortcut(.cancelAction)
        .accessibilityIdentifier("apply.close")
    }
  }
}

/// The default button: continue to the next step and apply, then go on to fixing by hand, or
/// show Applied History when there's nothing to fix by hand. On the last step it checks the
/// logbook again.
private struct ForwardButton: View {
  let model: ApplyModel
  let session: LogbookSession
  @Binding var page: ApplyWizardPage
  let dismiss: () -> Void

  @State private var isConfirmingOneBackup = false

  var body: some View {
    if page == .fixInLogTen {
      CheckAgainButton(model: model).keyboardShortcut(.defaultAction)
    } else {
      stepButton
    }
  }

  @ViewBuilder private var stepButton: some View {
    switch model.step {
      case .finished:
        if model.pages.contains(.fixInLogTen) {
          Button("Continue") { page = .fixInLogTen }
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("apply.continue")
        } else {
          Button("Show Applied History") { showHistory() }
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("apply.showHistory")
        }
      case .failed:
        Button("Try Again") { Task { await model.prepare() } }
          .keyboardShortcut(.defaultAction)
          .accessibilityIdentifier("apply.retry")
      case .preparing, .ready, .applying:
        if page != .apply, let next = model.page(after: page) {
          Button("Continue") { advance(to: next) }
            .disabled(!canContinue)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("apply.continue")
            .alert(
              Text(missingBackup?.title ?? ""),
              isPresented: $isConfirmingOneBackup,
              presenting: missingBackup
            ) { _ in
              Button("Continue") { page = next }
                .accessibilityIdentifier("apply.oneBackup.continue")
              Button("Cancel", role: .cancel) {}
                .accessibilityIdentifier("apply.oneBackup.cancel")
            } message: { missing in
              Text(missing.message)
            }
        } else {
          ApplyButton(model: model).keyboardShortcut(.defaultAction)
        }
    }
  }

  private var canContinue: Bool {
    guard model.step == .ready else { return false }
    return switch page {
      case .review: model.hasBatches
      case .backUp: model.hasBackup
      case .apply, .fixInLogTen: false
    }
  }

  private var missingBackup: MissingBackup? { MissingBackup(model: model) }

  private func advance(to next: ApplyWizardPage) {
    if page == .backUp, missingBackup != nil {
      isConfirmingOneBackup = true
    } else {
      page = next
    }
  }

  private func showHistory() {
    session.sidebarSelection = .audit(.appliedHistory)
    session.selectedJournalEntryID = model.lastDeliveredEntryID
    dismiss()
  }
}

/// The backup not made when only one of the two is done, and what going on without it risks.
private enum MissingBackup {
  /// The app's copy of the logbook.
  case appCopy
  /// The user's own backup in LogTen.
  case logTen

  /// The confirmation's title.
  var title: LocalizedStringResource {
    switch self {
      case .appCopy: "Continue Without a Copy of the Logbook?"
      case .logTen: "Continue Without a LogTen Backup?"
    }
  }

  /// What continuing without the backup risks.
  var message: LocalizedStringResource {
    switch self {
      case .appCopy:
        "LogTen Assistant hasn’t copied the logbook. If something goes wrong, you can restore only from your backup in LogTen."
      case .logTen:
        "LogTen’s backups are the supported way to restore, since LogTen syncs changes to your other devices. Without one, you can restore only from LogTen Assistant’s copy of the logbook’s folder."
    }
  }

  /// The backup a model is missing, or `nil` when it has both or neither.
  init?(model: ApplyModel) {
    guard model.hasBackup, !model.hasBothBackups else { return nil }
    self = model.backup == nil ? .appCopy : .logTen
  }
}

/// Audits the logbook again to see which hand fixes cleared.
private struct CheckAgainButton: View {
  let model: ApplyModel

  var body: some View {
    Button("Check Again") { Task { await model.checkAgain() } }
      .disabled(model.isChecking || !model.hasHandFixes)
      .help("Audit the logbook again to see which findings your changes in LogTen cleared.")
      .accessibilityIdentifier("apply.checkAgain")
  }
}

/// The button that starts delivery, named for what it does with the packages.
private struct ApplyButton: View {
  let model: ApplyModel

  var body: some View {
    Button {
      Task { await model.apply() }
    } label: {
      if model.sendsToLogTen {
        Text("Apply \(model.fixCount) Fixes")
      } else {
        Text("Record \(model.batches.count) Packages")
      }
    }
    .disabled(!model.canApply)
    .help(
      model.sendsToLogTen
        ? "Sends the fixes to LogTen in batches."
        : "Saves each batch as an import file in the logbook’s workspace folder without sending it to LogTen."
    )
    .accessibilityIdentifier("apply.apply")
  }
}

extension PreviewHelper {
  private static let previewMaximumURLLength = 600

  /**
   Fixes for the sample logbook's flights: up to three per flight that LogTen can import, then
   some changing a flight's route, which it can't.

   - Parameters:
     - importable: How many fixes LogTen can import.
     - unimportable: How many fixes it can't.
   - Returns: The approvals, in order.
   */
  static func applyApprovals(importable: Int, unimportable: Int = 0) -> [ApprovedCorrection] {
    let flights = sample.logbook.flights
    let importableFixes =
      flights
      .flatMap { flight in [blockInFix, nightFix, landingFix].map { $0(flight) } }
      .prefix(importable)
    let unimportableFixes = flights.prefix(unimportable).map(routeFix)
    return Array(importableFixes) + unimportableFixes
  }

  private static func blockInFix(_ flight: Flight) -> ApprovedCorrection {
    approval(
      of: flight,
      rule: "preview.blockIn",
      option: correction(of: flight),
      message: "FlySto’s block-in is 12 minutes after the logged arrival."
    )
  }

  private static func nightFix(_ flight: Flight) -> ApprovedCorrection {
    let change = FieldChange(
      flightKey: flight.flightKey,
      recordID: flight.id,
      field: .flightNight,
      old: .integer(Int(flight.times.night)),
      new: .integer(Int(flight.times.night) + 18)
    )
    return approval(
      of: flight,
      rule: "preview.night",
      option: CorrectionOption(title: "Log the Time After Sunset", changes: [change]),
      message: "Night time is 0.3 hours short of the time flown after sunset."
    )
  }

  private static func landingFix(_ flight: Flight) -> ApprovedCorrection {
    let change = FieldChange(
      flightKey: flight.flightKey,
      recordID: flight.id,
      field: .flightDayLandings,
      old: .integer(Int(flight.counts.dayLandings)),
      new: .integer(Int(flight.counts.dayLandings) + 1)
    )
    return approval(
      of: flight,
      rule: "preview.landings",
      option: CorrectionOption(title: "Add the Landing", changes: [change]),
      message: "The track shows a landing that isn’t logged."
    )
  }

  private static func routeFix(_ flight: Flight) -> ApprovedCorrection {
    let change = FieldChange(
      flightKey: flight.flightKey,
      recordID: flight.id,
      field: .flightRoute,
      old: .null,
      new: .text("KPAO V334 KSQL")
    )
    return approval(
      of: flight,
      rule: "preview.route",
      option: CorrectionOption(title: "Use the Filed Route", changes: [change]),
      message: "The route doesn’t match the filed flight plan."
    )
  }

  /**
   An Apply sheet model with fixes planned against the sample logbook.

   - Parameters:
     - session: A loaded session.
     - approvals: The fixes to plan, split into small batches; `nil` for the session's approved
       fixes.
     - step: The step to show, after planning.
     - stopped: Whether to show the first batch delivered and the rest stopped.
   */
  static func applyModel(
    in session: LogbookSession,
    approving approvals: [ApprovedCorrection]? = nil,
    at step: ApplyModel.Step = .ready,
    stopped: Bool = false
  ) -> ApplyModel {
    let model = ApplyModel(session: session)
    if let approvals {
      model.plan(
        approvals,
        audited: sample.logbook,
        current: sample.logbook,
        maximumURLLength: previewMaximumURLLength
      )
    } else {
      model.plan(against: sample.logbook)
    }
    if stopped {
      model.showStoppedForPreview()
    } else if step == .applying {
      model.showApplyingForPreview()
    } else if step != .ready {
      model.showForPreview(step)
    }
    return model
  }

  private static func approval(
    of flight: Flight,
    rule: String,
    option: CorrectionOption,
    message: String
  ) -> ApprovedCorrection {
    let finding = Finding(
      rule: RuleID(rawValue: rule),
      recordIDs: [flight.id],
      facts: PreviewFacts(message: message),
      corrections: [option]
    )
    return ApprovedCorrection(finding: finding, option: option)
  }
}

#Preview("Review", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  ApplySheet(
    session: session,
    model: PreviewHelper.applyModel(
      in: session,
      approving: PreviewHelper.applyApprovals(importable: 14, unimportable: 2)
    )
  )
}

#Preview("Review — Nothing to Import", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  ApplySheet(
    session: session,
    model: PreviewHelper.applyModel(
      in: session,
      approving: PreviewHelper.applyApprovals(importable: 0, unimportable: 3)
    )
  )
}

#Preview(
  "Review — Recorded Before",
  traits: .sampleSession { PreviewHelper.approveAndRecord(3, in: $0) }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  ApplySheet(session: session, model: PreviewHelper.applyModel(in: session))
}

#Preview("Back Up", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  ApplySheet(
    session: session,
    model: PreviewHelper.applyModel(
      in: session,
      approving: PreviewHelper.applyApprovals(importable: 14)
    ),
    page: .backUp
  )
}

#Preview("Ready to Apply", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  ApplySheet(
    session: session,
    model: PreviewHelper.applyModel(
      in: session,
      approving: PreviewHelper.applyApprovals(importable: 14)
    ),
    page: .apply
  )
}

#Preview("Applying", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  ApplySheet(
    session: session,
    model: PreviewHelper.applyModel(
      in: session,
      approving: PreviewHelper.applyApprovals(importable: 14),
      at: .applying
    ),
    page: .apply
  )
}

#Preview("Stopped", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  ApplySheet(
    session: session,
    model: PreviewHelper.applyModel(
      in: session,
      approving: PreviewHelper.applyApprovals(importable: 14),
      stopped: true
    ),
    page: .apply
  )
}

#Preview("Preparing") {
  PreparingProgress(fraction: 0.4)
    .padding()
    .frame(width: 640, height: 240)
}

#Preview("Failed", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  ApplySheet(
    session: session,
    model: PreviewHelper.applyModel(
      in: session,
      at: .failed("The logbook changed while the fixes were being prepared.")
    )
  )
}
