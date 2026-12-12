/// Every user setting, read from UserDefaults. SwiftUI binds the same keys with
/// @AppStorage; the overlay reads a snapshot when it opens.

#if os(macOS)
import AppKit
import PixelMeCore

enum PrefKey {
    static let tolerance = "app.pixelme.tolerance"
    static let showUnits = "app.pixelme.showUnits"              // the unit label after numbers
    static let unit = "app.pixelme.unit"                        // MeasureUnit raw value
    static let showAspectRatio = "app.pixelme.showAspectRatio"
    static let showSizeIndicators = "app.pixelme.showSizeIndicators"
    static let labelStyle = "app.pixelme.labelStyle"            // auto | dark | light
    static let measureColor = "app.pixelme.measureColor"        // "#RRGGBB"; missing = design token
    static let guideColor = "app.pixelme.guideColor"
    static let backgroundMode = "app.pixelme.backgroundMode"
    static let restoreSession = "app.pixelme.restoreSession"
    static let screenshotFolder = "app.pixelme.screenshotFolder" // path; missing = Desktop
    static let screenshotPadding = "app.pixelme.screenshotPadding" // include padding; ⌥ flips it
    static let screenshotDownscale = "app.pixelme.screenshotDownscale"
    static let screenshotSound = "app.pixelme.screenshotSound"
    static let disabledApps = "app.pixelme.disabledApps"        // [bundle id]
    static let showHints = "app.pixelme.showHints"              // key tips card while measuring
}

enum LabelStyle: String, CaseIterable { case auto, dark, light }

/// A snapshot of the settings the overlay uses.
struct Prefs {
    var showUnits = true
    var unit = MeasureUnit.points
    var showAspectRatio = false
    var showSizeIndicators = false
    var labelStyle = LabelStyle.auto
    var measureColor = DesignTokens.Overlay.measure
    var guideColor = DesignTokens.Overlay.guide
    var backgroundMode = true
    var restoreSession = true
    var screenshotFolder: URL?
    var screenshotPadding = true
    var screenshotDownscale = false
    var screenshotSound = true
    var disabledApps: [String] = []
    var showHints = true

    static var current: Prefs {
        let d = UserDefaults.standard
        var p = Prefs()
        func bool(_ k: String, _ def: Bool) -> Bool { d.object(forKey: k) as? Bool ?? def }
        p.showUnits = bool(PrefKey.showUnits, true)
        p.unit = d.string(forKey: PrefKey.unit).flatMap(MeasureUnit.init(rawValue:)) ?? .points
        p.showAspectRatio = bool(PrefKey.showAspectRatio, false)
        p.showSizeIndicators = bool(PrefKey.showSizeIndicators, false)
        p.labelStyle = d.string(forKey: PrefKey.labelStyle).flatMap(LabelStyle.init) ?? .auto
        p.measureColor = d.string(forKey: PrefKey.measureColor).flatMap(RGBA.init(hexString:)) ?? DesignTokens.Overlay.measure
        p.guideColor = d.string(forKey: PrefKey.guideColor).flatMap(RGBA.init(hexString:)) ?? DesignTokens.Overlay.guide
        p.backgroundMode = bool(PrefKey.backgroundMode, true)
        p.restoreSession = bool(PrefKey.restoreSession, true)
        p.screenshotFolder = d.string(forKey: PrefKey.screenshotFolder).map { URL(fileURLWithPath: $0, isDirectory: true) }
        p.screenshotPadding = bool(PrefKey.screenshotPadding, true)
        p.screenshotDownscale = bool(PrefKey.screenshotDownscale, false)
        p.screenshotSound = bool(PrefKey.screenshotSound, true)
        p.disabledApps = d.stringArray(forKey: PrefKey.disabledApps) ?? []
        p.showHints = bool(PrefKey.showHints, true)
        return p
    }

    /// Labels on a display with this pixel scale.
    func units(scale: Double) -> UnitDisplay {
        UnitDisplay(unit: unit, scale: scale, showSuffix: showUnits)
    }

    /// Label pill for a background: the user's fixed choice, or auto contrast.
    func label(forLuminance lum: Double?) -> LabelAppearance {
        switch labelStyle {
        case .dark: return .dark
        case .light: return .light
        case .auto: return lum.map { AutoContrast.appearance(forBackgroundLuminance: $0) } ?? .dark
        }
    }
}

extension RGBA {
    init?(hexString s: String) {
        let t = s.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard t.count == 6, let v = UInt32(t, radix: 16) else { return nil }
        self.init(hex: v)
    }

    var hexString: String {
        String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }
}
#endif
