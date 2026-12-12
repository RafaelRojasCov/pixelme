#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// One display's pixels as 8-bit luminance, the input to every detection step.
///
/// Values are gamma-encoded grey levels (0 black ... 255 white), as produced by
/// drawing the captured frame into an 8-bit grey bitmap. Row 0 is the top row.

public struct LumaBuffer: Sendable {
    public let width: Int
    public let height: Int
    public let bytesPerRow: Int
    public let pixels: [UInt8]
    /// The display this frame belongs to: its global frame and scale.
    public let display: DisplayInfo
    /// The same frame in colour, when the capture provides it (used by the
    /// "ignore patterns" level; converted on first use).
    public var colors: ColorPlane?

    public init(width: Int, height: Int, bytesPerRow: Int? = nil, pixels: [UInt8], display: DisplayInfo) {
        let bpr = bytesPerRow ?? width
        precondition(width >= 0 && height >= 0 && bpr >= width, "bad buffer size")
        precondition(pixels.count >= bpr * height, "pixel array too small")
        self.width = width
        self.height = height
        self.bytesPerRow = bpr
        self.pixels = pixels
        self.display = display
    }

    @inline(__always)
    public subscript(x: Int, y: Int) -> UInt8 {
        pixels[y * bytesPerRow + x]
    }

    public var scale: Double { display.scale }

    /// Global top-left point → pixel indices, or nil when off this frame.
    public func pixel(at p: LogicalPoint) -> (x: Int, y: Int)? {
        let local = display.local(p)
        let x = Int((local.x * scale).rounded(.down))
        let y = Int((local.y * scale).rounded(.down))
        guard x >= 0, y >= 0, x < width, y < height else { return nil }
        return (x, y)
    }

    /// Pixel boundary (in pixels from the display's left/top) → global points.
    public func globalX(pixelBoundary px: Int) -> Double { display.frame.minX + Double(px) / scale }
    public func globalY(pixelBoundary py: Int) -> Double { display.frame.minY + Double(py) / scale }

    /// Average WCAG relative luminance (0...1) of the pixels under a global rect,
    /// sampling at most ~1,000 pixels. Returns nil when the rect is off-frame.
    public func averageLuminance(in r: LogicalRect) -> Double? {
        let a = display.local(r.origin)
        var x0 = Int((a.x * scale).rounded(.down)), y0 = Int((a.y * scale).rounded(.down))
        var x1 = Int(((a.x + r.size.width) * scale).rounded(.up)), y1 = Int(((a.y + r.size.height) * scale).rounded(.up))
        x0 = max(0, x0); y0 = max(0, y0); x1 = min(width, x1); y1 = min(height, y1)
        guard x1 > x0, y1 > y0 else { return nil }
        let step = max(1, Int((Double((x1 - x0) * (y1 - y0)) / 1000).squareRoot()))
        var sum = 0.0, n = 0.0
        var y = y0
        while y < y1 {
            var x = x0
            while x < x1 {
                sum += LumaBuffer.linear[Int(self[x, y])]
                n += 1
                x += step
            }
            y += step
        }
        return sum / n
    }

    /// sRGB transfer curve, precomputed: grey level → linear luminance.
    static let linear: [Double] = (0...255).map { i in
        let v = Double(i) / 255
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
}

