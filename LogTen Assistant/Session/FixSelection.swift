import AuditWorkflow
import Foundation
import LogbookModel
import Review

/// Selected findings sorted by what the decision bar's buttons do with them.
struct FixSelection {
  /// The findings marked for correction or to fix in LogTen.
  let marked: [Finding]

  /// The findings kept as logged.
  let kept: [Finding]

  /// The findings not yet marked to fix that the app can correct.
  let correctable: [Finding]

  /// The findings not yet marked to fix that offer no correction, to fix by hand in LogTen.
  let byHand: [Finding]

  /// The findings not yet marked to fix whose corrections can't be approved together with
  /// others until one is picked.
  let needsChoice: [Finding]

  /// How many findings are selected.
  let count: Int

  /// Whether any selected finding, marked or not, can be marked for correction.
  let canMarkForCorrection: Bool

  /// The decisions the fix button records: a correction for each finding the app can correct,
  /// and Fix in LogTen for each that it can't.
  var fixDecisions: [(Finding, ReviewDecision)] {
    correctable.map { ($0, .correction) } + byHand.map { ($0, .fixInLogTen) }
  }

  /// What the fix button does.
  var fixAction: FixAction {
    switch (correctable.isEmpty, byHand.isEmpty) {
      case (true, true): marked.isEmpty ? .markForCorrection : .unmark
      case (false, true): .markForCorrection
      case (true, false): .fixInLogTen
      case (false, false): .markToFix
    }
  }

  /// Whether the fix button has anything to do.
  var canFix: Bool { !fixDecisions.isEmpty || !marked.isEmpty }

  /// What the Keep as Logged button does.
  var keepAction: KeepAction { !kept.isEmpty && kept.count == count ? .unmark : .keep }
}

/// What the decision bar's fix button does with the selected findings.
enum FixAction {
  /// Marks every finding for correction.
  case markForCorrection

  /// Marks every finding to fix by hand in LogTen.
  case fixInLogTen

  /// Marks each finding for correction if the app can correct it, otherwise to fix in LogTen.
  case markToFix

  /// Returns the findings marked to fix to unreviewed.
  case unmark

  /// The button's title, also the name of the action in the Undo menu.
  var title: String {
    switch self {
      case .markForCorrection: ReviewDecision.correction.actionName
      case .fixInLogTen: ReviewDecision.fixInLogTen.actionName
      case .markToFix: String(localized: "Mark to Fix")
      case .unmark: String(localized: "Mark as Unreviewed")
    }
  }
}

/// What the decision bar's Keep as Logged button does with the selected findings.
enum KeepAction {
  /// Keeps every finding as logged.
  case keep

  /// Returns the findings kept as logged to unreviewed.
  case unmark

  /// The button's title, also the name of the action in the Undo menu.
  var title: String {
    switch self {
      case .keep: ReviewDecision.falsePositive.actionName
      case .unmark: FixAction.unmark.title
    }
  }
}

extension LogbookSession {
  /// The selected findings, sorted by what the decision bar's buttons do with them.
  var fixSelection: FixSelection { fixSelection(of: selectedFindingIDs) }

  /**
   Findings sorted by what the decision bar's buttons do with them. Findings decided together
   are approved only with a picked correction, so a finding that offers several and has none
   picked needs a choice.
   */
  func fixSelection(of ids: Set<FindingID>) -> FixSelection {
    let findings = ids.sorted().compactMap(finding)
    let amongSeveral = findings.count > 1
    let isMarked = { (finding: Finding) in
      [.correction, .fixInLogTen].contains(self.reviewBook.decision(for: finding.id))
    }
    let unmarked = findings.filter { !isMarked($0) }
    let correctable = unmarked.filter { canApprove($0, amongSeveral: amongSeveral) }
    let byHand = unmarked.filter { shownCorrection(of: $0) == nil }
    return FixSelection(
      marked: findings.filter(isMarked),
      kept: findings.filter { reviewBook.decision(for: $0.id) == .falsePositive },
      correctable: correctable,
      byHand: byHand,
      needsChoice: unmarked.filter { !correctable.contains($0) && !byHand.contains($0) },
      count: findings.count,
      canMarkForCorrection: findings.contains { canApprove($0, amongSeveral: amongSeveral) }
    )
  }
}
