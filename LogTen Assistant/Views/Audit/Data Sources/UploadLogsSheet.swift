import FlightSources
import Foundation
import Observation
import SwiftUI

/// Audit ▸ Upload Data Logs to FlySto…: choose logs, watch FlySto take them, then sync.
struct UploadLogsSheet: View {
  private static let width = 480.0

  @Environment(\.dismiss)
  private var dismiss
  @State private var model: UploadLogsModel

  let session: LogbookSession

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading) {
        VStack(alignment: .leading, spacing: 4) {
          Text("Upload Data Logs to FlySto")
            .font(.headline)
          Text(
            "Choose the data logs your avionics recorded. FlySto parses them, and the next sync brings the results here."
          )
          .foregroundStyle(.secondary)
        }
        if !model.uploads.isEmpty {
          UploadTable(uploads: model.uploads)
        }
      }
      .padding()
      Divider()
      UploadButtonBar(model: model, session: session, dismiss: { dismiss() })
        .padding()
    }
    .frame(width: Self.width)
    .fixedSize(horizontal: false, vertical: true)
    .interactiveDismissDisabled(model.isUploading)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("uploadLogsSheet")
  }

  /// Creates the sheet for a session.
  init(session: LogbookSession) {
    self.session = session
    _model = State(initialValue: UploadLogsModel(client: session.services.flySto()))
  }

  /// Creates the sheet around a model, for previews.
  init(session: LogbookSession, model: UploadLogsModel) {
    self.session = session
    _model = State(initialValue: model)
  }
}

/// Each chosen file and where its upload stands.
private struct UploadTable: View {
  let uploads: [UploadLogsModel.Upload]

  @ScaledMetric private var height = 160.0

  var body: some View {
    Table(uploads) {
      TableColumn("File") { upload in
        Text(upload.file.lastPathComponent)
          .lineLimit(1)
          .truncationMode(.middle)
          .help(upload.file.lastPathComponent)
      }
      .width(min: 160, ideal: 240)
      TableColumn("Status") { upload in
        UploadStateText(state: upload.state)
          .lineLimit(1)
          .foregroundStyle(.secondary)
          .help(upload.state.title)
      }
      .width(min: 100, ideal: 160)
    }
    .tableStyle(.bordered)
    .alternatingRowBackgrounds()
    .frame(height: height)
    .accessibilityIdentifier("uploadLogs.table")
  }
}

/// Where an upload stands, with a spinner while the file is being sent.
private struct UploadStateText: View {
  let state: UploadLogsModel.State

  var body: some View {
    if case .uploading = state {
      ActivityLabel(state.title)
    } else {
      Text(state.title)
    }
  }
}

/// The sheet's buttons: help on the leading edge, then closing or stopping, and choosing logs or
/// syncing once they're uploaded.
private struct UploadButtonBar: View {
  let model: UploadLogsModel
  let session: LogbookSession
  let dismiss: () -> Void

  private var hasUploaded: Bool { !model.uploads.isEmpty && !model.isUploading }

  var body: some View {
    HStack {
      HelpTopicLink(anchor: .flySto, accessibilityIdentifier: "uploadLogs.help")
      Spacer()
      if model.isUploading {
        Button("Stop") { model.cancel() }
          .keyboardShortcut(.cancelAction)
          .accessibilityIdentifier("uploadLogs.stop")
      } else if hasUploaded {
        Button("Done") { dismiss() }
          .keyboardShortcut(.cancelAction)
          .accessibilityIdentifier("uploadLogs.close")
      } else {
        Button("Cancel") { dismiss() }
          .keyboardShortcut(.cancelAction)
          .accessibilityIdentifier("uploadLogs.close")
      }
      if hasUploaded {
        Button("Sync FlySto") {
          dismiss()
          Task { await session.syncFlySto() }
        }
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier("uploadLogs.sync")
      } else {
        Button("Choose Logs…") { model.upload(FilePanels.chooseDataLogs()) }
          .disabled(model.isUploading)
          .keyboardShortcut(.defaultAction)
          .accessibilityIdentifier("uploadLogs.choose")
      }
    }
  }
}

extension UploadLogsModel.State {
  fileprivate var title: String {
    switch self {
      case .waiting: String(localized: "Waiting")
      case .uploading: String(localized: "Uploading…")
      case .processed(let count): String(localized: "\(count, format: .number) logs")
      case .alreadyUploaded: String(localized: "Already in FlySto")
      case .pending: String(localized: "Still processing")
      case .failed(let reason): reason
    }
  }
}

extension PreviewHelper {
  /**
   An Upload Data Logs model showing uploads of a G1000's data logs.

   - Parameters:
     - session: A loaded session.
     - isUploading: Whether to show the uploads partway, rather than done.
   */
  static func uploadLogsModel(in session: LogbookSession, isUploading: Bool) -> UploadLogsModel {
    let files = [
      "log_260518_0912_KPAO.csv", "log_260518_1347_KSQL.csv", "log_260519_0805_KPAO.csv",
      "log_260520_1530_KMRY.csv", "log_260520_1712_KPAO.csv"
    ]
    let states: [UploadLogsModel.State] =
      isUploading
      ? [.processed(3), .alreadyUploaded, .uploading, .waiting, .waiting]
      : [
        .processed(3), .alreadyUploaded, .processed(2), .pending,
        .failed("FlySto couldn’t read the file. It may not be a data log.")
      ]
    let uploads = zip(files, states).map { file, state in
      UploadLogsModel.Upload(file: URL(filePath: "/Volumes/G1000/data_log/\(file)"), state: state)
    }
    let model = UploadLogsModel(client: session.services.flySto())
    model.showForPreview(uploads, isUploading: isUploading)
    return model
  }
}

#Preview("No Logs Chosen", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  UploadLogsSheet(session: session)
}

#Preview("Uploading", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  UploadLogsSheet(
    session: session,
    model: PreviewHelper.uploadLogsModel(in: session, isUploading: true)
  )
}

#Preview("Uploaded", traits: .sampleSession()) {
  @Environment(LogbookSession.self)
  @Previewable var session
  UploadLogsSheet(
    session: session,
    model: PreviewHelper.uploadLogsModel(in: session, isUploading: false)
  )
}
