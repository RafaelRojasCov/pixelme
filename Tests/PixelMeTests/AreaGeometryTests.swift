import XCTest
@testable import PixelMeCore

final class AreaGeometryTests: XCTestCase {
    private let r = LogicalRect(x: 10, y: 20, width: 40, height: 30)

    func testMidHandlesOnlyOnLongEnoughSides() {
        XCTAssertEqual(AreaGeometry.handles(for: r).count, 8)
        XCTAssertEqual(AreaGeometry.handles(for: LogicalRect(x: 0, y: 0, width: 40, height: 10)).count, 6)
        XCTAssertEqual(AreaGeometry.handles(for: LogicalRect(x: 0, y: 0, width: 10, height: 10)).count, 4)
    }

    func testHandleHit() {
        XCTAssertEqual(AreaGeometry.handle(at: LogicalPoint(x: 52, y: 48), of: r), .bottomRight)
        XCTAssertEqual(AreaGeometry.handle(at: LogicalPoint(x: 30, y: 17), of: r), .top)
        XCTAssertNil(AreaGeometry.handle(at: LogicalPoint(x: 30, y: 35), of: r))
    }

    func testResizeMovesOnlyTheGrabbedSide() {
        XCTAssertEqual(AreaGeometry.resize(r, handle: .right, to: LogicalPoint(x: 70, y: 999), keepRatio: false),
                       LogicalRect(x: 10, y: 20, width: 60, height: 30))
        XCTAssertEqual(AreaGeometry.resize(r, handle: .left, to: LogicalPoint(x: 60, y: 0), keepRatio: false),
                       LogicalRect(x: 50, y: 20, width: 10, height: 30), "dragging past the other side flips")
    }

    func testShiftKeepsTheRatioOnCorners() {
        let out = AreaGeometry.resize(r, handle: .bottomRight, to: LogicalPoint(x: 90, y: 55), keepRatio: true)
        XCTAssertEqual(out.origin, LogicalPoint(x: 10, y: 20))
        XCTAssertEqual(out.size.width, 80)
        XCTAssertEqual(out.size.height, 60)
        let tl = AreaGeometry.resize(r, handle: .topLeft, to: LogicalPoint(x: 0, y: 19), keepRatio: true)
        XCTAssertEqual(tl.maxX, 50); XCTAssertEqual(tl.maxY, 50)
        XCTAssertEqual(tl.size.width / tl.size.height, 4.0 / 3.0, accuracy: 1e-9)
    }

    func testAspectRatio() {
        XCTAssertEqual(AreaGeometry.aspectRatio(width: 1920, height: 1080), "16:9")
        XCTAssertEqual(AreaGeometry.aspectRatio(width: 100, height: 100), "1:1")
        XCTAssertEqual(AreaGeometry.aspectRatio(width: 333, height: 100), "3.33:1")
        XCTAssertEqual(AreaGeometry.aspectRatio(width: 100, height: 250), "2:5")
        XCTAssertEqual(AreaGeometry.aspectRatio(width: 100, height: 333), "1:3.33")
        XCTAssertNil(AreaGeometry.aspectRatio(width: 0, height: 10))
    }
}
