import SwiftUI

/// The + and − buttons beneath a table whose rows the user adds and removes.
struct AddRemoveButtons: View {
  private static let buttonWidth = 24.0

  let addTitle: LocalizedStringKey
  let removeTitle: LocalizedStringKey

  /// The prefix of the buttons' identifiers, which end in `add` and `remove`.
  let identifier: String

  /// Whether a row is selected for the − button to remove.
  let canRemove: Bool

  let add: () -> Void
  let remove: () -> Void

  var body: some View {
    HStack(spacing: 0) {
      Button(addTitle, systemImage: "plus") { add() }
        .frame(width: Self.buttonWidth)
        .help(addTitle)
        .accessibilityIdentifier("\(identifier).add")
      Button(removeTitle, systemImage: "minus") { remove() }
        .frame(width: Self.buttonWidth)
        .disabled(!canRemove)
        .help(removeTitle)
        .accessibilityIdentifier("\(identifier).remove")
    }
    .labelStyle(.iconOnly)
    .buttonStyle(.borderless)
  }
}

#Preview("Add and Remove") {
  AddRemoveButtons(
    addTitle: "Add Rule",
    removeTitle: "Remove Rule",
    identifier: "preview",
    canRemove: true
  ) {
  } remove: {
  }
  .padding()
}
