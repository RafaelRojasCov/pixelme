/// The area tool's engine: shrink a roughly drawn box to the bounds of the
/// object inside it.
///
/// The background is the most common grey level on the box's border (whatever
/// the user drew around). Every pixel inside that differs from it by more than
/// the tolerance belongs to "the object"; the result is their bounding box.

public enum ObjectSnapper {

    /// The object's bounds inside `rect` (global points), or nil when the box is
    /// uniform (nothing to snap to) or off this buffer's display.
    public static func snap(_ rect: LogicalRect, in buffer: LumaBuffer, tolerance: Tolerance) -> LogicalRect? {
        let s = buffer.scale
        let local = buffer.display.local(rect.origin)
        let x0 = max(0, Int((local.x * s).rounded(.down)))
        let y0 = max(0, Int((local.y * s).rounded(.down)))
        let x1 = min(buffer.width, Int(((local.x + rect.size.width) * s).rounded(.up)))
        let y1 = min(buffer.height, Int(((local.y + rect.size.height) * s).rounded(.up)))
        guard x1 - x0 >= 3, y1 - y0 >= 3 else { return nil }

        let bg = Int(borderMode(buffer, x0: x0, y0: y0, x1: x1, y1: y1))
        let t = tolerance.lumaThreshold
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in y0..<y1 {
            let row = y * buffer.bytesPerRow
            for x in x0..<x1 where abs(Int(buffer.pixels[row + x]) - bg) > t {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard maxX >= 0 else { return nil }
        let left = buffer.globalX(pixelBoundary: minX), right = buffer.globalX(pixelBoundary: maxX + 1)
        let top = buffer.globalY(pixelBoundary: minY), bottom = buffer.globalY(pixelBoundary: maxY + 1)
        return LogicalRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Most common grey level along the box's four edges.
    static func borderMode(_ b: LumaBuffer, x0: Int, y0: Int, x1: Int, y1: Int) -> UInt8 {
        var hist = [Int](repeating: 0, count: 256)
        for x in x0..<x1 {
            hist[Int(b[x, y0])] += 1
            hist[Int(b[x, y1 - 1])] += 1
        }
        for y in y0..<y1 {
            hist[Int(b[x0, y])] += 1
            hist[Int(b[x1 - 1, y])] += 1
        }
        var best = 0
        for v in 1..<256 where hist[v] > hist[best] { best = v }
        return UInt8(best)
    }
}
