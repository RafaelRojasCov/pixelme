import XCTest
@testable import PixelMeCore

final class MeasureUnitTests: XCTestCase {

    func testConversions() {
        let retina = UnitDisplay(unit: .screenPixels, scale: 2)
        XCTAssertEqual(retina.text(128.5), "257")
        XCTAssertEqual(retina.suffix, "px")
        let css = UnitDisplay(unit: .pixels, scale: 2)
        XCTAssertEqual(css.text(128.5), "128.5", "design-tool px are points")
        XCTAssertEqual(css.suffix, "px")
        XCTAssertEqual(UnitDisplay(unit: .points, scale: 2).suffix, "pt")
        XCTAssertNil(UnitDisplay(unit: .points, scale: 2, showSuffix: false).suffix)
        XCTAssertEqual(retina.size(40, 20), "80 × 40")
    }

    func testCopyUsesTheUnitAndTheDisplayScale() {
        let d = DisplayInfo(id: 2, frame: LogicalRect(x: 0, y: 0, width: 100, height: 60), scale: 2)
        let buf = LumaBuffer(width: 200, height: 120, pixels: [UInt8](repeating: 255, count: 200 * 120), display: d)
        let pixels: PixelLookup = { p in d.contains(p) ? buf : nil }
        var m = OverlayModel()
        m.unit = .screenPixels
        m.apply(.press(LogicalPoint(x: 10, y: 10), raw: true), pixels: pixels)
        m.apply(.drag(LogicalPoint(x: 50, y: 30), raw: true), pixels: pixels)
        m.apply(.release(LogicalPoint(x: 50, y: 30), raw: true), pixels: pixels)
        XCTAssertEqual(m.apply(.copy, pixels: pixels), [.copy("80 × 40"), .toast("Copied 80 × 40 px")])
        m.unit = .points
        XCTAssertEqual(m.apply(.copy, pixels: pixels), [.copy("40 × 20"), .toast("Copied 40 × 20 pt")])
    }
}
