/// Captures every display once with ScreenCaptureKit and turns each frame into
/// a `LumaBuffer` for the edge scanner. PixelMe's own windows are excluded, so
/// the overlay never measures itself.
///
/// One still frame per display at activation (the "frozen" behaviour). Live
/// `SCStream` updates arrive with the freeze toggle (milestone 3).

#if os(macOS)
import AppKit
import CoreGraphics
import ScreenCaptureKit
import PixelMeCore

enum CaptureError: Error, CustomStringConvertible {
    case noPermission
    case noDisplays
    case conversionFailed(displayID: UInt32)

    var description: String {
        switch self {
        case .noPermission: return "PixelMe can't see the screen yet. Allow it under Screen Recording in System Settings."
        case .noDisplays: return "No displays were found to measure."
        case .conversionFailed(let id): return "Couldn't read the pixels of display \(id)."
        }
    }
}

/// What ScreenCaptureKit can see, fetched ahead of time: asking for it takes a
/// large share of the time between the hotkey and the overlay appearing.
actor ShareableContentCache {
    static let shared = ShareableContentCache()
    private var content: SCShareableContent?

    func current(covering ids: [UInt32]) async throws -> SCShareableContent {
        if let c = content, ids.allSatisfy({ id in c.displays.contains { $0.displayID == id } }) {
            return c
        }
        return try await refresh()
    }

    @discardableResult
    func refresh() async throws -> SCShareableContent {
        let c = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        content = c
        return c
    }

    func invalidate() { content = nil }
}

struct DisplayCapture {

    struct Timing: CustomStringConvertible {
        var content = 0.0, capture = 0.0, convert = 0.0
        var description: String { String(format: "content %.0f ms, capture %.0f ms, convert %.0f ms", content, capture, convert) }
    }

    /// One frame per connected display, keyed by `CGDirectDisplayID`, as grey levels for
    /// measuring and as the colour image for the loupe. Displays are captured in parallel.
    func captureAll(displays: [DisplayInfo]) async throws
        -> (frames: [UInt32: LumaBuffer], images: [UInt32: CGImage], timing: Timing) {
        var timing = Timing()
        var t = Date()
        // Don't trust CGPreflightScreenCaptureAccess (see ScreenAccess): ask ScreenCaptureKit,
        // and treat its refusal as "no permission".
        let content: SCShareableContent
        do {
            content = try await ShareableContentCache.shared.current(covering: displays.map(\.id))
        } catch {
            throw CaptureError.noPermission
        }
        timing.content = Date().timeIntervalSince(t) * 1000
        let me = content.applications.first { $0.processID == getpid() }

        t = Date()
        let shots = try await withThrowingTaskGroup(of: (DisplayInfo, CGImage).self) { group in
            for info in displays {
                guard let scDisplay = content.displays.first(where: { $0.displayID == info.id }) else { continue }
                let filter = me.map { SCContentFilter(display: scDisplay, excludingApplications: [$0], exceptingWindows: []) }
                    ?? SCContentFilter(display: scDisplay, excludingWindows: [])
                let config = SCStreamConfiguration()
                config.width = Int((info.frame.size.width * info.scale).rounded())
                config.height = Int((info.frame.size.height * info.scale).rounded())
                config.showsCursor = false
                config.captureResolution = .best
                group.addTask {
                    do {
                        return (info, try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config))
                    } catch let e as NSError where e.domain == SCStreamErrorDomain && e.code == SCStreamError.userDeclined.rawValue {
                        throw CaptureError.noPermission
                    }
                }
            }
            var out: [(DisplayInfo, CGImage)] = []
            for try await shot in group { out.append(shot) }
            return out
        }
        timing.capture = Date().timeIntervalSince(t) * 1000

        t = Date()
        let frames = try await withThrowingTaskGroup(of: LumaBuffer.self) { group in
            for (info, image) in shots {
                group.addTask {
                    guard let b = Self.luma(from: image, display: info) else { throw CaptureError.conversionFailed(displayID: info.id) }
                    return b
                }
            }
            var out: [UInt32: LumaBuffer] = [:]
            for try await b in group { out[b.display.id] = b }
            return out
        }
        timing.convert = Date().timeIntervalSince(t) * 1000
        guard !frames.isEmpty else { throw CaptureError.noDisplays }
        var images: [UInt32: CGImage] = [:]
        for (info, image) in shots { images[info.id] = image }
        return (frames, images, timing)
    }

    /// Draws the frame into an 8-bit grey bitmap. Row 0 of the bitmap is the top row.
    /// The scale is taken from the real image width, which differs from the backing
    /// scale on some scaled display modes.
    static func luma(from image: CGImage, display: DisplayInfo) -> LumaBuffer? {
        let w = image.width, h = image.height
        guard w > 0, h > 0, let gray = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2) else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h)
        let ok = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w, space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
                return false
            }
            ctx.interpolationQuality = .none
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        var info = display
        info.scale = Double(w) / display.frame.size.width
        var buffer = LumaBuffer(width: w, height: h, pixels: pixels, display: info)
        // Colour for the "ignore patterns" level, converted only if that level is used.
        buffer.colors = ColorPlane(width: w, height: h) { rgba(from: image) }
        return buffer
    }

    /// The frame as RGBA 8-bit sRGB, row 0 at the top.
    static func rgba(from image: CGImage) -> ColorPlane.Pixels? {
        let w = image.width, h = image.height
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ok = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        let start = Date()
        defer { DiagnosticsLog.write("colour frame ready in \(Int(Date().timeIntervalSince(start) * 1000)) ms") }
        return ok ? (bytes, w * 4) : nil
    }
}

extension NSScreen {
    var displayID: UInt32 {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// This screen as a `DisplayInfo` in global top-left points.
    var displayInfo: DisplayInfo {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? frame.height
        let f = frame
        let r = ScreenSpace.topLeft(fromAppKit: LogicalRect(x: f.minX, y: f.minY, width: f.width, height: f.height),
                                    primaryHeight: primaryHeight)
        return DisplayInfo(id: displayID, frame: r, scale: backingScaleFactor)
    }
}
#endif
