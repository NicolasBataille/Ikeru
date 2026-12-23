import CoreGraphics
import Foundation
import SQLite3

/// Every stroke of the content bundle, read in one pass.
///
/// `ContentRepository` answers one character at a time, asynchronously, which
/// is right for a lesson and wrong for a wall of two hundred characters that
/// must all be there on the first frame.
public enum StrokeLibrary {
    /// Polylines in KanjiVG's 109 × 109 square, by character. Empty when the
    /// bundle cannot be read: callers then fall back to the typeface.
    public static func load(bundleURL: URL) -> [String: [[CGPoint]]] {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(bundleURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return [:] }
        let sql = """
        SELECT character, stroke_order_svg FROM kana WHERE stroke_order_svg IS NOT NULL
        UNION ALL SELECT character, stroke_order_svg FROM kanji WHERE stroke_order_svg IS NOT NULL
        """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [:] }

        let service = StrokeDataService()
        var library: [String: [[CGPoint]]] = [:]
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let character = sqlite3_column_text(statement, 0),
                  let svg = sqlite3_column_text(statement, 1),
                  let data = service.parseStrokes(from: String(cString: svg)) else { continue }
            library[String(cString: character)] = data.strokes.map(\.points)
        }
        return library
    }
}
