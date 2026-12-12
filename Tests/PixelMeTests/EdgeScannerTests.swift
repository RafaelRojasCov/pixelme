import XCTest
@testable import PixelMeCore

final class EdgeScannerTests: XCTestCase {

    /// A display-sized white frame with one dark rectangle (in points), drawn at `scale`.
    /// Optional `shadow`: a 2 pt band of nearly-white grey around the rectangle.
    private func frame(display: DisplayInfo, rect: (x: Int, y: Int, w: Int, h: Int),
                       ink: UInt8 = 30, shadow: UInt8? = nil) -> LumaBuffer {
        let s = Int(display.scale)
        let w = Int(display.frame.size.width) * s, h = Int(display.frame.size.height) * s
        var px = [UInt8](repeating: 255, count: w * h)
        func paint(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ v: UInt8) {
            for y in (y0 * s)..<(y1 * s) { for x in (x0 * s)..<(x1 * s) { px[y * w + x] = v } }
        }
        if let shadow { paint(rect.x - 2, rect.y - 2, rect.x + rect.w + 2, rect.y + rect.h + 2, shadow) }
        paint(rect.x, rect.y, rect.x + rect.w, rect.y + rect.h, ink)
        return LumaBuffer(width: w, height: h, pixels: px, display: display)
    }

    private let display1x = DisplayInfo(id: 1, frame: LogicalRect(x: 0, y: 0, width: 100, height: 60), scale: 1)

    func testInsideRectangleFindsItsEdges() throws {
        let buf = frame(display: display1x, rect: (20, 10, 40, 30))
        let r = try XCTUnwrap(EdgeScanner.distances(at: LogicalPoint(x: 30, y: 20), in: buf, tolerance: .zero))
        XCTAssertEqual([r.left, r.right, r.top, r.bottom], [20, 60, 10, 40])
        XCTAssertEqual(r.width, 40); XCTAssertEqual(r.height, 30)
        XCTAssertTrue(r.hitLeft && r.hitRight && r.hitTop && r.hitBottom)
    }

    func testOutsideRunsToRectangleAndScreenEdge() throws {
        let buf = frame(display: display1x, rect: (20, 10, 40, 30))
        let r = try XCTUnwrap(EdgeScanner.distances(at: LogicalPoint(x: 80, y: 20), in: buf, tolerance: .zero))
        XCTAssertEqual(r.left, 60); XCTAssertTrue(r.hitLeft)
        XCTAssertEqual(r.right, 100); XCTAssertFalse(r.hitRight)
        XCTAssertEqual(r.top, 0); XCTAssertFalse(r.hitTop)
        XCTAssertEqual(r.bottom, 60); XCTAssertFalse(r.hitBottom)
    }

    func testRetinaResultsAreInPoints() throws {
        let d = DisplayInfo(id: 2, frame: LogicalRect(x: 0, y: 0, width: 100, height: 60), scale: 2)
        let buf = frame(display: d, rect: (20, 10, 40, 30))
        XCTAssertEqual(buf.width, 200)
        let r = try XCTUnwrap(EdgeScanner.distances(at: LogicalPoint(x: 30.25, y: 20.75), in: buf, tolerance: .zero))
        XCTAssertEqual([r.left, r.right, r.top, r.bottom], [20, 60, 10, 40])
    }

    func testSecondaryDisplayWithNegativeOriginUsesGlobalPoints() throws {
        let d = DisplayInfo(id: 3, frame: LogicalRect(x: -100, y: -60, width: 100, height: 60), scale: 1)
        let buf = frame(display: d, rect: (20, 10, 40, 30))
        let r = try XCTUnwrap(EdgeScanner.distances(at: LogicalPoint(x: -70, y: -40), in: buf, tolerance: .zero))
        XCTAssertEqual([r.left, r.right, r.top, r.bottom], [-80, -40, -50, -20])
        XCTAssertNil(EdgeScanner.distances(at: LogicalPoint(x: 5, y: 5), in: buf, tolerance: .zero))
    }

    func testToleranceIgnoresShadows() throws {
        let buf = frame(display: display1x, rect: (20, 10, 40, 30), shadow: 245)
        let p = LogicalPoint(x: 80, y: 20) // white, right of the rectangle
        let strict = try XCTUnwrap(EdgeScanner.distances(at: p, in: buf, tolerance: .zero))
        XCTAssertEqual(strict.left, 62, "stops at the shadow")
        let relaxed = try XCTUnwrap(EdgeScanner.distances(at: p, in: buf, tolerance: .medium))
        XCTAssertEqual(relaxed.left, 60, "looks through the shadow to the object")
    }

    func testToleranceSteps() {
        XCTAssertEqual(Tolerance.zero.lowered, .zero)
        XCTAssertEqual(Tolerance.patterns.raised, .patterns)
        XCTAssertEqual(Tolerance.low.raised, .medium)
        XCTAssertTrue(Tolerance.zero.lumaThreshold < Tolerance.high.lumaThreshold)
    }

    func testAverageLuminance() throws {
        let buf = frame(display: display1x, rect: (20, 10, 40, 30), ink: 0)
        XCTAssertEqual(try XCTUnwrap(buf.averageLuminance(in: LogicalRect(x: 0, y: 45, width: 50, height: 10))), 1, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(buf.averageLuminance(in: LogicalRect(x: 25, y: 15, width: 10, height: 10))), 0, accuracy: 1e-9)
        XCTAssertNil(buf.averageLuminance(in: LogicalRect(x: 500, y: 500, width: 10, height: 10)))
    }
}

final class DisplaysTests: XCTestCase {

    func testAppKitConversionRoundTrips() {
        let p = LogicalPoint(x: 10, y: 900)
        let tl = ScreenSpace.topLeft(fromAppKit: p, primaryHeight: 1117)
        XCTAssertEqual(tl, LogicalPoint(x: 10, y: 217))
        XCTAssertEqual(ScreenSpace.appKit(fromTopLeft: tl, primaryHeight: 1117), p)
    }

    func testAppKitRectConversion() {
        // A 1080-pt-high external display sitting above a 1117-pt primary display.
        let r = LogicalRect(x: 0, y: 1117, width: 1920, height: 1080)
        XCTAssertEqual(ScreenSpace.topLeft(fromAppKit: r, primaryHeight: 1117),
                       LogicalRect(x: 0, y: -1080, width: 1920, height: 1080))
    }

    func testSharedEdgeBelongsToOneDisplay() {
        let a = DisplayInfo(id: 1, frame: LogicalRect(x: 0, y: 0, width: 100, height: 100), scale: 2)
        let b = DisplayInfo(id: 2, frame: LogicalRect(x: 100, y: 0, width: 100, height: 100), scale: 1)
        XCTAssertEqual(ScreenSpace.display(at: LogicalPoint(x: 100, y: 50), in: [a, b])?.id, 2)
        XCTAssertEqual(ScreenSpace.display(at: LogicalPoint(x: 99.5, y: 50), in: [a, b])?.id, 1)
        XCTAssertNil(ScreenSpace.display(at: LogicalPoint(x: 250, y: 50), in: [a, b]))
    }
}
