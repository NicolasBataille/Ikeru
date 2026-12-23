#if IKERU_DEV_TOOLS
import Foundation
import os

// MARK: - StrokeCaptureLog (dev tools only)

/// Dumps every finished stroke, in viewBox coordinates, as JSON.
///
/// Why this exists: **no genuine human stroke has ever been recorded in this
/// repo.** Every fixture `StrokeAccuracyService` is tested against is
/// synthetic, and the only positive test feeds the reference path straight
/// back into the scorer — so the scorer has never met a real, imperfect
/// stroke. Its tolerances (endpoint gap 0.08, length ratio 0.60-2.00, …) are
/// therefore reasoned from geometry and from constructed failures, not from
/// measurement of a finger. That is a guess, and it is labelled as one.
///
/// This hook is what makes a future device-trace pass possible: trace a
/// handful of characters on a real device, pull the JSON, replay it through
/// the scorer, and replace the guessed constants with measured ones.
///
/// Writes to the app's Documents directory (reachable via Xcode's "Download
/// Container…" or the Files app) because `os.Logger` truncates a dynamic
/// string well below the size of a 100-point stroke. The log line carries the
/// path so the file is findable. Gated by `IKERU_DEV_TOOLS`, which ships in
/// Release/TestFlight today and is removed before App Store submission — see
/// CLAUDE.md, "Removing IKERU_DEV_TOOLS".
enum StrokeCaptureLog {

    private static let logger = Logger(subsystem: "com.ikeru.app", category: "StrokeCapture")

    static func capture(_ points: [CGPoint], strokeIndex: Int, viewBox: (width: Int, height: Int)) {
        let payload: [String: Any] = [
            "capturedAt": ISO8601DateFormatter().string(from: Date()),
            "strokeIndex": strokeIndex,
            "viewBoxWidth": viewBox.width,
            "viewBoxHeight": viewBox.height,
            "pointCount": points.count,
            "points": points.map { ["x": $0.x, "y": $0.y] },
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted]),
              let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        else {
            logger.error("Stroke capture failed: could not serialize or locate Documents")
            return
        }

        let directory = documents.appendingPathComponent("StrokeCaptures", isDirectory: true)
        let file = directory.appendingPathComponent("stroke-\(Int(Date().timeIntervalSince1970 * 1000)).json")

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            logger.info("Captured stroke \(strokeIndex) — \(points.count) points → \(file.path, privacy: .public)")
        } catch {
            logger.error("Stroke capture failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
#endif
