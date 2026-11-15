import SwiftUI

/// A sheet crediting the Swift packages and data sources the app builds on, opened from the
/// About window.
struct AcknowledgementsSheet: View {
  @Environment(\.dismiss)
  private var dismiss

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      AcknowledgementsSection(title: "Swift Packages", entries: Acknowledgement.packages)
      AcknowledgementsSection(title: "Data Sources", entries: Acknowledgement.dataSources)

      HStack {
        Spacer()
        Button("Done") { dismiss() }
          .keyboardShortcut(.defaultAction)
          .accessibilityIdentifier("about.acknowledgements.done")
      }
    }
    .padding()
    .frame(width: 420)
    .fixedSize(horizontal: false, vertical: true)
  }
}

private struct AcknowledgementsSection: View {
  let title: LocalizedStringKey
  let entries: [Acknowledgement]

  var body: some View {
    VStack(alignment: .leading) {
      Text(title)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)

      Grid(alignment: .leading, verticalSpacing: 3) {
        ForEach(entries) { entry in
          GridRow(alignment: .firstTextBaseline) {
            Link(destination: entry.url) {
              Text(entry.name).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(entry.license)
              .foregroundStyle(.secondary)
              .gridColumnAlignment(.trailing)
          }
        }
      }
      .font(.callout)
    }
  }
}

#Preview("Acknowledgements") {
  AcknowledgementsSheet()
}
