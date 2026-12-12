/// PixelMe design gallery: renders every overlay primitive in its main states on
/// light, dark and busy backgrounds, and writes one PNG. This is the design
/// system check; see replica/design/components.md.
///
///     swift run PixelMeGallery replica/design/gallery.png

#if canImport(AppKit)
import AppKit
import CoreGraphics
import ImageIO
import PixelMeCore
import PixelMeUI

let scale = 2.0
let panelW = 440.0, panelH = 600.0, gap = 24.0, header = 56.0
let width = gap + 3 * (panelW + gap)
let height = header + panelH + gap

guard let ctx = CGContext(data: nil, width: Int(width * scale), height: Int(height * scale),
                          bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("could not create bitmap context")
}
// Top-left origin in points.
ctx.translateBy(x: 0, y: height * scale)
ctx.scaleBy(x: scale, y: -scale)

var style = OverlayStyle()
style.scale = scale

// MARK: helpers

func fill(_ r: CGRect, _ c: RGBA, radius: Double = 0) {
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.setFillColor(c.cgColor)
    ctx.fillPath()
}

func text(_ s: String, at p: CGPoint, size: Double, weight: NSFont.Weight, color: RGBA) {
    let font = NSFont.systemFont(ofSize: size, weight: weight)
    let attr = NSAttributedString(string: s, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor,
    ])
    let line = CTLineCreateWithAttributedString(attr)
    ctx.saveGState()
    ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    ctx.textPosition = CGPoint(x: p.x, y: p.y + size)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

/// Average WCAG luminance of what is already drawn under `r` (points).
func luminance(under r: CGRect) -> Double {
    guard let data = ctx.data else { return 1 }
    let bpr = ctx.bytesPerRow
    let px = data.bindMemory(to: UInt8.self, capacity: bpr * ctx.height)
    let x0 = max(0, Int(r.minX * scale)), x1 = min(ctx.width - 1, Int(r.maxX * scale))
    let y0 = max(0, Int(r.minY * scale)), y1 = min(ctx.height - 1, Int(r.maxY * scale))
    var sum = 0.0, n = 0.0
    var y = y0
    while y <= y1 {
        var x = x0
        while x <= x1 {
            let i = y * bpr + x * 4
            sum += AutoContrast.relativeLuminance(RGBA(r: Double(px[i]) / 255, g: Double(px[i + 1]) / 255,
                                                       b: Double(px[i + 2]) / 255))
            n += 1
            x += 2
        }
        y += 2
    }
    return n > 0 ? sum / n : 1
}

func autoLabel(_ runs: [LabelRun], centeredAt c: CGPoint, selected: Bool = false) {
    let s = labelSize(runs: runs)
    let r = CGRect(x: c.x - s.width / 2, y: c.y - s.height / 2, width: s.width, height: s.height)
    let appearance = AutoContrast.appearance(forBackgroundLuminance: luminance(under: r))
    drawLabel(in: ctx, runs: runs, centeredAt: c, appearance: appearance, style: style, selected: selected)
}

func autoCursorLabel(_ runs: [LabelRun], cursor: CGPoint, bounds: CGRect) {
    let s = labelSize(runs: runs)
    let probe = CGRect(x: cursor.x + 12, y: cursor.y + 12, width: s.width, height: s.height)
    let appearance = AutoContrast.appearance(forBackgroundLuminance: luminance(under: probe))
    drawCursorLabel(in: ctx, runs: runs, cursor: cursor, bounds: bounds, appearance: appearance, style: style)
}

// MARK: backgrounds

struct Mock { var bg: RGBA; var card: RGBA; var ink: RGBA; var muted: RGBA; var button: RGBA }
let lightMock = Mock(bg: DesignTokens.Palette.surface, card: DesignTokens.Palette.bg,
                     ink: DesignTokens.Palette.text, muted: DesignTokens.Palette.border,
                     button: DesignTokens.Palette.accent)
let darkMock = Mock(bg: DesignTokens.Dark.bg, card: DesignTokens.Dark.surface,
                    ink: DesignTokens.Dark.text, muted: DesignTokens.Dark.border,
                    button: DesignTokens.Dark.accent)

func drawBusy(_ p: CGRect) {
    ctx.saveGState()
    ctx.clip(to: p)
    let colors = [RGBA(hex: 0x0F2027), RGBA(hex: 0x2C5364), RGBA(hex: 0xF7B267), RGBA(hex: 0xF25F5C)]
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                       colors: colors.map(\.cgColor) as CFArray, locations: [0, 0.35, 0.7, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: p.minX, y: p.minY), end: CGPoint(x: p.maxX, y: p.maxY), options: [])
    var seed: UInt64 = 42
    func rnd() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 33) / Double(1 << 31) }
    for _ in 0..<40 { // photo-like blobs
        let c = RGBA(r: rnd(), g: rnd(), b: rnd(), a: 0.35)
        let r = 10 + rnd() * 50
        let x = p.minX + rnd() * p.width, y = p.minY + rnd() * p.height
        ctx.setFillColor(c.cgColor)
        ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
    for i in stride(from: 0.0, to: p.width, by: 9) { // fine stripes, the worst case for edges
        ctx.setFillColor(RGBA(hex: 0xFFFFFF, alpha: 0.08).cgColor)
        ctx.fill(CGRect(x: p.minX + i, y: p.minY, width: 3, height: p.height))
    }
    ctx.restoreGState()
}

/// Draws the mock app content of one panel and returns the rects the overlay will measure.
func drawMock(_ m: Mock?, in p: CGRect) -> (card: CGRect, button: CGRect, chip: CGRect) {
    let card = CGRect(x: p.minX + 32, y: p.minY + 48, width: 248, height: 150)
    let button = CGRect(x: card.minX + 20, y: card.maxY - 52, width: 112, height: 32)
    let chip = CGRect(x: p.minX + 300, y: p.minY + 88, width: 96, height: 64)
    if let m {
        fill(p, m.bg)
        fill(card, m.card, radius: 10)
        text("Monthly report", at: CGPoint(x: card.minX + 20, y: card.minY + 18), size: 15, weight: .semibold, color: m.ink)
        fill(CGRect(x: card.minX + 20, y: card.minY + 48, width: 180, height: 8), m.muted, radius: 4)
        fill(CGRect(x: card.minX + 20, y: card.minY + 64, width: 140, height: 8), m.muted, radius: 4)
        fill(button, m.button, radius: 6)
        fill(chip, m.card, radius: 10)
        fill(CGRect(x: p.minX + 32, y: p.minY + 240, width: 376, height: 120), m.card, radius: 10)
        for i in 0..<3 {
            fill(CGRect(x: p.minX + 52, y: p.minY + 262 + Double(i) * 28, width: 260 - Double(i) * 50, height: 10), m.muted, radius: 5)
        }
    } else {
        drawBusy(p)
        fill(card, RGBA(hex: 0xFFFFFF, alpha: 0.85), radius: 10)
        fill(button, RGBA(hex: 0x1C1D21), radius: 6)
        fill(chip, RGBA(hex: 0x000000, alpha: 0.4), radius: 10)
    }
    return (card, button, chip)
}

// MARK: one panel = every primitive

@discardableResult
func drawPanel(_ title: String, mock: Mock?, origin: CGPoint) -> (panel: CGRect, button: CGRect) {
    let p = CGRect(x: origin.x, y: origin.y, width: panelW, height: panelH)
    text(title, at: CGPoint(x: p.minX, y: p.minY - 30), size: 13, weight: .semibold, color: DesignTokens.Palette.text)
    let (card, button, chip) = drawMock(mock, in: p)
    ctx.saveGState()
    ctx.clip(to: p)

    // S02 distance: cursor inside the card, lines to its edges, held-style caps.
    let cursor = CGPoint(x: card.minX + 168, y: card.minY + 80)
    drawMeasuringLine(in: ctx, from: CGPoint(x: card.minX, y: cursor.y), to: CGPoint(x: card.maxX, y: cursor.y), style: style)
    drawMeasuringLine(in: ctx, from: CGPoint(x: cursor.x, y: card.minY), to: CGPoint(x: cursor.x, y: card.maxY),
                      style: style, snappedEnd: true)

    // S03 area, selected, with size indicators and a ratio label.
    let area = button.insetBy(dx: -0.0, dy: 0)
    drawArea(in: ctx, rect: area, state: .selected, style: style)
    drawSizeIndicators(in: ctx, rect: area, style: style)
    autoLabel(sizeRuns(width: area.width, height: area.height, ratio: "7:2"),
              centeredAt: CGPoint(x: area.midX, y: area.maxY + 16), selected: true)

    // S03 raw (no snap) area + S06 screenshot region with 8 pt padding.
    drawArea(in: ctx, rect: chip, state: .raw, style: style)
    drawScreenshotRegion(in: ctx, rect: chip, padding: 8, style: style)
    autoLabel(sizeRuns(width: chip.width, height: chip.height, unit: UnitDisplay(showSuffix: false)),
              centeredAt: CGPoint(x: chip.midX, y: chip.maxY + 22))

    // Labels go on the top layer, after every line and box (components.md, draw order).
    autoCursorLabel(sizeRuns(width: card.width, height: card.height), cursor: cursor, bounds: p)

    // S04 guides: two horizontal, one vertical, one midpoint, distance badges.
    let g1 = p.minY + 240.0, g2 = p.minY + 360.0
    drawGuide(in: ctx, axis: .horizontal, position: g1, extent: p.minX...p.maxX, state: .placed, style: style)
    drawGuide(in: ctx, axis: .horizontal, position: g2, extent: p.minX...p.maxX, state: .selected, style: style)
    drawGuide(in: ctx, axis: .horizontal, position: (g1 + g2) / 2, extent: p.minX...p.maxX, state: .midpoint, style: style)
    drawGuide(in: ctx, axis: .vertical, position: p.minX + 32, extent: p.minY...p.maxY, state: .placed, style: style)
    let midX = p.maxX - 60
    let badgeLum = luminance(under: CGRect(x: midX - 30, y: (g1 + g2) / 2 - 9, width: 60, height: 18))
    drawGuideDistance(in: ctx, axis: .horizontal, from: g1, to: g2, at: midX,
                      appearance: AutoContrast.appearance(forBackgroundLuminance: badgeLum), style: style)
    drawSnapDot(in: ctx, at: CGPoint(x: p.minX + 32, y: g1), color: style.guide, style: style)

    // S05 crosshair, clipped to the lower strip so it doesn't hide the rest.
    let strip = CGRect(x: p.minX, y: p.minY + 400, width: p.width, height: 110)
    ctx.saveGState()
    ctx.clip(to: strip)
    let ch = CGPoint(x: strip.midX + 40, y: strip.midY)
    drawCrosshair(in: ctx, at: ch, bounds: strip, style: style)
    autoCursorLabel([LabelRun("x 272  y 455", .primary)], cursor: ch, bounds: strip)
    ctx.restoreGState()

    // Toast + frozen chip.
    let toastAt = CGPoint(x: p.midX, y: p.maxY - 40), chipAt = CGPoint(x: p.midX, y: p.minY + 16)
    let toastLum = luminance(under: CGRect(x: toastAt.x - 80, y: toastAt.y - 14, width: 160, height: 28))
    let chipLum = luminance(under: CGRect(x: chipAt.x - 30, y: chipAt.y - 9, width: 60, height: 18))
    drawToast(in: ctx, text: "Copied 248 × 150", centeredAt: toastAt,
              appearance: AutoContrast.appearance(forBackgroundLuminance: toastLum), style: style)
    drawChip(in: ctx, text: "Frozen", centeredAt: chipAt,
             appearance: AutoContrast.appearance(forBackgroundLuminance: chipLum), style: style)
    // Key tips card, bottom right.
    let tips = [HintRow(keys: ["G"], action: "Guides: click to place"),
                HintRow(keys: ["⇧"], action: "Hold for the crosshair"),
                HintRow(keys: ["H", "V"], action: "Pin the horizontal / vertical distance"),
                HintRow(keys: ["´", "+"], action: "Edge precision", detail: "Medium"),
                HintRow(keys: ["?"], action: "Hide these tips")]
    let tipsSize = hintCardSize(rows: tips)
    drawHintCard(in: ctx, rows: tips, origin: CGPoint(x: p.maxX - tipsSize.width - 20, y: p.maxY - tipsSize.height - 70),
                 style: style)
    ctx.restoreGState()
    return (p, button)
}

// MARK: render

fill(CGRect(x: 0, y: 0, width: width, height: height), RGBA(hex: 0xFFFFFF))
text("PixelMe overlay primitives (placeholder palette, replica-design)", at: CGPoint(x: gap, y: 12),
     size: 15, weight: .bold, color: DesignTokens.Palette.text)
let titles = ["On light content", "On dark content", "On busy content"]
let mocks: [Mock?] = [lightMock, darkMock, nil]
var placed: [(panel: CGRect, button: CGRect)] = []
for i in 0..<3 {
    placed.append(drawPanel(titles[i], mock: mocks[i], origin: CGPoint(x: gap + Double(i) * (panelW + gap), y: header + 8)))
}

// S04 loupe while placing a vertical guide on the button's left edge, magnifying
// the rendered gallery itself (as the app magnifies the captured screen).
if let snapshot = ctx.makeImage() {
    for (p, button) in placed {
        let focus = CGPoint(x: button.minX, y: button.midY)
        let cursor = CGPoint(x: button.minX + 3, y: button.midY)
        drawGuide(in: ctx, axis: .vertical, position: button.minX, extent: p.minY...p.maxY, state: .placing, style: style)
        drawSnapDot(in: ctx, at: focus, color: style.guide, style: style)
        let r = loupeRect(cursor: cursor, bounds: p)
        drawLoupe(in: ctx, image: snapshot, imageScale: scale, focus: focus, rect: r,
                  lines: [(.vertical, button.minX)], snapped: true, style: style)
        autoLabel([LabelRun("x ", .muted), LabelRun(format(button.minX - p.minX), .primary), LabelRun(" pt", .muted)],
                  centeredAt: CGPoint(x: r.midX, y: r.maxY + 16))
    }
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "replica/design/gallery.png"
guard let image = ctx.makeImage(),
      let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, "public.png" as CFString, 1, nil) else {
    fatalError("could not write \(out)")
}
CGImageDestinationAddImage(dest, image, [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary)
guard CGImageDestinationFinalize(dest) else { fatalError("could not write \(out)") }
print("wrote \(out) (\(Int(width * scale))×\(Int(height * scale)) px)")
#else
print("PixelMeGallery needs macOS.")
#endif
