/// The distance tool's engine: from the cursor, walk left, right, up and down
/// until the pixels change, and report where they changed.
///
/// "Change" means the grey level differs from the pixel under the cursor by more
/// than the tolerance threshold. Comparing against the start pixel (not the
/// previous pixel) means soft gradients and shadows don't stop the walk once the
/// tolerance is raised, which is the whole point of the tolerance control.

public enum Tolerance: Int, CaseIterable, Codable, Sendable, Comparable {
    /// Any change at all is an edge.
    case zero
    case low
    case medium
    /// Ignores shadows, soft gradients and anti-aliasing.
    case high
    /// Looks past thin strokes (textured wallpapers, doodles, text, hairlines) and
    /// stops where a different area starts, comparing colour. See PatternScanner.
    case patterns

    /// Largest grey-level difference (0...255) still treated as "the same".
    public var lumaThreshold: Int {
        switch self {
        case .zero: return 0
        case .low: return 6
        case .medium: return 16
        case .high, .patterns: return 36
        }
    }

    public static func < (a: Tolerance, b: Tolerance) -> Bool { a.rawValue < b.rawValue }

    public var raised: Tolerance { Tolerance(rawValue: min(rawValue + 1, Tolerance.patterns.rawValue))! }
    public var lowered: Tolerance { Tolerance(rawValue: max(rawValue - 1, Tolerance.zero.rawValue))! }
}

/// The free space around the cursor, bounded by the nearest edge on each side.
/// All values are global top-left points.
public struct DistanceResult: Equatable, Sendable {
    public var cursor: LogicalPoint
    public var left: Double
    public var right: Double
    public var top: Double
    public var bottom: Double
    /// Whether each side stopped at a real edge (false = ran off the display).
    public var hitLeft: Bool, hitRight: Bool, hitTop: Bool, hitBottom: Bool

    public var width: Double { right - left }
    public var height: Double { bottom - top }
}

public enum EdgeScanner {

    /// Distances from `point` to the nearest edges in `buffer`.
    /// Returns nil when the point is not on this buffer's display.
    public static func distances(at point: LogicalPoint, in buffer: LumaBuffer,
                                 tolerance: Tolerance) -> DistanceResult? {
        if tolerance == .patterns { return PatternScanner.distances(at: point, in: buffer) }
        guard let (cx, cy) = buffer.pixel(at: point) else { return nil }
        let start = Int(buffer[cx, cy])
        let t = tolerance.lumaThreshold
        @inline(__always) func same(_ x: Int, _ y: Int) -> Bool { abs(Int(buffer[x, y]) - start) <= t }

        // Each boundary is a pixel *edge* index: the left edge of a pixel column x is x.
        var x = cx
        while x > 0 && same(x - 1, cy) { x -= 1 }
        let leftPx = x, hitLeft = x > 0
        x = cx
        while x < buffer.width - 1 && same(x + 1, cy) { x += 1 }
        let rightPx = x + 1, hitRight = rightPx < buffer.width

        var y = cy
        while y > 0 && same(cx, y - 1) { y -= 1 }
        let topPx = y, hitTop = y > 0
        y = cy
        while y < buffer.height - 1 && same(cx, y + 1) { y += 1 }
        let bottomPx = y + 1, hitBottom = bottomPx < buffer.height

        return DistanceResult(
            cursor: point,
            left: buffer.globalX(pixelBoundary: leftPx), right: buffer.globalX(pixelBoundary: rightPx),
            top: buffer.globalY(pixelBoundary: topPx), bottom: buffer.globalY(pixelBoundary: bottomPx),
            hitLeft: hitLeft, hitRight: hitRight, hitTop: hitTop, hitBottom: hitBottom)
    }
}
