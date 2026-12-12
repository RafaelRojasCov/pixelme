/// Display geometry in one coordinate space for the whole app.
///
/// PixelMe stores and computes everything in **global points with a top-left
/// origin** at the top-left of the primary display, y growing down. That is the
/// CoreGraphics / ScreenCaptureKit convention. AppKit uses a bottom-left origin
/// at the bottom-left of the primary display, y growing up; convert at the edges
/// with `ScreenSpace`.

public struct DisplayInfo: Hashable, Codable, Sendable {
    /// `CGDirectDisplayID`.
    public var id: UInt32
    /// Frame in global top-left points.
    public var frame: LogicalRect
    /// Backing scale factor: pixels per point (1 or 2, sometimes other values).
    public var scale: Double

    public init(id: UInt32, frame: LogicalRect, scale: Double) {
        self.id = id
        self.frame = frame
        self.scale = scale
    }

    /// Whether a global top-left point is on this display. Right and bottom
    /// edges are exclusive, so a point on a shared edge belongs to one display.
    public func contains(_ p: LogicalPoint) -> Bool {
        p.x >= frame.minX && p.x < frame.maxX && p.y >= frame.minY && p.y < frame.maxY
    }

    /// Global top-left point → this display's local top-left point.
    public func local(_ p: LogicalPoint) -> LogicalPoint {
        LogicalPoint(x: p.x - frame.minX, y: p.y - frame.minY)
    }

    /// This display's local point → global top-left point.
    public func global(_ p: LogicalPoint) -> LogicalPoint {
        LogicalPoint(x: p.x + frame.minX, y: p.y + frame.minY)
    }
}

public enum ScreenSpace {

    /// AppKit global point (bottom-left origin) → global top-left point.
    /// `primaryHeight` is the height of the primary display (`NSScreen.screens[0]`).
    public static func topLeft(fromAppKit p: LogicalPoint, primaryHeight: Double) -> LogicalPoint {
        LogicalPoint(x: p.x, y: primaryHeight - p.y)
    }

    /// AppKit global rect (bottom-left origin) → global top-left rect.
    public static func topLeft(fromAppKit r: LogicalRect, primaryHeight: Double) -> LogicalRect {
        LogicalRect(x: r.minX, y: primaryHeight - r.maxY, width: r.size.width, height: r.size.height)
    }

    /// Global top-left point → AppKit global point.
    public static func appKit(fromTopLeft p: LogicalPoint, primaryHeight: Double) -> LogicalPoint {
        LogicalPoint(x: p.x, y: primaryHeight - p.y)
    }

    /// The display under a global top-left point, if any.
    public static func display(at p: LogicalPoint, in displays: [DisplayInfo]) -> DisplayInfo? {
        displays.first { $0.contains(p) }
    }
}
