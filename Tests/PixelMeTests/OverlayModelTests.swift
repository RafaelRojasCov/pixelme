import XCTest
@testable import PixelMeCore

/// A white display frame with one dark rectangle (points), drawn at the display's scale.
private func frame(_ display: DisplayInfo, _ rect: (x: Int, y: Int, w: Int, h: Int)?,
                   ink: UInt8 = 30, shadow: UInt8? = nil) -> LumaBuffer {
    let s = Int(display.scale)
    let w = Int(display.frame.size.width) * s, h = Int(display.frame.size.height) * s
    var px = [UInt8](repeating: 255, count: w * h)
    func paint(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ v: UInt8) {
        for y in (y0 * s)..<(y1 * s) { for x in (x0 * s)..<(x1 * s) { px[y * w + x] = v } }
    }
    if let rect {
        if let shadow { paint(rect.x - 2, rect.y - 2, rect.x + rect.w + 2, rect.y + rect.h + 2, shadow) }
        paint(rect.x, rect.y, rect.x + rect.w, rect.y + rect.h, ink)
    }
    return LumaBuffer(width: w, height: h, pixels: px, display: display)
}

private let d1 = DisplayInfo(id: 1, frame: LogicalRect(x: 0, y: 0, width: 100, height: 60), scale: 1)
private let d2 = DisplayInfo(id: 2, frame: LogicalRect(x: -100, y: 0, width: 100, height: 60), scale: 2)
private func pt(_ x: Double, _ y: Double) -> LogicalPoint { LogicalPoint(x: x, y: y) }

final class ObjectSnapperTests: XCTestCase {

    func testShrinksLooseBoxToObject() throws {
        let buf = frame(d1, (20, 10, 40, 30))
        let r = try XCTUnwrap(ObjectSnapper.snap(LogicalRect(x: 5, y: 2, width: 80, height: 50), in: buf, tolerance: .medium))
        XCTAssertEqual(r, LogicalRect(x: 20, y: 10, width: 40, height: 30))
    }

    func testRetinaOnSecondaryDisplayAtNegativeOrigin() throws {
        let buf = frame(d2, (20, 10, 40, 30))
        let r = try XCTUnwrap(ObjectSnapper.snap(LogicalRect(x: -95, y: 2, width: 80, height: 50), in: buf, tolerance: .medium))
        XCTAssertEqual(r, LogicalRect(x: -80, y: 10, width: 40, height: 30))
    }

    func testUniformBoxHasNothingToSnapTo() {
        XCTAssertNil(ObjectSnapper.snap(LogicalRect(x: 5, y: 5, width: 30, height: 30), in: frame(d1, nil), tolerance: .medium))
    }

    func testToleranceDecidesWhetherShadowCounts() throws {
        let buf = frame(d1, (20, 10, 40, 30), shadow: 245)
        let box = LogicalRect(x: 5, y: 2, width: 80, height: 50)
        XCTAssertEqual(try XCTUnwrap(ObjectSnapper.snap(box, in: buf, tolerance: .medium)),
                       LogicalRect(x: 20, y: 10, width: 40, height: 30))
        XCTAssertEqual(try XCTUnwrap(ObjectSnapper.snap(box, in: buf, tolerance: .zero)),
                       LogicalRect(x: 18, y: 8, width: 44, height: 34))
    }
}

final class GuideSnapperTests: XCTestCase {

    func testSnapsToNearbyEdge() {
        let buf = frame(d1, (20, 10, 40, 30))
        let edges = EdgeScanner.distances(at: pt(22, 20), in: buf, tolerance: .medium)
        let g = GuideSnapper.snap(axis: .vertical, cursor: pt(22, 20), buffer: buf, edges: edges, areas: [], guides: [])
        XCTAssertEqual(g.position, 20)
        XCTAssertEqual(g.kind, .edge)
    }

    func testSnapsToMidpointBetweenGuides() {
        let guides = [10.0, 50.0].map { MeasureGuide(id: UUID(), displayID: 1, axis: .vertical, position: $0) }
        let g = GuideSnapper.snap(axis: .vertical, cursor: pt(32, 5), buffer: frame(d1, nil), edges: nil, areas: [], guides: guides)
        XCTAssertEqual(g.position, 30)
        XCTAssertEqual(g.kind, .midpoint)
    }

    func testFreeGuideLandsOnPixelGrid() {
        let g = GuideSnapper.snap(axis: .horizontal, cursor: pt(-50, 33.3), buffer: frame(d2, nil), edges: nil, areas: [], guides: [])
        XCTAssertEqual(g.position, 33.5)
        XCTAssertEqual(g.kind, .free)
    }

    func testGapsAreSortedPerDisplayAndAxis() {
        let guides = [
            MeasureGuide(id: UUID(), displayID: 1, axis: .vertical, position: 60),
            MeasureGuide(id: UUID(), displayID: 1, axis: .vertical, position: 10),
            MeasureGuide(id: UUID(), displayID: 1, axis: .horizontal, position: 30),
            MeasureGuide(id: UUID(), displayID: 2, axis: .vertical, position: 40),
        ]
        let gaps = GuideSnapper.gaps(guides, axis: .vertical, displayID: 1)
        XCTAssertEqual(gaps.count, 1)
        XCTAssertEqual(gaps[0].from, 10)
        XCTAssertEqual(gaps[0].to, 60)
    }
}

final class OverlayModelTests: XCTestCase {

    private let buf = frame(d1, (20, 10, 40, 30))
    private var pixels: PixelLookup { { [buf] p in d1.contains(p) ? buf : nil } }

    private func drawArea(_ m: inout OverlayModel, from a: LogicalPoint, to b: LogicalPoint, raw: Bool = false) {
        m.apply(.press(a, raw: raw), pixels: pixels)
        m.apply(.drag(b, raw: raw), pixels: pixels)
        m.apply(.release(b, raw: raw), pixels: pixels)
    }

    func testMovingShowsLiveDistance() {
        var m = OverlayModel()
        m.apply(.move(pt(30, 20)), pixels: pixels)
        XCTAssertEqual(m.distance?.width, 40)
        XCTAssertEqual(m.distance?.height, 30)
    }

    func testDraggingAroundAnObjectSnapsAndSelects() throws {
        var m = OverlayModel()
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))
        let a = try XCTUnwrap(m.areas.first)
        XCTAssertEqual(a.rect, LogicalRect(x: 20, y: 10, width: 40, height: 30))
        XCTAssertTrue(a.snapped)
        XCTAssertEqual(m.selection, a.id)
        XCTAssertNil(m.drag)
    }

    func testRawDragKeepsTheBoxAsDrawn() throws {
        var m = OverlayModel()
        drawArea(&m, from: pt(80, 55), to: pt(8, 3), raw: true)
        let a = try XCTUnwrap(m.areas.first)
        XCTAssertEqual(a.rect, LogicalRect(x: 8, y: 3, width: 72, height: 52))
        XCTAssertFalse(a.snapped)
    }

    func testCopyPrefersTheSelectedArea() {
        var m = OverlayModel()
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))
        m.apply(.move(pt(90, 50)), pixels: pixels)
        XCTAssertEqual(m.apply(.copy, pixels: pixels), [.copy("40 × 30"), .toast("Copied 40 × 30")])
    }

    func testClickSelectsAndDeleteRemoves() {
        var m = OverlayModel()
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))
        m.apply(.press(pt(95, 58), raw: false), pixels: pixels)
        m.apply(.release(pt(95, 58), raw: false), pixels: pixels)
        XCTAssertNil(m.selection, "clicking empty space clears the selection")
        drawArea(&m, from: pt(30, 20), to: pt(31, 21))
        XCTAssertEqual(m.selection, m.areas.first?.id, "a click inside an area selects it")
        m.apply(.delete, pixels: pixels)
        XCTAssertTrue(m.areas.isEmpty)
    }

    func testHoldKeepsTheDistanceLine() throws {
        var m = OverlayModel()
        m.apply(.move(pt(30, 20)), pixels: pixels)
        m.apply(.holdHorizontal, pixels: pixels)
        m.apply(.holdVertical, pixels: pixels)
        XCTAssertEqual(m.held.count, 2)
        let h = try XCTUnwrap(m.held.first)
        XCTAssertEqual(h.start, pt(20, 20))
        XCTAssertEqual(h.end, pt(60, 20))
        XCTAssertEqual(m.held[1].start, pt(30, 10))
        XCTAssertEqual(m.held[1].length, 30)
    }

    func testGuideToolPlacesSnappedGuides() throws {
        var m = OverlayModel()
        m.apply(.guideTool, pixels: pixels)
        m.apply(.move(pt(22, 20)), pixels: pixels)
        XCTAssertNil(m.distance)
        XCTAssertEqual(m.guidePreview?.position, 20)
        m.apply(.press(pt(22, 20), raw: false), pixels: pixels)
        m.apply(.toggleGuideAxis, pixels: pixels)
        m.apply(.press(pt(22, 12), raw: false), pixels: pixels)
        XCTAssertEqual(m.guides.map(\.axis), [.vertical, .horizontal])
        XCTAssertEqual(m.guides.map(\.position), [20, 10])
    }

    func testEscapeBacksOutOneLayerAtATime() {
        var m = OverlayModel()
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))
        m.apply(.guideTool, pixels: pixels)
        m.apply(.press(pt(5, 5), raw: false), pixels: pixels) // places a guide, selects it
        m.mode = .guide(.vertical)
        XCTAssertEqual(m.apply(.escape, pixels: pixels), [], "leaves the guide tool")
        XCTAssertEqual(m.mode, .measure)
        XCTAssertEqual(m.apply(.escape, pixels: pixels), [], "clears the selection")
        XCTAssertNil(m.selection)
        XCTAssertEqual(m.apply(.escape, pixels: pixels), [.close])
        XCTAssertFalse(m.isEmpty, "Esc never deletes what was measured")
    }

    func testEscapeCancelsADragFirst() {
        var m = OverlayModel()
        m.apply(.press(pt(8, 3), raw: false), pixels: pixels)
        m.apply(.drag(pt(50, 50), raw: false), pixels: pixels)
        XCTAssertEqual(m.apply(.escape, pixels: pixels), [])
        XCTAssertNil(m.drag)
        XCTAssertTrue(m.areas.isEmpty)
    }

    func testClearAllEmptiesEverything() {
        var m = OverlayModel()
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))
        m.apply(.move(pt(30, 20)), pixels: pixels)
        m.apply(.holdHorizontal, pixels: pixels)
        XCTAssertEqual(m.apply(.clearAll, pixels: pixels), [.toast("Cleared")])
        XCTAssertTrue(m.isEmpty)
        XCTAssertEqual(m.apply(.clearAll, pixels: pixels), [], "nothing to clear, no toast")
    }

    func testToleranceStepsAndStopsAtTheEnds() {
        var m = OverlayModel(tolerance: .high)
        XCTAssertEqual(m.apply(.toleranceUp, pixels: pixels), [.toast("Tolerance: high")])
        XCTAssertEqual(m.apply(.toleranceDown, pixels: pixels), [.toleranceChanged(.medium), .toast("Tolerance: medium")])
    }

    func testFormatting() {
        XCTAssertEqual(MeasureFormat.points(128), "128")
        XCTAssertEqual(MeasureFormat.points(128.5), "128.5")
        XCTAssertEqual(MeasureFormat.points(127.96), "128")
        XCTAssertEqual(MeasureFormat.points(0.25), "0.3")
    }
}
