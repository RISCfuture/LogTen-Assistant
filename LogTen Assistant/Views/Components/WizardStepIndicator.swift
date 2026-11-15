import SwiftUI

/// A step of a multi-step sheet, shown in a ``WizardStepIndicator``.
nonisolated protocol WizardStep: CaseIterable, Hashable, Sendable {
  /// The step's name in the step indicator.
  var title: LocalizedStringResource { get }

  /// The step's position, counting from 1.
  var number: Int { get }

  /// The step before this one, if any.
  var previous: Self? { get }

  /// The step after this one, if any.
  var next: Self? { get }
}

nonisolated extension WizardStep where Self: RawRepresentable<Int> {
  var number: Int { rawValue + 1 }

  var previous: Self? { Self(rawValue: rawValue - 1) }

  var next: Self? { Self(rawValue: rawValue + 1) }
}

/// A wizard's steps in a row, numbered and separated by chevrons, the current one emphasized.
struct WizardStepIndicator<Step: WizardStep>: View {
  let current: Step

  /// The identifier UI tests find the indicator by.
  let accessibilityIdentifier: String

  var body: some View {
    HStack {
      ForEach(Array(Step.allCases), id: \.self) { step in
        if step.previous != nil {
          Image(systemName: "chevron.forward")
            .imageScale(.small)
            .foregroundStyle(.tertiary)
        }
        Text("\(step.number, format: .number). \(step.title)")
          .fontWeight(step == current ? .semibold : .regular)
          .foregroundStyle(step == current ? .primary : .secondary)
      }
    }
    .font(.callout)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "Step \(current.number, format: .number) of \(Step.allCases.count, format: .number): \(current.title)"
    )
    .accessibilityIdentifier(accessibilityIdentifier)
  }
}

#Preview("Second of three") {
  enum Preview: Int, WizardStep {
    case first, second, third

    var title: LocalizedStringResource { "Step" }
  }
  return WizardStepIndicator(current: Preview.second, accessibilityIdentifier: "preview")
    .padding()
}
