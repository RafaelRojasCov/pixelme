import XCTest
@testable import PixelMeCore

final class AutoContrastTests: XCTestCase {

    func testLuminanceOfBlackAndWhite() {
        XCTAssertEqual(AutoContrast.relativeLuminance(RGBA(hex: 0x000000)), 0, accuracy: 1e-9)
        XCTAssertEqual(AutoContrast.relativeLuminance(RGBA(hex: 0xFFFFFF)), 1, accuracy: 1e-9)
    }

    func testContrastRatioMatchesWCAG() {
        XCTAssertEqual(AutoContrast.contrastRatio(RGBA(hex: 0x000000), RGBA(hex: 0xFFFFFF)), 21, accuracy: 0.01)
        // Same value contrast.py reports for text-muted on bg.
        XCTAssertEqual(AutoContrast.contrastRatio(DesignTokens.Palette.textMuted, DesignTokens.Palette.bg),
                       6.18, accuracy: 0.01)
    }

    func testDarkLabelOnLightContent() {
        XCTAssertEqual(AutoContrast.appearance(forBackgroundLuminance: 1.0), .dark)
        XCTAssertEqual(AutoContrast.appearance(forBackgroundLuminance: 0.5), .dark)
    }

    func testLightLabelOnDarkContent() {
        XCTAssertEqual(AutoContrast.appearance(forBackgroundLuminance: 0.0), .light)
        XCTAssertEqual(AutoContrast.appearance(forBackgroundLuminance: 0.05), .light)
    }

    func testCrossoverIsAroundPointTwo() {
        XCTAssertEqual(AutoContrast.appearance(forBackgroundLuminance: 0.15), .light)
        XCTAssertEqual(AutoContrast.appearance(forBackgroundLuminance: 0.25), .dark)
    }

    func testOutOfRangeLuminanceIsClamped() {
        XCTAssertEqual(AutoContrast.appearance(forBackgroundLuminance: -3), .light)
        XCTAssertEqual(AutoContrast.appearance(forBackgroundLuminance: 7), .dark)
    }
}
