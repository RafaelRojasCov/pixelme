/// The real answer to "can PixelMe see the screen?": ask ScreenCaptureKit.
///
/// `CGPreflightScreenCaptureAccess()` can say no while System Settings shows
/// PixelMe switched on (seen on macOS 26 with an ad-hoc signed build), so it is
/// only a hint. Listing shareable content succeeds exactly when capture will.
/// Every check is written to ~/Library/Logs/PixelMe/PixelMe.log.

#if os(macOS)
import AppKit
import CoreGraphics
import ScreenCaptureKit

enum ScreenAccess {

    /// True when ScreenCaptureKit will hand us the displays.
    static func check() async -> Bool {
        let preflight = CGPreflightScreenCaptureAccess()
        do {
            let content = try await ShareableContentCache.shared.refresh()   // also warms the cache for the first measure
            let ok = !content.displays.isEmpty
            DiagnosticsLog.write("screen access: preflight=\(preflight) screencapturekit=ok displays=\(content.displays.count)")
            return ok
        } catch {
            let ns = error as NSError
            DiagnosticsLog.write("screen access: preflight=\(preflight) screencapturekit=error domain=\(ns.domain) code=\(ns.code) \(ns.localizedDescription)")
            return false
        }
    }
}

/// A small append-only log the user can attach to a bug report.
enum DiagnosticsLog {
    static let url: URL = {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/PixelMe", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("PixelMe.log")
    }()

    static func write(_ message: String) {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] ?? "?") (\(info?["CFBundleVersion"] ?? "?"))"
        let line = "\(ISO8601DateFormatter().string(from: Date())) [\(version) pid \(getpid())] \(message)\n"
        NSLog("PixelMe: %@", message)
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
}
#endif
