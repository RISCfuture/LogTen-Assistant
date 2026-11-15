import SwiftUI

/// The row of pages across the top of Logbook Settings, each a symbol over its name, as in the
/// toolbar of a Settings window.
struct LogbookSettingsTabBar: View {
  @Binding var selection: LogbookSettingsPage

  var body: some View {
    HStack(spacing: 2) {
      ForEach(LogbookSettingsPage.allCases) { page in
        PageTab(page: page, isSelected: page == selection) { selection = page }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("logbookSettings.page")
  }
}

/// One page's tab, tinted and backed by a rounded highlight while it's selected.
private struct PageTab: View {
  private static let cornerRadius = 8.0

  let page: LogbookSettingsPage
  let isSelected: Bool
  let select: () -> Void

  @ScaledMetric(relativeTo: .title2)
  private var iconSize = 22.0

  var body: some View {
    Button(action: select) {
      Label(page.title, systemImage: page.systemImage)
        .labelStyle(TabLabelStyle(iconSize: iconSize))
        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
          if isSelected {
            RoundedRectangle(cornerRadius: Self.cornerRadius).fill(.fill.tertiary)
          }
        }
        .contentShape(.rect(cornerRadius: Self.cornerRadius))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityIdentifier("logbookSettings.page.\(page.rawValue)")
  }
}

/// A symbol centered over its title.
private struct TabLabelStyle: LabelStyle {
  let iconSize: CGFloat

  func makeBody(configuration: Configuration) -> some View {
    VStack(spacing: 2) {
      configuration.icon
        .font(.system(size: iconSize))
        .frame(height: iconSize * 1.25)
      configuration.title
    }
  }
}

#Preview("Tab Bar") {
  @Previewable @State var selection = LogbookSettingsPage.pilot
  LogbookSettingsTabBar(selection: $selection)
    .padding()
}
