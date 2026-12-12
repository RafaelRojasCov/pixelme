// Generated from replica/design/tokens.json by replica/design/gen_tokens.py. Do not edit.

// swiftlint:disable all

/// A colour as plain numbers, so PixelMeCore stays free of AppKit.
public struct RGBA: Hashable, Codable, Sendable {
    public var r: Double, g: Double, b: Double, a: Double
    public init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }
    public init(hex: UInt32, alpha: Double = 1) {
        self.init(r: Double((hex >> 16) & 0xFF) / 255,
                  g: Double((hex >> 8) & 0xFF) / 255,
                  b: Double(hex & 0xFF) / 255, a: alpha)
    }
    public func withAlpha(_ alpha: Double) -> RGBA { RGBA(r: r, g: g, b: b, a: alpha) }
}

public struct TypeStyle: Hashable, Sendable {
    public let size: Double, lineHeight: Double, weight: Int
}

public enum DesignTokens {

    /// UI colours, light appearance.
    public enum Palette {
        public static let bg = RGBA(hex: 0xFFFFFF)
        public static let surface = RGBA(hex: 0xF5F6F8)
        public static let border = RGBA(hex: 0xE2E5EA)
        public static let borderInput = RGBA(hex: 0x858D99)
        public static let text = RGBA(hex: 0x15181D)
        public static let textMuted = RGBA(hex: 0x59626E)
        public static let accent = RGBA(hex: 0x2F5BEA)
        public static let onAccent = RGBA(hex: 0xFFFFFF)
        public static let danger = RGBA(hex: 0xC62F2F)
        public static let success = RGBA(hex: 0x1F7A4D)
        public static let warning = RGBA(hex: 0x9A5800)
    }

    public enum Dark {
        public static let bg = RGBA(hex: 0x18191D)
        public static let surface = RGBA(hex: 0x222429)
        public static let border = RGBA(hex: 0x33363D)
        public static let borderInput = RGBA(hex: 0x7F8794)
        public static let text = RGBA(hex: 0xECEEF1)
        public static let textMuted = RGBA(hex: 0xA3AAB5)
        public static let accent = RGBA(hex: 0x7D9BFF)
        public static let onAccent = RGBA(hex: 0x0B0D12)
        public static let danger = RGBA(hex: 0xFF7B7B)
        public static let success = RGBA(hex: 0x4CC38A)
        public static let warning = RGBA(hex: 0xF0B44C)
    }

    public enum Overlay {
        public static let measure = RGBA(hex: 0x7C3AED)
        public static let guide = RGBA(hex: 0x0B7FA3)
        public static let halo = RGBA(hex: 0xFFFFFF)
        public static let labelBg = RGBA(hex: 0x1C1D21)
        public static let labelText = RGBA(hex: 0xFFFFFF)
        public static let labelTextMuted = RGBA(hex: 0xB4B9C2)
        public static let labelBgLight = RGBA(hex: 0xFFFFFF)
        public static let labelTextLight = RGBA(hex: 0x15181D)
        public static let labelTextMutedLight = RGBA(hex: 0x59626E)
        public static let handleFill = RGBA(hex: 0xFFFFFF)
        public static let crosshair = RGBA(hex: 0x7C3AED)
        public static let toastBg = RGBA(hex: 0x1C1D21)
        public static let toastText = RGBA(hex: 0xFFFFFF)
    }

    public enum Metrics {
        public static let lineWidth: Double = 1
        public static let haloWidth: Double = 1
        public static let capLength: Double = 6
        public static let areaFillOpacity: Double = 0.16
        public static let areaStrokeWidth: Double = 1
        public static let areaStrokeWidthSelected: Double = 1.5
        public static let rawAreaDash: [Double] = [4, 3]
        public static let handleSize: Double = 7
        public static let labelHeight: Double = 18
        public static let labelPaddingX: Double = 6
        public static let labelOffset: Double = 12
        public static let labelBgOpacity: Double = 0.92
        public static let guideHitWidth: Double = 6
        public static let toastHeight: Double = 28
        public static let edgeMargin: Double = 4
        public static let loupeSize: Double = 132
        public static let loupeZoom: Double = 8
        public static let loupeOffset: Double = 24
        public static let loupeRingWidth: Double = 2
        public static let screenshotPadding: Double = 8
        public static let hintPadding: Double = 10
        public static let hintRowHeight: Double = 22
        public static let hintMargin: Double = 20
        public static let hintColumnGap: Double = 10
        public static let hintKeycapPaddingX: Double = 5
        public static let hintKeycapRadius: Double = 4
        public static let hintKeycapOpacity: Double = 0.18
        public static let hintTypeSize: Double = 12
    }

    public enum Radius {
        public static let label: Double = 4
        public static let control: Double = 6
        public static let card: Double = 10
        public static let window: Double = 12
        public static let pill: Double = 999
    }

    public static let space: [Double] = [0, 2, 4, 6, 8, 12, 16, 20, 24, 32]

    public enum Typography {
        public static let label = TypeStyle(size: 11, lineHeight: 14, weight: 600)
        public static let caption = TypeStyle(size: 11, lineHeight: 14, weight: 400)
        public static let callout = TypeStyle(size: 12, lineHeight: 16, weight: 400)
        public static let body = TypeStyle(size: 13, lineHeight: 18, weight: 400)
        public static let headline = TypeStyle(size: 13, lineHeight: 18, weight: 600)
        public static let title = TypeStyle(size: 17, lineHeight: 22, weight: 600)
        public static let display = TypeStyle(size: 26, lineHeight: 32, weight: 700)
    }

    public enum Motion {
        public static let instant: Double = 0.0  // seconds
        public static let fast: Double = 0.1  // seconds
        public static let base: Double = 0.18  // seconds
    }
}
