/// Where a guide lands: on the nearest edge, area side or midpoint between two
/// guides within a few points of the cursor, else on the cursor (snapped to the
/// pixel grid).

public enum GuideSnapper {

    public struct Result: Equatable, Sendable {
        public var displayID: UInt32
        public var axis: GuideAxis
        public var position: Double
        public var kind: Kind

        public enum Kind: Equatable, Sendable { case free, edge, area, midpoint }
    }

    /// Snap distance in points.
    public static let reach = 5.0

    public static func snap(axis: GuideAxis, cursor p: LogicalPoint, buffer: LumaBuffer,
                            edges: DistanceResult?, areas: [MeasureArea], guides: [MeasureGuide]) -> Result {
        let id = buffer.display.id
        let c = axis == .vertical ? p.x : p.y
        var candidates: [(Double, Result.Kind)] = []

        if let e = edges {
            if axis == .vertical {
                if e.hitLeft { candidates.append((e.left, .edge)) }
                if e.hitRight { candidates.append((e.right, .edge)) }
            } else {
                if e.hitTop { candidates.append((e.top, .edge)) }
                if e.hitBottom { candidates.append((e.bottom, .edge)) }
            }
        }
        for a in areas where a.displayID == id {
            if axis == .vertical {
                candidates += [(a.rect.minX, .area), (a.rect.maxX, .area)]
            } else {
                candidates += [(a.rect.minY, .area), (a.rect.maxY, .area)]
            }
        }
        let same = guides.filter { $0.displayID == id && $0.axis == axis }.map(\.position).sorted()
        if same.count >= 2 {
            for i in 0..<(same.count - 1) {
                candidates.append(((same[i] + same[i + 1]) / 2, .midpoint))
            }
        }

        let best = candidates
            .filter { abs($0.0 - c) <= reach }
            .min { abs($0.0 - c) < abs($1.0 - c) }
        if let best {
            return Result(displayID: id, axis: axis, position: best.0, kind: best.1)
        }
        let s = buffer.scale
        return Result(displayID: id, axis: axis, position: (c * s).rounded() / s, kind: .free)
    }

    /// Gaps between neighbouring parallel guides on one display, for the distance badges.
    public static func gaps(_ guides: [MeasureGuide], axis: GuideAxis, displayID: UInt32) -> [(from: Double, to: Double)] {
        let p = guides.filter { $0.axis == axis && $0.displayID == displayID }.map(\.position).sorted()
        guard p.count >= 2 else { return [] }
        return (0..<(p.count - 1)).compactMap { i in p[i + 1] > p[i] ? (p[i], p[i + 1]) : nil }
    }
}
