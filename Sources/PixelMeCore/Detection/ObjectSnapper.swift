/// The area tool's engine: shrink a roughly drawn box to the bounds of the
/// object inside it.
///
/// The object is wherever there is a sharp edge. A pixel counts when one of its
/// neighbours differs from it by more than the edge step and that neighbour is
/// nearer the background (the most common grey on the box's border), so the
/// pixel is on the object's side of the edge. Soft shadows fade by a level or
/// two per pixel and never count, however dark they get near the object.
/// Tolerance sets how faint an edge may be and still count.
///
/// When nothing inside has a sharp edge (a blurred blob), it falls back to
/// "everything that differs from the background by more than the tolerance".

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
        let box = edgeBounds(buffer, x0: x0, y0: y0, x1: x1, y1: y1, bg: bg, step: edgeStep(tolerance))
            ?? differenceBounds(buffer, x0: x0, y0: y0, x1: x1, y1: y1, bg: bg, threshold: tolerance.lumaThreshold)
        guard let (minX, minY, maxX, maxY) = box else { return nil }
        let left = buffer.globalX(pixelBoundary: minX), right = buffer.globalX(pixelBoundary: maxX + 1)
        let top = buffer.globalY(pixelBoundary: minY), bottom = buffer.globalY(pixelBoundary: maxY + 1)
        return LogicalRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Smallest jump between neighbouring pixels that counts as an edge.
    static func edgeStep(_ t: Tolerance) -> Int {
        switch t {
        case .zero: return 0
        case .low: return 4
        case .medium: return 8
        case .high, .patterns: return 16
        }
    }

    typealias Box = (minX: Int, minY: Int, maxX: Int, maxY: Int)

    static func edgeBounds(_ b: LumaBuffer, x0: Int, y0: Int, x1: Int, y1: Int, bg: Int, step: Int) -> Box? {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        let px = b.pixels, row = b.bytesPerRow
        for y in y0..<y1 {
            for x in x0..<x1 {
                let v = Int(px[y * row + x])
                let dv = abs(v - bg)
                guard dv > 0 else { continue }
                var edge = false
                func check(_ nx: Int, _ ny: Int) {
                    guard !edge, nx >= 0, ny >= 0, nx < b.width, ny < b.height else { return }
                    let n = Int(px[ny * row + nx])
                    if abs(v - n) > step && abs(n - bg) < dv { edge = true }
                }
                check(x - 1, y); check(x + 1, y); check(x, y - 1); check(x, y + 1)
                guard edge else { continue }
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        return maxX >= 0 ? (minX, minY, maxX, maxY) : nil
    }

    static func differenceBounds(_ b: LumaBuffer, x0: Int, y0: Int, x1: Int, y1: Int, bg: Int, threshold t: Int) -> Box? {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in y0..<y1 {
            let row = y * b.bytesPerRow
            for x in x0..<x1 where abs(Int(b.pixels[row + x]) - bg) > t {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        return maxX >= 0 ? (minX, minY, maxX, maxY) : nil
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
