/// The live distance stops at guides and at the sides of measured areas, not
/// only at edges in the pixels, so "how far is this from my guide" is one hover.

public enum DistanceSnapper {

    public static func clip(_ r: DistanceResult, displayID: UInt32,
                            guides: [MeasureGuide], areas: [MeasureArea]) -> DistanceResult {
        var out = r
        let c = r.cursor
        func barrierX(_ x: Double) {
            if x <= c.x, x > out.left { out.left = x; out.hitLeft = true }
            if x > c.x, x < out.right { out.right = x; out.hitRight = true }
        }
        func barrierY(_ y: Double) {
            if y <= c.y, y > out.top { out.top = y; out.hitTop = true }
            if y > c.y, y < out.bottom { out.bottom = y; out.hitBottom = true }
        }
        for g in guides where g.displayID == displayID {
            g.axis == .vertical ? barrierX(g.position) : barrierY(g.position)
        }
        for a in areas where a.displayID == displayID {
            let f = a.rect
            if c.y >= f.minY && c.y <= f.maxY { barrierX(f.minX); barrierX(f.maxX) }
            if c.x >= f.minX && c.x <= f.maxX { barrierY(f.minY); barrierY(f.maxY) }
        }
        return out
    }
}
