import LogbookModel
import Regulations
import SwiftUI

/// Logbook Settings ▸ Custom Fields: which of the logbook's fields holds each value the checks
/// need. Checks whose fields are unmapped don't run.
struct CustomFieldsSettingsView: View {
  @Binding var mapping: FieldMapping
  let customFields: [CustomFieldDefinition]

  var body: some View {
    VStack(alignment: .leading) {
      Text(
        "Choose the LogTen field that holds each value the rules read. A rule doesn’t run until the fields it reads are mapped."
      )
      .foregroundStyle(.secondary)
      FieldMappingTable(mapping: $mapping, customFields: customFields)
    }
    .padding()
  }
}

/// Every role, grouped by the record it belongs to, with the field that holds it and the rules
/// that read it. Each role's description is its help tag.
private struct FieldMappingTable: View {
  @Binding var mapping: FieldMapping
  let customFields: [CustomFieldDefinition]

  var body: some View {
    Table(of: MappingRow.self) {
      TableColumn("Value") { row in
        Text(row.role.title).help(row.role.summary)
      }
      .width(min: 140, ideal: 210)
      TableColumn("LogTen Field") { row in
        FieldRolePicker(role: row.role, mapping: $mapping, customFields: customFields)
          .spotlightTarget(row.id)
      }
      .width(min: 140, ideal: 180)
      TableColumn("Used By") { row in
        DependentRulesCell(role: row.role, isMapped: mapping[row.role] != nil)
      }
      .width(min: 120, ideal: 220)
    } rows: {
      Section("Flight Fields") {
        ForEach(MappingRow.rows(for: .flight)) { TableRow($0) }
      }
      Section("Aircraft Type Fields") {
        ForEach(MappingRow.rows(for: .aircraftType)) { TableRow($0) }
      }
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .accessibilityIdentifier("customFields.table")
  }
}

/// A row of the mapping table: one role.
private struct MappingRow: Identifiable {
  let role: FieldRole

  /// The role as a setting Logbook Settings can point out.
  var id: SettingsTarget { .fieldRole(role) }

  /// The rows for the roles of one kind of record, in catalog order.
  static func rows(for entity: LogTenEntity) -> [Self] {
    FieldRole.allCases.filter { $0.entity == entity }.map(Self.init)
  }
}

/// Chooses the field that holds one role.
private struct FieldRolePicker: View {
  let role: FieldRole
  @Binding var mapping: FieldMapping
  let customFields: [CustomFieldDefinition]

  private var builtInOptions: [FieldOption] {
    [mapping[role]].compactMap(\.self)
      .filter { $0.customSlot == nil }
      .map { FieldOption(key: $0, title: String(localized: "LogTen \(role.title)")) }
  }

  private var customOptions: [FieldOption] {
    customFields.filter { role.accepts($0.key) }
      .map { FieldOption(key: $0.key, title: $0.title) }
      .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
  }

  private var selection: Binding<LogTenFieldKey?> {
    Binding {
      mapping[role]
    } set: { key in
      try? mapping.assign(key, to: role)
    }
  }

  var body: some View {
    Picker(role.title, selection: selection) {
      Text("Not Mapped").tag(LogTenFieldKey?.none)
      if !builtInOptions.isEmpty {
        Divider()
        ForEach(builtInOptions, id: \.key) { option in
          Text(option.title).tag(LogTenFieldKey?.some(option.key))
        }
      }
      if !customOptions.isEmpty {
        Divider()
        ForEach(customOptions, id: \.key) { option in
          Text(option.title).tag(LogTenFieldKey?.some(option.key))
        }
      }
    }
    .labelsHidden()
    .accessibilityIdentifier("customFields.role.\(role.rawValue)")
  }
}

/// The rules that read a role, marked when they can't run because it isn't mapped.
private struct DependentRulesCell: View {
  let role: FieldRole
  let isMapped: Bool

  private var titles: String { role.dependentRules.map(\.title).formatted(.list(type: .and)) }

  var body: some View {
    if role.dependentRules.isEmpty {
      EmptyView()
    } else if isMapped {
      Text(titles).help(String(localized: "Used by \(titles)."))
    } else {
      Label(titles, systemImage: "exclamationmark.triangle")
        .foregroundStyle(.secondary)
        .help(String(localized: "Until this is mapped, these rules aren’t checked: \(titles)."))
    }
  }
}

/// A field a role can be mapped to.
private struct FieldOption {
  let key: LogTenFieldKey
  let title: String
}

#Preview("In Logbook Settings", traits: .sampleSession { $0.logbookSettingsPage = .customFields }) {
  @Environment(LogbookSession.self)
  @Previewable var session
  LogbookSettingsSheet(session: session)
}

#Preview(
  "Fields to Map",
  traits: .sampleSession { session in
    session.spotlitSettings = [.fieldRole(.nightVisionGoggleProficiencyCheck)]
    session.logbookSettingsPage = .customFields
  }
) {
  @Environment(LogbookSession.self)
  @Previewable var session
  LogbookSettingsSheet(session: session)
}

#Preview("Nothing Mapped", traits: .sampleSession()) {
  @Previewable @State var mapping = FieldMapping()
  @Environment(LogbookSession.self)
  @Previewable var session
  CustomFieldsSettingsView(mapping: $mapping, customFields: session.logbook?.customFields ?? [])
    .frame(width: 760, height: 440)
}
