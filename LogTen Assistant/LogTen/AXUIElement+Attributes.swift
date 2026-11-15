import ApplicationServices

nonisolated extension AXUIElement {
  private static let searchDepth = 12

  /// Roles whose children are rows: a search finds such an element but doesn't descend into it,
  /// since a long list makes the search slow.
  private static let rowContainerRoles: Set<String> = [kAXTableRole, kAXOutlineRole, kAXListRole]

  /// The element's role, such as `AXTable`.
  var role: String? { value(of: kAXRoleAttribute) }

  /// The element's subrole, such as `AXSearchField`.
  var subrole: String? { value(of: kAXSubroleAttribute) }

  /// The element's title.
  var title: String? { value(of: kAXTitleAttribute) }

  /// The element's value, if it is text.
  var text: String? { value(of: kAXValueAttribute) }

  /// Whether the element is selected, by its selected attribute or, for a toolbar tab, a value of 1.
  var isSelected: Bool {
    value(of: kAXSelectedAttribute) ?? (value(of: kAXValueAttribute) as Int? == 1)
  }

  /// The element's children.
  var children: [AXUIElement] { value(of: kAXChildrenAttribute) ?? [] }

  /// The rows of a table or outline.
  var rows: [AXUIElement] { value(of: kAXRowsAttribute) ?? [] }

  /// The texts of the static text elements within the element.
  var staticTexts: [String] {
    descendants { $0.role == kAXStaticTextRole }.compactMap(\.text)
  }

  /// An attribute's value, or `nil` if the element lacks it or it isn't of the expected type.
  func value<Value>(of attribute: String) -> Value? {
    var value: CFTypeRef?
    guard unsafe AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success
    else {
      return nil
    }
    return value as? Value
  }

  /// An attribute whose value is another element.
  func element(_ attribute: String) -> AXUIElement? {
    var value: CFTypeRef?
    guard unsafe AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success,
      let value, CFGetTypeID(value) == AXUIElementGetTypeID()
    else { return nil }
    return unsafe unsafeDowncast(value, to: AXUIElement.self)
  }

  /// Sets an attribute, returning whether the element accepted it.
  @discardableResult
  func set(_ attribute: String, to value: CFTypeRef) -> Bool {
    AXUIElementSetAttributeValue(self, attribute as CFString, value) == .success
  }

  /// Performs an action, returning whether the element accepted it.
  @discardableResult
  func perform(_ action: String) -> Bool {
    AXUIElementPerformAction(self, action as CFString) == .success
  }

  /// The element and its descendants, depth first, that satisfy a predicate. The rows of tables,
  /// outlines and lists below the element aren't searched.
  func descendants(where predicate: (AXUIElement) -> Bool) -> [AXUIElement] {
    var found: [AXUIElement] = []
    collect(into: &found, depth: 0, where: predicate)
    return found
  }

  private func collect(
    into found: inout [AXUIElement],
    depth: Int,
    where predicate: (AXUIElement) -> Bool
  ) {
    if predicate(self) { found.append(self) }
    guard depth < Self.searchDepth,
      depth == 0 || !Self.rowContainerRoles.contains(role ?? "")
    else { return }
    for child in children { child.collect(into: &found, depth: depth + 1, where: predicate) }
  }
}
