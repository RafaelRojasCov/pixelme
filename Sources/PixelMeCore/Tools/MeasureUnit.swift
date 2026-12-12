/// What the numbers mean.
///
/// macOS lays out in points. Design tools and CSS call the same numbers "px", so
/// `.pixels` shows point values with a px label. `.screenPixels` shows the
/// display's real pixels: points × the display's scale (2 on Retina).
public enum MeasureUnit: String, CaseIterable, Codable, Sendable {
    case points
    case pixels
    case screenPixels

    public var suffix: String { self == .points ? "pt" : "px" }

    /// Spoken name, for VoiceOver.
    public var spoken: String { self == .points ? "points" : "pixels" }

    public func value(_ points: Double, scale: Double) -> Double {
        self == .screenPixels ? points * scale : points
    }
}

/// A unit applied on one display: converts point values and labels them.
public struct UnitDisplay: Equatable, Sendable {
    public var unit: MeasureUnit
    public var scale: Double
    public var showSuffix: Bool

    public init(unit: MeasureUnit = .points, scale: Double = 2, showSuffix: Bool = true) {
        self.unit = unit
        self.scale = scale
        self.showSuffix = showSuffix
    }

    public func value(_ points: Double) -> Double { unit.value(points, scale: scale) }

    /// "128", "128.5": the number only.
    public func text(_ points: Double) -> String { MeasureFormat.points(value(points)) }

    /// "128 × 64": the number pair, as copied.
    public func size(_ w: Double, _ h: Double) -> String { "\(text(w)) × \(text(h))" }

    /// The label after numbers, or nil when hidden.
    public var suffix: String? { showSuffix ? unit.suffix : nil }
}
