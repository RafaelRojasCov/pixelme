#if canImport(AppKit)
import XCTest
import CoreGraphics
@testable import PixelMeCore
import PixelMeUI

/// The loupe must show, at its centre, the pixel it was asked to focus on.
final class LoupeTests: XCTestCase {

    /// A white 2x image (40 × 30 px = 20 × 15 pt) with one red pixel.
    private func image(red px: (Int, Int)) -> CGImage {
        let w = 40, h = 30
        var bytes = [UInt8](repeating: 255, count: w * h * 4)
        let i = (px.1 * w + px.0) * 4          // row 0 is the top row
        bytes[i] = 255; bytes[i + 1] = 0; bytes[i + 2] = 0
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    /// Draws the loupe in a flipped (top-left) context like the overlay's, returns the colour at the loupe's centre.
    private func centreColour(image: CGImage, focus: CGPoint) -> (r: UInt8, g: UInt8, b: UInt8) {
        let size = 200.0
        let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: size)
        ctx.scaleBy(x: 1, y: -1)
        var style = OverlayStyle()
        style.scale = 1
        let rect = CGRect(x: 20, y: 20, width: DesignTokens.Metrics.loupeSize, height: DesignTokens.Metrics.loupeSize)
        drawLoupe(in: ctx, image: image, imageScale: 2, focus: focus, rect: rect, lines: [], snapped: false, style: style)
        let data = ctx.data!.bindMemory(to: UInt8.self, capacity: ctx.bytesPerRow * ctx.height)
        // Bitmap row 0 is the top (flipped context), so the centre is at (midX, midY) directly.
        let i = Int(rect.midY) * ctx.bytesPerRow + Int(rect.midX) * 4
        return (data[i], data[i + 1], data[i + 2])
    }

    func testCentreShowsTheFocusedPixel() {
        // Pixel (11, 7) at 2x covers points x 5.5..6, y 3.5..4.
        let c = centreColour(image: image(red: (11, 7)), focus: CGPoint(x: 5.75, y: 3.75))
        XCTAssertEqual(c.r, 255)
        XCTAssertEqual(c.g, 0, "the red pixel is in the middle of the loupe")
    }
}
#endif
