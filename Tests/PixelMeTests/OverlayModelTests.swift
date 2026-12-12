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

    /// A card like a music-app tile: light top, darker bottom, and a wide soft
    /// shadow (fades over 24 pt, offset 8 pt down) on a white page. The shadow
    /// differs from the page by more than the tolerance near the card, but it
    /// changes gradually; only the card has a sharp edge.
    private func softShadowCard(_ display: DisplayInfo, card: (x: Int, y: Int, w: Int, h: Int)) -> LumaBuffer {
        let s = Int(display.scale)
        let w = Int(display.frame.size.width) * s, h = Int(display.frame.size.height) * s
        var px = [UInt8](repeating: 255, count: w * h)
        let cx0 = Double(card.x * s), cy0 = Double((card.y + 8) * s)          // shadow offset down
        let cx1 = Double((card.x + card.w) * s), cy1 = Double((card.y + card.h + 8) * s)
        let reach = Double(24 * s)
        for y in 0..<h {
            for x in 0..<w {
                let dx = max(cx0 - Double(x), 0, Double(x) - cx1), dy = max(cy0 - Double(y), 0, Double(y) - cy1)
                let d = (dx * dx + dy * dy).squareRoot()
                if d < reach { px[y * w + x] = UInt8(255 - 30 * (1 - d / reach)) }   // 225 at the card, 255 at 24 pt
            }
        }
        for y in (card.y * s)..<((card.y + card.h) * s) {
            for x in (card.x * s)..<((card.x + card.w) * s) {
                px[y * w + x] = y < (card.y + card.h / 2) * s ? 214 : 150          // light top, darker bottom
            }
        }
        return LumaBuffer(width: w, height: h, pixels: px, display: display)
    }

    func testSoftShadowIsNotPartOfTheObject() throws {
        let display = DisplayInfo(id: 3, frame: LogicalRect(x: 0, y: 0, width: 200, height: 160), scale: 2)
        let buf = softShadowCard(display, card: (40, 30, 100, 80))
        for tolerance in [Tolerance.low, .medium, .high] {
            let r = try XCTUnwrap(ObjectSnapper.snap(LogicalRect(x: 20, y: 12, width: 140, height: 126), in: buf, tolerance: tolerance))
            XCTAssertEqual(r, LogicalRect(x: 40, y: 30, width: 100, height: 80), "tolerance \(tolerance)")
        }
    }

    /// A crisp 2 pt ring 10 levels off white: a faint border. Low tolerance keeps
    /// it as part of the object; high tolerance looks past it.
    func testToleranceDecidesWhetherAFaintBorderCounts() throws {
        let buf = frame(d1, (20, 10, 40, 30), shadow: 245)
        let box = LogicalRect(x: 5, y: 2, width: 80, height: 50)
        XCTAssertEqual(try XCTUnwrap(ObjectSnapper.snap(box, in: buf, tolerance: .high)),
                       LogicalRect(x: 20, y: 10, width: 40, height: 30))
        XCTAssertEqual(try XCTUnwrap(ObjectSnapper.snap(box, in: buf, tolerance: .low)),
                       LogicalRect(x: 18, y: 8, width: 44, height: 34))
    }

    func testSoftBlobWithoutEdgesFallsBackToDifference() throws {
        let display = DisplayInfo(id: 4, frame: LogicalRect(x: 0, y: 0, width: 60, height: 60), scale: 1)
        var px = [UInt8](repeating: 255, count: 60 * 60)
        for y in 0..<60 { for x in 0..<60 {
            let d = (Double((x - 30) * (x - 30) + (y - 30) * (y - 30))).squareRoot()
            if d < 20 { px[y * 60 + x] = UInt8(255 - 3 * (20 - d)) }     // 3 levels per pixel: no sharp edge
        } }
        let buf = LumaBuffer(width: 60, height: 60, pixels: px, display: display)
        let r = try XCTUnwrap(ObjectSnapper.snap(LogicalRect(x: 2, y: 2, width: 56, height: 56), in: buf, tolerance: .medium))
        XCTAssertLessThan(r.size.width, 40)
        XCTAssertGreaterThan(r.size.width, 20)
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
        XCTAssertEqual(m.apply(.copy, pixels: pixels), [.copy("40 × 30"), .toast("Copied 40 × 30 pt")])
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
        var m = OverlayModel(tolerance: .patterns)
        XCTAssertEqual(m.apply(.toleranceUp, pixels: pixels), [.toast("Tolerance: ignore patterns")])
        XCTAssertEqual(m.apply(.toleranceDown, pixels: pixels), [.toleranceChanged(.high), .toast("Tolerance: high")])
    }

    func testDraggingAGuideMovesItAndSnaps() throws {
        var m = OverlayModel()
        m.apply(.guideTool, pixels: pixels)
        m.apply(.press(pt(85, 5), raw: false), pixels: pixels)          // free guide at x 85
        m.apply(.guideTool, pixels: pixels)                             // back to measuring
        m.apply(.press(pt(86, 20), raw: false), pixels: pixels)         // grab it
        XCTAssertNotNil(m.guideDrag)
        m.apply(.drag(pt(63, 20), raw: false), pixels: pixels)          // near the rectangle's right edge
        XCTAssertEqual(m.guidePreview?.kind, .edge, "the loupe follows the drag")
        m.apply(.release(pt(63, 20), raw: false), pixels: pixels)
        XCTAssertEqual(m.guides.map(\.position), [60])
        XCTAssertNil(m.guideDrag)
        XCTAssertTrue(m.areas.isEmpty, "moving a guide doesn't draw an area")
    }

    func testWithTheGuideToolOnAJustPlacedGuideCanBeDraggedAndHoveredAgain() throws {
        var m = OverlayModel()
        m.apply(.guideTool, pixels: pixels)
        m.apply(.move(pt(85, 5)), pixels: pixels)
        m.apply(.press(pt(85, 5), raw: false), pixels: pixels)          // place
        m.apply(.release(pt(85, 5), raw: false), pixels: pixels)
        let id = try XCTUnwrap(m.guides.first?.id)
        m.apply(.move(pt(86, 20)), pixels: pixels)
        XCTAssertEqual(m.hover, id, "hovering the new guide")
        m.apply(.press(pt(86, 20), raw: false), pixels: pixels)         // grab
        m.apply(.drag(pt(75, 20), raw: false), pixels: pixels)
        m.apply(.drag(pt(63, 20), raw: false), pixels: pixels)
        m.apply(.release(pt(63, 20), raw: false), pixels: pixels)
        XCTAssertEqual(m.guides.map(\.position), [60], "moved and snapped to the edge")
        XCTAssertEqual(m.guides.count, 1, "no second guide placed")
        m.apply(.move(pt(70, 20)), pixels: pixels)
        m.apply(.move(pt(61, 20)), pixels: pixels)
        XCTAssertEqual(m.hover, id, "hover works again after the move")
    }

    func testWithTheGuideToolAPreviewLandingOnAGuideGrabsItInsteadOfStackingACopy() throws {
        var m = OverlayModel()
        m.apply(.guideTool, pixels: pixels)
        m.apply(.move(pt(62, 20)), pixels: pixels)
        m.apply(.press(pt(62, 20), raw: false), pixels: pixels)          // snaps to the edge at 60
        m.apply(.release(pt(62, 20), raw: false), pixels: pixels)
        let id = try XCTUnwrap(m.guides.first?.id)
        XCTAssertEqual(m.guides.first?.position, 60)
        m.apply(.move(pt(64.5, 20)), pixels: pixels)                     // 4.5 pt away: the preview would snap onto it
        XCTAssertEqual(m.hover, id, "shown as grabbable, not as a new guide on top of it")
        XCTAssertNil(m.guidePreview)
        m.apply(.press(pt(64.5, 20), raw: false), pixels: pixels)
        XCTAssertEqual(m.guideDrag?.id, id, "the press grabs it")
        m.apply(.drag(pt(85, 20), raw: false), pixels: pixels)
        m.apply(.release(pt(85, 20), raw: false), pixels: pixels)
        XCTAssertEqual(m.guides.count, 1, "no copy stacked on the first guide")
        XCTAssertNotEqual(m.guides.first?.position, 60, "it moved")
    }

    func testPlacingAGuideNextToACrossingOneDoesNotGrabIt() {
        var m = OverlayModel()
        m.apply(.guideTool, pixels: pixels)
        m.apply(.press(pt(50, 5), raw: false), pixels: pixels)          // vertical at 50
        m.apply(.press(pt(51, 5), raw: false), pixels: pixels)          // same direction, on it: grabs
        XCTAssertNotNil(m.guideDrag)
        m.apply(.release(pt(51, 5), raw: false), pixels: pixels)
        m.apply(.toggleGuideAxis, pixels: pixels)
        m.apply(.press(pt(51, 50), raw: false), pixels: pixels)         // horizontal, near the vertical: places
        XCTAssertNil(m.guideDrag)
        XCTAssertEqual(m.guides.map(\.axis), [.vertical, .horizontal])
    }

    func testEscapeDuringAGuideDragPutsItBack() {
        var m = OverlayModel()
        m.apply(.guideTool, pixels: pixels)
        m.apply(.press(pt(85, 5), raw: false), pixels: pixels)
        m.apply(.press(pt(85, 20), raw: false), pixels: pixels)
        m.apply(.drag(pt(40, 20), raw: false), pixels: pixels)
        XCTAssertEqual(m.apply(.escape, pixels: pixels), [])
        XCTAssertEqual(m.guides.map(\.position), [85])
    }

    func testArrowKeysNudgeTheSelection() {
        var m = OverlayModel()
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))
        m.apply(.nudge(dx: 1, dy: -10), pixels: pixels)
        XCTAssertEqual(m.areas.first?.rect.origin, pt(21, 0))
        m.apply(.guideTool, pixels: pixels)
        m.apply(.press(pt(85, 5), raw: false), pixels: pixels)
        m.apply(.nudge(dx: -10, dy: 0), pixels: pixels)
        m.apply(.nudge(dx: 0, dy: 1), pixels: pixels)                   // vertical guide ignores up/down
        XCTAssertEqual(m.guides.first?.position, 75)
    }

    func testScreenshotNeedsASelectedArea() {
        var m = OverlayModel()
        XCTAssertEqual(m.apply(.screenshot(save: false), pixels: pixels), [.toast("Select an area first")])
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))
        let id = m.areas[0].id
        XCTAssertEqual(m.apply(.screenshot(save: true), pixels: pixels), [.screenshot(areaID: id, save: true)])
    }

    func testCrosshairFollowsShiftAndSnapsEachLine() throws {
        var m = OverlayModel()
        m.apply(.move(pt(63, 25)), pixels: pixels)                      // 3 pt right of the rectangle's right edge
        m.apply(.shift(true), pixels: pixels)
        let c = try XCTUnwrap(m.crosshairAt)
        XCTAssertEqual(c.x.position, 60)
        XCTAssertEqual(c.x.kind, .edge)
        XCTAssertEqual(c.y.position, 25, "no edge near y 25: that line stays on the pointer")
        XCTAssertEqual(c.y.kind, .free)
        XCTAssertTrue(c.snapped)
        m.apply(.shift(false), pixels: pixels)
        XCTAssertNil(m.crosshairAt)
    }

    func testHoverShowsWhichGuideAClickWouldGrab() {
        var m = OverlayModel()
        m.apply(.guideTool, pixels: pixels)
        m.apply(.press(pt(85, 5), raw: false), pixels: pixels)          // vertical guide at 85
        let id = m.guides[0].id
        m.apply(.move(pt(87, 30)), pixels: pixels)
        XCTAssertEqual(m.hover, id)
        XCTAssertNil(m.guidePreview, "over a grabbable guide, no new-guide preview")
        m.apply(.toggleGuideAxis, pixels: pixels)
        m.apply(.move(pt(87, 30)), pixels: pixels)
        XCTAssertNil(m.hover, "placing horizontal guides: a vertical one isn't grabbable")
        m.apply(.guideTool, pixels: pixels)
        m.apply(.move(pt(83, 30)), pixels: pixels)
        XCTAssertEqual(m.hover, id, "measuring: any guide is grabbable")
        m.apply(.move(pt(70, 30)), pixels: pixels)
        XCTAssertNil(m.hover)
    }

    func testDragInsideTheSelectedAreaMovesIt() {
        var m = OverlayModel()
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))                    // snaps to (20,10,40,30), selected
        m.apply(.move(pt(40, 25)), pixels: pixels)
        XCTAssertEqual(m.hoverArea, .move)
        m.apply(.press(pt(40, 25), raw: false), pixels: pixels)
        m.apply(.drag(pt(45, 28), raw: false), pixels: pixels)
        m.apply(.release(pt(45, 28), raw: false), pixels: pixels)
        XCTAssertEqual(m.areas.count, 1, "moving doesn't draw a new area")
        XCTAssertEqual(m.areas[0].rect, LogicalRect(x: 25, y: 13, width: 40, height: 30))
    }

    func testHandleResizesAndShiftKeepsRatio() {
        var m = OverlayModel()
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))                    // (20,10,40,30)
        m.apply(.move(pt(61, 41)), pixels: pixels)
        XCTAssertEqual(m.hoverArea, .resize(.bottomRight))
        m.apply(.press(pt(61, 41), raw: false), pixels: pixels)         // 1 pt off the corner
        m.apply(.drag(pt(81, 46), raw: false), pixels: pixels)
        XCTAssertEqual(m.areas[0].rect, LogicalRect(x: 20, y: 10, width: 60, height: 35), "the grab offset is kept")
        XCTAssertFalse(m.areas[0].snapped)
        m.apply(.shift(true), pixels: pixels)
        XCTAssertFalse(m.crosshair, "⇧ while resizing locks the ratio, no crosshair")
        XCTAssertEqual(m.areas[0].rect.size.width / m.areas[0].rect.size.height, 4.0 / 3.0, accuracy: 1e-9)
        m.apply(.release(pt(81, 46), raw: false), pixels: pixels)
        m.apply(.shift(false), pixels: pixels)
        XCTAssertNil(m.areaEdit)
    }

    func testEscapeDuringAnAreaEditPutsItBack() {
        var m = OverlayModel()
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))
        m.apply(.press(pt(40, 25), raw: false), pixels: pixels)
        m.apply(.drag(pt(70, 50), raw: false), pixels: pixels)
        XCTAssertEqual(m.apply(.escape, pixels: pixels), [])
        XCTAssertEqual(m.areas[0].rect, LogicalRect(x: 20, y: 10, width: 40, height: 30))
        XCTAssertTrue(m.areas[0].snapped)
    }

    func testSpaceWhileDrawingMovesTheBox() throws {
        var m = OverlayModel()
        m.apply(.press(pt(2, 2), raw: true), pixels: pixels)
        m.apply(.drag(pt(12, 12), raw: true), pixels: pixels)            // 10 × 10 so far
        m.apply(.space(true), pixels: pixels)
        m.apply(.drag(pt(32, 17), raw: true), pixels: pixels)            // whole box moves by (20, 5)
        m.apply(.space(false), pixels: pixels)
        m.apply(.drag(pt(37, 17), raw: true), pixels: pixels)            // grows again
        m.apply(.release(pt(37, 17), raw: true), pixels: pixels)
        XCTAssertEqual(try XCTUnwrap(m.areas.first).rect, LogicalRect(x: 22, y: 7, width: 15, height: 10))
    }

    func testPressOutsideTheSelectedAreaStillDrawsANewOne() {
        var m = OverlayModel()
        drawArea(&m, from: pt(8, 3), to: pt(80, 55))
        drawArea(&m, from: pt(70, 45), to: pt(95, 58))
        XCTAssertEqual(m.areas.count, 2)
    }

    func testDistanceStopsAtGuidesAndAreaSides() {
        var m = OverlayModel()
        m.apply(.guideTool, pixels: pixels)
        m.apply(.press(pt(50, 5), raw: false), pixels: pixels)          // vertical guide at 50, inside the rectangle
        m.apply(.guideTool, pixels: pixels)
        m.apply(.move(pt(30, 20)), pixels: pixels)
        XCTAssertEqual(m.distance?.left, 20, "pixel edge")
        XCTAssertEqual(m.distance?.right, 50, "the guide, before the pixel edge at 60")
        m.apply(.escape, pixels: pixels)                                 // drop the guide's selection
        drawArea(&m, from: pt(65, 45), to: pt(75, 55), raw: true)
        m.apply(.escape, pixels: pixels)
        m.apply(.move(pt(85, 50)), pixels: pixels)
        XCTAssertEqual(m.distance?.left, 75, "the area's right side")
        XCTAssertEqual(m.distance?.hitLeft, true)
    }

    func testFormatting() {
        XCTAssertEqual(MeasureFormat.points(128), "128")
        XCTAssertEqual(MeasureFormat.points(128.5), "128.5")
        XCTAssertEqual(MeasureFormat.points(127.96), "128")
        XCTAssertEqual(MeasureFormat.points(0.25), "0.3")
    }
}
