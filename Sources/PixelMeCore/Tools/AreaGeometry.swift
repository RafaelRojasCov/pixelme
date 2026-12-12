/// Handles, resizing and aspect ratio of a measured area. One rule for where
/// handles are, shared by drawing (PixelMeUI) and hit-testing (OverlayModel).

import Foundation

public enum AreaHandle: String, CaseIterable, Codable, Sendable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

    public var isCorner: Bool { [.topLeft, .topRight, .bottomRight, .bottomLeft].contains(self) }
    /// True when dragging this handle moves along x only (left, right) or y only (top, bottom).
    public var horizontalOnly: Bool { self == .left || self == .right }
    public var verticalOnly: Bool { self == .top || self == .bottom }
}

public enum AreaGeometry {

    /// Side midpoint handles only on sides at least this long (points).
    public static let midHandleMinLength = 24.0
    /// How far from a handle's centre a press still grabs it (points).
    public static let handleReach = 6.5

    public static func handles(for r: LogicalRect) -> [(handle: AreaHandle, at: LogicalPoint)] {
        var out: [(AreaHandle, LogicalPoint)] = [
            (.topLeft, LogicalPoint(x: r.minX, y: r.minY)), (.topRight, LogicalPoint(x: r.maxX, y: r.minY)),
            (.bottomLeft, LogicalPoint(x: r.minX, y: r.maxY)), (.bottomRight, LogicalPoint(x: r.maxX, y: r.maxY)),
        ]
        if r.size.width >= midHandleMinLength {
            out += [(.top, LogicalPoint(x: r.midX, y: r.minY)), (.bottom, LogicalPoint(x: r.midX, y: r.maxY))]
        }
        if r.size.height >= midHandleMinLength {
            out += [(.left, LogicalPoint(x: r.minX, y: r.midY)), (.right, LogicalPoint(x: r.maxX, y: r.midY))]
        }
        return out
    }

    /// The handle under `p`, nearest first.
    public static func handle(at p: LogicalPoint, of r: LogicalRect) -> AreaHandle? {
        handles(for: r)
            .map { ($0.handle, max(abs($0.at.x - p.x), abs($0.at.y - p.y))) }
            .filter { $0.1 <= handleReach }
            .min { $0.1 < $1.1 }?.0
    }

    /// `original` with `handle` dragged to `p`. The opposite side stays put. With
    /// `keepRatio`, a corner keeps the original proportion (the side that moved
    /// more leads). Dragging past the opposite side flips the box.
    public static func resize(_ original: LogicalRect, handle: AreaHandle, to p: LogicalPoint, keepRatio: Bool) -> LogicalRect {
        var minX = original.minX, maxX = original.maxX, minY = original.minY, maxY = original.maxY
        switch handle {
        case .topLeft: minX = p.x; minY = p.y
        case .top: minY = p.y
        case .topRight: maxX = p.x; minY = p.y
        case .right: maxX = p.x
        case .bottomRight: maxX = p.x; maxY = p.y
        case .bottom: maxY = p.y
        case .bottomLeft: minX = p.x; maxY = p.y
        case .left: minX = p.x
        }
        if keepRatio, handle.isCorner, original.size.width > 0, original.size.height > 0 {
            let ratio = original.size.width / original.size.height
            let w = abs(maxX - minX), h = abs(maxY - minY)
            let (nw, nh) = w / ratio >= h ? (w, w / ratio) : (h * ratio, h)
            // Grow away from the fixed corner.
            switch handle {
            case .topLeft: minX = maxX - nw * sign(maxX - minX); minY = maxY - nh * sign(maxY - minY)
            case .topRight: maxX = minX + nw * sign(maxX - minX); minY = maxY - nh * sign(maxY - minY)
            case .bottomRight: maxX = minX + nw * sign(maxX - minX); maxY = minY + nh * sign(maxY - minY)
            case .bottomLeft: minX = maxX - nw * sign(maxX - minX); maxY = minY + nh * sign(maxY - minY)
            default: break
            }
        }
        return LogicalRect(x: min(minX, maxX), y: min(minY, maxY), width: abs(maxX - minX), height: abs(maxY - minY))
    }

    private static func sign(_ v: Double) -> Double { v < 0 ? -1 : 1 }

    /// "16:9", "1:1", "2:1"; "1.78:1" when no small whole ratio fits.
    public static func aspectRatio(width: Double, height: Double) -> String? {
        let w = Int(width.rounded()), h = Int(height.rounded())
        guard w > 0, h > 0 else { return nil }
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        let g = gcd(w, h)
        if w / g <= 32 && h / g <= 32 { return "\(w / g):\(h / g)" }
        let r = Double(w) / Double(h)
        return r >= 1 ? "\(MeasureFormat.ratio(r)):1" : "1:\(MeasureFormat.ratio(1 / r))"
    }
}

public extension MeasureFormat {
    /// Two decimals, trailing zeros dropped: 1.78, 2.5, 3.
    static func ratio(_ v: Double) -> String {
        let r = (v * 100).rounded() / 100
        var s = String(format: "%.2f", r)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
}
