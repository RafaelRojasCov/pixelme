/// The "ignore patterns" level: stop only where a different *area* starts.
///
/// Textured wallpapers, doodles, text and hairlines are made of thin strokes on
/// one background. Their contrast can be as strong as a real boundary's, so no
/// threshold separates them. What does: after a stroke the background comes back,
/// after a boundary it doesn't. A pixel that differs from the background counts
/// as an edge only when the new colour fills a block beyond it (`depth` pixels
/// along the scan, `halfWidth` either side). Colour is compared per channel, so a
/// green that is exactly as bright as a beige still counts as different.

public enum PatternScanner {
    /// Largest per-channel difference still "the background's colour".
    static let sameColour = 10
    /// The block a new area must fill, in pixels.
    static let depth = 6
    static let halfWidth = 3
    static let filled = 0.8

    public static func distances(at point: LogicalPoint, in buffer: LumaBuffer) -> DistanceResult? {
        guard let (cx, cy) = buffer.pixel(at: point) else { return nil }
        let px = Reader(buffer)
        let bg = px.background(around: cx, cy)
        @inline(__always) func differs(_ x: Int, _ y: Int) -> Bool {
            let c = px[x, y]
            return max(abs(c.r - bg.r), abs(c.g - bg.g), abs(c.b - bg.b)) > sameColour
        }

        /// Does a different area start at (x, y), going (dx, dy)?
        func areaStarts(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Bool {
            var total = 0, hits = 0
            for t in 0..<depth {
                for s in -halfWidth...halfWidth {
                    let qx = x + t * dx + s * dy, qy = y + t * dy + s * dx   // (dy, dx) is perpendicular
                    guard qx >= 0, qy >= 0, qx < px.width, qy < px.height else { continue }
                    total += 1
                    if differs(qx, qy) { hits += 1 }
                }
            }
            return total >= depth * 2 && Double(hits) >= filled * Double(total)
        }

        /// Walk from the cursor; the boundary index and whether an edge stopped the walk.
        func walk(_ dx: Int, _ dy: Int) -> (Int, Bool) {
            var x = cx, y = cy
            while true {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < px.width, ny < px.height else {
                    return (dx < 0 ? 0 : dx > 0 ? px.width : dy < 0 ? 0 : px.height, false)
                }
                if differs(nx, ny) && areaStarts(nx, ny, dx, dy) {
                    // Pixel edges: going left/up the boundary is the far side of the area's first pixel.
                    return (dx < 0 ? nx + 1 : dx > 0 ? nx : dy < 0 ? ny + 1 : ny, true)
                }
                x = nx; y = ny
            }
        }

        let (l, hl) = walk(-1, 0), (r, hr) = walk(1, 0), (t, ht) = walk(0, -1), (b, hb) = walk(0, 1)
        return DistanceResult(
            cursor: point,
            left: buffer.globalX(pixelBoundary: l), right: buffer.globalX(pixelBoundary: r),
            top: buffer.globalY(pixelBoundary: t), bottom: buffer.globalY(pixelBoundary: b),
            hitLeft: hl, hitRight: hr, hitTop: ht, hitBottom: hb)
    }

    /// Colour when the capture has it, otherwise grey as colour.
    private struct Reader {
        let width: Int, height: Int
        let luma: LumaBuffer
        let rgba: ColorPlane.Pixels?

        init(_ b: LumaBuffer) {
            luma = b
            width = b.width
            height = b.height
            rgba = b.colors.flatMap { $0.width == b.width && $0.height == b.height ? $0.pixels() : nil }
        }

        @inline(__always) subscript(x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
            if let rgba {
                let i = y * rgba.bytesPerRow + x * 4
                return (Int(rgba.bytes[i]), Int(rgba.bytes[i + 1]), Int(rgba.bytes[i + 2]))
            }
            let v = Int(luma[x, y])
            return (v, v, v)
        }

        /// The most common colour near the cursor, so starting on a stroke still
        /// measures the background around it.
        func background(around cx: Int, _ cy: Int, radius: Int = 5) -> (r: Int, g: Int, b: Int) {
            var buckets: [Int: (n: Int, r: Int, g: Int, b: Int)] = [:]
            for y in max(0, cy - radius)...min(height - 1, cy + radius) {
                for x in max(0, cx - radius)...min(width - 1, cx + radius) {
                    let c = self[x, y]
                    let key = (c.r >> 3) << 10 | (c.g >> 3) << 5 | (c.b >> 3)
                    let e = buckets[key] ?? (0, 0, 0, 0)
                    buckets[key] = (e.n + 1, e.r + c.r, e.g + c.g, e.b + c.b)
                }
            }
            guard let m = buckets.values.max(by: { $0.n < $1.n }) else { return self[cx, cy] }
            return (m.r / m.n, m.g / m.n, m.b / m.n)
        }
    }
}
