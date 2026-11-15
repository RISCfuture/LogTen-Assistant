import AppKit
import SwiftUI

/// A token field editing a list of strings, each shown as a token. Typing a comma or pressing
/// Return turns the text typed so far into a token.
struct TokenField: NSViewRepresentable {
  /// The width the field takes when its container doesn't propose one.
  private static let defaultWidth = 240.0

  @Binding var tokens: [String]
  let prompt: String

  func makeNSView(context: Context) -> NSTokenField {
    let field = NSTokenField()
    field.delegate = context.coordinator
    field.placeholderString = prompt
    field.tokenStyle = .rounded
    field.objectValue = tokens
    field.cell?.wraps = true
    field.cell?.isScrollable = false
    field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return field
  }

  func updateNSView(_ field: NSTokenField, context: Context) {
    context.coordinator.tokens = $tokens
    if field.currentEditor() == nil, field.objectValue as? [String] != tokens {
      field.objectValue = tokens
    }
  }

  func sizeThatFits(_ proposal: ProposedViewSize, nsView field: NSTokenField, context _: Context)
    -> CGSize?
  {
    let width = proposal.width ?? Self.defaultWidth
    let bounds = NSRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude)
    return CGSize(width: width, height: field.cell?.cellSize(forBounds: bounds).height ?? 0)
  }

  func makeCoordinator() -> Coordinator { Coordinator(tokens: $tokens) }

  /// Copies the field's tokens to the binding as they change, including text not yet tokenized.
  final class Coordinator: NSObject, NSTokenFieldDelegate {
    var tokens: Binding<[String]>

    init(tokens: Binding<[String]>) {
      self.tokens = tokens
    }

    func controlTextDidChange(_ notification: Notification) {
      guard let field = notification.object as? NSTokenField else { return }
      let values = (field.objectValue as? [Any] ?? []).compactMap { $0 as? String }
      tokens.wrappedValue = values.map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
    }
  }
}

#Preview("Token Field") {
  @Previewable @State var tokens = ["Lake Tahoe", "Private strip"]
  TokenField(tokens: $tokens, prompt: "Places")
    .padding()
    .frame(width: 320)
}
