#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Auto contrast for overlay labels: pick the label appearance that stands out
/// most against whatever pixels are underneath it. Pure maths, no AppKit.

public enum LabelAppearance: String, Sendable, Codable {
    /// Dark pill, light text. The default, best on light content.
    case dark
    /// Light pill, dark text. Used over dark content.
    case light
}

public enum AutoContrast {

    /// WCAG 2 relative luminance of an sRGB colour (alpha ignored), 0...1.
    public static func relativeLuminance(_ c: RGBA) -> Double {
        func channel(_ v: Double) -> Double {
            v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
    }

    /// WCAG 2 contrast ratio between two luminances, 1...21.
    public static func contrastRatio(luminance a: Double, _ b: Double) -> Double {
        let hi = max(a, b), lo = min(a, b)
        return (hi + 0.05) / (lo + 0.05)
    }

    public static func contrastRatio(_ a: RGBA, _ b: RGBA) -> Double {
        contrastRatio(luminance: relativeLuminance(a), relativeLuminance(b))
    }

    /// The label appearance with the higher contrast against a background whose
    /// average relative luminance is `luminance`. Ties go to `.dark`.
    public static func appearance(
        forBackgroundLuminance luminance: Double,
        dark: RGBA = DesignTokens.Overlay.labelBg,
        light: RGBA = DesignTokens.Overlay.labelBgLight
    ) -> LabelAppearance {
        let l = min(max(luminance, 0), 1)
        let darkRatio = contrastRatio(luminance: relativeLuminance(dark), l)
        let lightRatio = contrastRatio(luminance: relativeLuminance(light), l)
        return lightRatio > darkRatio ? .light : .dark
    }
}

