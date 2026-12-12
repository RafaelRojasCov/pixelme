import XCTest
#if canImport(ImageIO)
import ImageIO
#endif
@testable import PixelMeCore

/// A chat-style screen: a beige wallpaper covered in thin doodle strokes, a white
/// strip on the left (with a dark hairline where it starts), and a green bubble on
/// the right whose brightness matches the wallpaper.
private struct Scene {
    static let wall: (UInt8, UInt8, UInt8) = (245, 242, 236)
    static let stroke: (UInt8, UInt8, UInt8) = (227, 222, 210)
    static let white: (UInt8, UInt8, UInt8) = (255, 255, 255)
    static let hairline: (UInt8, UInt8, UInt8) = (232, 232, 232)
    static let bubble: (UInt8, UInt8, UInt8) = (217, 253, 213)
    static let bubbleBorder: (UInt8, UInt8, UInt8) = (228, 230, 226)

    let display = DisplayInfo(id: 1, frame: LogicalRect(x: 0, y: 0, width: 200, height: 60), scale: 1)
    var rgba: [UInt8]
    let w = 200, h = 60

    init() {
        rgba = [UInt8](repeating: 0, count: w * h * 4)
        fill(0, 0, w, h, Scene.wall)
        fill(0, 0, 20, h, Scene.white)
        fill(20, 0, 21, h, Scene.hairline)
        fill(40, 0, 42, h, Scene.stroke)          // vertical doodle strokes
        fill(70, 0, 72, h, Scene.stroke)
        fill(90, 30, 125, 32, Scene.stroke)       // a stroke lying along row 30
        fill(0, 10, w, 12, Scene.stroke)          // a stroke across the whole width
        for x in stride(from: 130, to: 160, by: 6) { fill(x, 20, x + 2, 50, Scene.stroke) } // a grid
        fill(130, 20, 160, 22, Scene.stroke)
        fill(170, 0, 171, h, Scene.bubbleBorder)
        fill(171, 0, w, h, Scene.bubble)
    }

    mutating func fill(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: (UInt8, UInt8, UInt8)) {
        for y in y0..<y1 { for x in x0..<x1 {
            let i = (y * w + x) * 4
            rgba[i] = c.0; rgba[i + 1] = c.1; rgba[i + 2] = c.2; rgba[i + 3] = 255
        } }
    }

    func buffer(withColour: Bool) -> LumaBuffer {
        var luma = [UInt8](repeating: 0, count: w * h)
        for i in 0..<(w * h) {
            let r = Double(rgba[i * 4]), g = Double(rgba[i * 4 + 1]), b = Double(rgba[i * 4 + 2])
            luma[i] = UInt8((0.2126 * r + 0.7152 * g + 0.0722 * b).rounded())
        }
        var b = LumaBuffer(width: w, height: h, pixels: luma, display: display)
        if withColour { b.colors = ColorPlane(width: w, height: h, rgba: rgba) }
        return b
    }
}

final class PatternScannerTests: XCTestCase {

    func testTheBubbleIsInvisibleToBrightness() {
        // Why a colour level is needed: wallpaper and bubble have the same grey.
        let b = Scene().buffer(withColour: false)
        XCTAssertLessThanOrEqual(abs(Int(b[100, 40]) - Int(b[180, 40])), 2)
    }

    func testIgnoresDoodlesAndStopsAtTheWhiteStripAndTheBubble() throws {
        let b = Scene().buffer(withColour: true)
        let r = try XCTUnwrap(EdgeScanner.distances(at: LogicalPoint(x: 60, y: 30), in: b, tolerance: .patterns))
        XCTAssertEqual(r.left, 21, "where the white strip (with its hairline) starts")
        XCTAssertEqual(r.right, 170, "where the bubble starts, past the stroke lying along the row and the grid")
        XCTAssertTrue(r.hitLeft && r.hitRight)
        XCTAssertEqual(r.top, 0, "the stroke across the width is a line, not an area")
        XCTAssertFalse(r.hitTop)
    }

    func testStartingOnAStrokeStillMeasuresTheWallpaper() throws {
        let b = Scene().buffer(withColour: true)
        let r = try XCTUnwrap(EdgeScanner.distances(at: LogicalPoint(x: 40.5, y: 40), in: b, tolerance: .patterns))
        XCTAssertEqual(r.left, 21)
        XCTAssertEqual(r.right, 170)
    }

    func testWithoutColourItStillSkipsTheDoodles() throws {
        let b = Scene().buffer(withColour: false)
        let r = try XCTUnwrap(EdgeScanner.distances(at: LogicalPoint(x: 60, y: 30), in: b, tolerance: .patterns))
        XCTAssertEqual(r.left, 20, "in grey the hairline is within the background's range: the white itself")
    }

    func testLevels() {
        XCTAssertEqual(Tolerance.high.raised, .patterns)
        XCTAssertEqual(Tolerance.patterns.raised, .patterns)
        XCTAssertEqual(Tolerance.patterns.lowered, .high)
    }

    /// Manual check against a real screenshot: PIXELME_SAMPLE=/path.png PIXELME_SAMPLE_AT=x,y swift test
    func testSampleImageIfGiven() throws {
        #if canImport(ImageIO)
        let env = ProcessInfo.processInfo.environment
        guard let path = env["PIXELME_SAMPLE"], let at = env["PIXELME_SAMPLE_AT"] else { throw XCTSkip("no sample") }
        let xy = at.split(separator: ",").compactMap { Double($0) }
        let src = try XCTUnwrap(CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil))
        let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
        let w = img.width, h = img.height
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        rgba.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var luma = [UInt8](repeating: 0, count: w * h)
        for i in 0..<(w * h) {
            luma[i] = UInt8((0.2126 * Double(rgba[i * 4]) + 0.7152 * Double(rgba[i * 4 + 1]) + 0.0722 * Double(rgba[i * 4 + 2])).rounded())
        }
        let d = DisplayInfo(id: 9, frame: LogicalRect(x: 0, y: 0, width: Double(w), height: Double(h)), scale: 1)
        var b = LumaBuffer(width: w, height: h, pixels: luma, display: d)
        b.colors = ColorPlane(width: w, height: h, rgba: rgba)
        for t in Tolerance.allCases {
            let r = try XCTUnwrap(EdgeScanner.distances(at: LogicalPoint(x: xy[0], y: xy[1]), in: b, tolerance: t))
            print("SAMPLE \(t.label): left \(r.left) right \(r.right) top \(r.top) bottom \(r.bottom) width \(r.width)")
        }
        #else
        throw XCTSkip("no ImageIO")
        #endif
    }
}
