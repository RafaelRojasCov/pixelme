/// README pictures: a mock app window with one PixelMe feature drawn over it,
/// using the same PixelMeUI primitives as the app. No screenshots involved.
///
///     swift run PixelMeShowcase docs/images

#if canImport(AppKit)
import AppKit
import CoreGraphics
import ImageIO
import PixelMeCore
import PixelMeUI

let scale = 2.0
let canvas = CGRect(x: 0, y: 0, width: 760, height: 460)
let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "docs/images"

/// One picture: a bitmap with a top-left origin in points.
final class Picture {
    let ctx: CGContext
    var style = OverlayStyle()

    init() {
        ctx = CGContext(data: nil, width: Int(canvas.width * scale), height: Int(canvas.height * scale),
                        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: canvas.height * scale)
        ctx.scaleBy(x: scale, y: -scale)
        style.scale = scale
    }

    func fill(_ r: CGRect, _ c: RGBA, radius: Double = 0) {
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setFillColor(c.cgColor)
        ctx.fillPath()
    }

    func stroke(_ r: CGRect, _ c: RGBA, radius: Double) {
        ctx.addPath(CGPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setStrokeColor(c.cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()
    }

    func text(_ s: String, at p: CGPoint, size: Double, weight: NSFont.Weight, color: RGBA) {
        let attr = NSAttributedString(string: s, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): NSFont.systemFont(ofSize: size, weight: weight),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor,
        ])
        ctx.saveGState()
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: p.x, y: p.y + size)
        CTLineDraw(CTLineCreateWithAttributedString(attr), ctx)
        ctx.restoreGState()
    }

    func save(_ name: String) {
        let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
        guard let image = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { fatalError("can't write \(name)") }
        CGImageDestinationAddImage(dest, image, [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { fatalError("can't write \(name)") }
        print("wrote \(url.path)")
    }
}

// MARK: the mock app

struct Layout {
    var window, content, stat1, stat2, stat3, chart, export, share, highlight: CGRect
}

func drawApp(_ p: Picture) -> Layout {
    let pal = DesignTokens.Palette.self
    // Desktop: a soft two-tone wash.
    let wash = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: [RGBA(hex: 0xE9E4FB).cgColor, RGBA(hex: 0xDDEBF6).cgColor] as CFArray, locations: [0, 1])!
    p.ctx.drawLinearGradient(wash, start: .zero, end: CGPoint(x: canvas.maxX, y: canvas.maxY), options: [])

    let w = CGRect(x: 40, y: 32, width: 680, height: 396)
    p.ctx.saveGState()
    p.ctx.setShadow(offset: CGSize(width: 0, height: 14), blur: 36, color: RGBA(r: 0.1, g: 0.1, b: 0.2, a: 0.22).cgColor)
    p.fill(w, pal.bg, radius: 12)
    p.ctx.restoreGState()
    p.ctx.saveGState()
    p.ctx.addPath(CGPath(roundedRect: w, cornerWidth: 12, cornerHeight: 12, transform: nil))
    p.ctx.clip()
    // Sidebar with window buttons and a list.
    let side = CGRect(x: w.minX, y: w.minY, width: 168, height: w.height)
    p.fill(side, pal.surface)
    for i in 0..<3 { p.fill(CGRect(x: w.minX + 16 + Double(i) * 20, y: w.minY + 14, width: 12, height: 12), pal.border, radius: 6) }
    let items = ["Overview", "Reports", "Customers", "Invoices", "Settings"]
    for (i, item) in items.enumerated() {
        let row = CGRect(x: side.minX + 10, y: side.minY + 50 + Double(i) * 32, width: side.width - 20, height: 26)
        if i == 1 { p.fill(row, pal.border, radius: 6) }
        p.text(item, at: CGPoint(x: row.minX + 12, y: row.minY + 5), size: 13, weight: i == 1 ? .semibold : .regular,
               color: i == 1 ? pal.text : pal.textMuted)
    }
    p.ctx.restoreGState()

    let c = CGRect(x: side.maxX, y: w.minY, width: w.maxX - side.maxX, height: w.height)
    let x0 = c.minX + 28
    p.text("Monthly report", at: CGPoint(x: x0, y: c.minY + 24), size: 20, weight: .semibold, color: pal.text)
    p.text("November · all regions", at: CGPoint(x: x0, y: c.minY + 52), size: 12, weight: .regular, color: pal.textMuted)

    let s1 = CGRect(x: x0, y: c.minY + 84, width: 148, height: 92)
    let s2 = CGRect(x: s1.maxX + 16, y: s1.minY, width: 148, height: 92)
    let s3 = CGRect(x: s2.maxX + 16, y: s1.minY, width: c.maxX - 28 - (s2.maxX + 16), height: 92)
    for (r, label, value) in [(s1, "Orders", "1,284"), (s2, "Revenue", "$48.2k"), (s3, "Returns", "2.1%")] {
        p.fill(r, pal.surface, radius: 10)
        p.text(label, at: CGPoint(x: r.minX + 16, y: r.minY + 16), size: 12, weight: .medium, color: pal.textMuted)
        p.text(value, at: CGPoint(x: r.minX + 16, y: r.minY + 40), size: 24, weight: .semibold, color: pal.text)
    }
    let chart = CGRect(x: x0, y: s1.maxY + 16, width: s3.maxX - x0, height: 120)
    p.fill(chart, pal.surface, radius: 10)
    let heights = [44.0, 62, 38, 80, 56, 90, 70, 52, 84, 66, 48, 74]
    let barW = 18.0, step = 34.0     // whole points, so edges land on exact coordinates
    var highlight = CGRect.zero
    for (i, h) in heights.enumerated() {
        let bar = CGRect(x: chart.minX + 24 + Double(i) * step + (step - barW) / 2, y: chart.maxY - 14 - h, width: barW, height: h)
        p.fill(bar, pal.accent.withAlpha(i == 5 ? 1 : 0.55), radius: 4)
        if i == 5 { highlight = bar }
    }
    let export = CGRect(x: x0, y: chart.maxY + 32, width: 104, height: 32)
    p.fill(export, pal.accent, radius: 7)
    p.text("Export", at: CGPoint(x: export.minX + 30, y: export.minY + 8), size: 13, weight: .semibold, color: pal.onAccent)
    let share = CGRect(x: export.maxX + 12, y: export.minY, width: 92, height: 32)
    p.stroke(share, pal.borderInput, radius: 7)
    p.text("Share", at: CGPoint(x: share.minX + 27, y: share.minY + 8), size: 13, weight: .medium, color: pal.text)
    return Layout(window: w, content: c, stat1: s1, stat2: s2, stat3: s3, chart: chart, export: export, share: share,
                  highlight: highlight)
}

func local(_ x: Double, in l: Layout) -> String { format(x - l.window.minX) }

// MARK: 1. live distances

do {
    let p = Picture(), l = drawApp(p)
    let r = l.stat2
    let cursor = CGPoint(x: r.minX + 122, y: r.minY + 78)   // a blank spot of the card
    drawMeasuringLine(in: p.ctx, from: CGPoint(x: r.minX, y: cursor.y), to: CGPoint(x: r.maxX, y: cursor.y), style: p.style)
    drawMeasuringLine(in: p.ctx, from: CGPoint(x: cursor.x, y: r.minY), to: CGPoint(x: cursor.x, y: r.maxY), style: p.style)
    // A pinned distance: the gap between two cards.
    let gapY = l.stat1.minY + 20
    drawMeasuringLine(in: p.ctx, from: CGPoint(x: l.stat1.maxX, y: gapY), to: CGPoint(x: l.stat2.minX, y: gapY), style: p.style)
    drawLabel(in: p.ctx, runs: sizeRunsValue(l.stat2.minX - l.stat1.maxX), centeredAt: CGPoint(x: l.stat1.maxX + 8, y: l.stat1.minY - 14),
              appearance: .dark, style: p.style)
    drawCursorLabel(in: p.ctx, runs: sizeRuns(width: r.width, height: r.height), cursor: cursor, bounds: canvas,
                    appearance: .dark, style: p.style)
    p.save("measure.png")
}

func sizeRunsValue(_ v: Double) -> [LabelRun] { [LabelRun(format(v), .primary), LabelRun(" pt", .muted)] }

// MARK: 2. areas that snap to objects

do {
    let p = Picture(), l = drawApp(p)
    let a = l.chart
    drawArea(in: p.ctx, rect: a, state: .selected, style: p.style)
    drawHandles(in: p.ctx, rect: a, style: p.style)
    let ratio = AreaGeometry.aspectRatio(width: a.width, height: a.height)
    drawLabel(in: p.ctx, runs: sizeRuns(width: a.width, height: a.height, ratio: ratio),
              centeredAt: CGPoint(x: a.midX, y: a.maxY + 16), appearance: .dark, style: p.style, selected: true)
    drawArea(in: p.ctx, rect: l.stat3, state: .snapped, style: p.style)
    drawToast(in: p.ctx, text: "Copied \(format(a.width)) × \(format(a.height))",
              centeredAt: CGPoint(x: l.share.maxX + 120, y: l.export.midY), style: p.style)
    p.save("areas.png")
}

// MARK: 3. guides with the loupe

do {
    let p = Picture(), l = drawApp(p)
    let ext = Double(canvas.minY)...Double(canvas.maxY), hExt = Double(canvas.minX)...Double(canvas.maxX)
    let left = l.stat1.minX, right = l.stat3.maxX
    drawGuide(in: p.ctx, axis: .vertical, position: left, extent: ext, state: .placed, style: p.style)
    drawGuide(in: p.ctx, axis: .vertical, position: right, extent: ext, state: .placed, style: p.style)
    drawGuide(in: p.ctx, axis: .horizontal, position: l.stat1.minY, extent: hExt, state: .selected, style: p.style)
    drawGuideDistance(in: p.ctx, axis: .vertical, from: left, to: right, at: canvas.maxY - 14, appearance: .dark, style: p.style)
    // Placing a guide on the Export button's right edge.
    let edge = l.export.maxX, focus = CGPoint(x: edge, y: l.export.midY)
    drawGuide(in: p.ctx, axis: .vertical, position: edge, extent: ext, state: .placing, style: p.style)
    drawSnapDot(in: p.ctx, at: focus, color: p.style.guide, style: p.style)
    if let snapshot = p.ctx.makeImage() {
        let r = loupeRect(cursor: CGPoint(x: edge + 3, y: focus.y), bounds: canvas)
        drawLoupe(in: p.ctx, image: snapshot, imageScale: scale, focus: focus, rect: r,
                  lines: [(.vertical, edge)], snapped: true, style: p.style)
        drawLabel(in: p.ctx, runs: [LabelRun("x ", .muted), LabelRun(local(edge, in: l), .primary), LabelRun(" pt", .muted)],
                  centeredAt: CGPoint(x: r.midX, y: r.maxY + 16), appearance: .dark, style: p.style)
    }
    drawChip(in: p.ctx, text: "Vertical guide · Tab for horizontal", centeredAt: CGPoint(x: canvas.midX, y: 16), style: p.style)
    p.save("guides.png")
}

// MARK: 4. crosshair and the key tips card

do {
    let p = Picture(), l = drawApp(p)
    let corner = CGPoint(x: l.highlight.minX, y: l.highlight.minY + 24)   // the highlighted bar's left edge
    drawCrosshair(in: p.ctx, at: corner, bounds: canvas, style: p.style)
    drawSnapDot(in: p.ctx, at: corner, color: p.style.crosshair, style: p.style)
    if let snapshot = p.ctx.makeImage() {
        let r = loupeRect(cursor: CGPoint(x: corner.x + 2, y: corner.y + 2), bounds: canvas)
        drawLoupe(in: p.ctx, image: snapshot, imageScale: scale, focus: corner, rect: r,
                  lines: [(.vertical, corner.x), (.horizontal, corner.y)], snapped: true, style: p.style)
        drawLabel(in: p.ctx, runs: [LabelRun("x ", .muted), LabelRun(local(corner.x, in: l), .primary),
                                    LabelRun("  y ", .muted), LabelRun(format(corner.y - l.window.minY), .primary), LabelRun(" pt", .muted)],
                  centeredAt: CGPoint(x: r.midX, y: r.maxY + 16), appearance: .dark, style: p.style)
    }
    let tips = [HintRow(keys: ["G"], action: "Guides: click to place"),
                HintRow(keys: ["⇧"], action: "Hold for the crosshair"),
                HintRow(keys: ["H", "V"], action: "Pin the horizontal / vertical distance"),
                HintRow(keys: ["[", "]"], action: "Edge precision", detail: "Medium"),
                HintRow(keys: ["?"], action: "Hide these tips")]
    let size = hintCardSize(rows: tips)
    // Bottom left: the pointer is near the right corner, so the card moved, as in the app.
    drawHintCard(in: p.ctx, rows: tips, origin: CGPoint(x: 16, y: canvas.maxY - size.height - 16), style: p.style)
    p.save("crosshair.png")
}
#else
print("PixelMeShowcase needs macOS.")
#endif
