public import Foundation
import StreamingCSV

/// A table written as CSV for use in a spreadsheet: a header row of column titles, then one row
/// per value.
public struct CSVExport<Row>: Sendable {
  /// The columns, in order.
  public var columns: [Column]

  /// Creates an export with columns.
  public init(columns: [Column]) {
    self.columns = columns
  }

  /// The rows as CSV, quoted where a cell needs it.
  public func data(for rows: [Row]) async throws -> Data {
    let (writer, destination) = StreamingCSVWriter.inMemory()
    try await writer.writeRow(columns.map(\.title))
    for row in rows {
      try await writer.writeRow(columns.map { $0.value(row) })
    }
    try await writer.flush()
    return await destination.getData()
  }

  /// One column: its title and how to read its cell from a row.
  public struct Column: Sendable {
    /// The column's title in the header row.
    public var title: String

    /// The cell for a row.
    public var value: @Sendable (Row) -> String

    /// Creates a column.
    public init(_ title: String, value: @escaping @Sendable (Row) -> String) {
      self.title = title
      self.value = value
    }
  }
}
