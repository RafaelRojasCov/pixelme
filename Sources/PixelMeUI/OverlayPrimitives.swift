/// Overlay primitives: every custom-drawn part of the measuring overlay, as pure
/// Core Graphics drawing functions. Overlay layers and the design gallery both
/// call these, so what the gallery shows is what the app draws.
///
/// Conventions: the context is flipped to a top-left origin (y grows down), units
/// are points, and `scale` is the backing scale factor used to snap hairlines to
/// the pixel grid. Specs live in replica/design/components.md.

#if canImport(AppKit)
import AppKit
import CoreGraphics
import CoreText
import PixelMeCore

// MARK: - Style

public struct OverlayStyle: Sendable {
    public var measure = DesignTokens.Overlay.measure
    public var guide = DesignTokens.Overlay.guide
    public var halo = DesignTokens.Overlay.halo
    public var crosshair = DesignTokens.Overlay.crosshair
    public var lineWidth = DesignTokens.Metrics.lineWidth
    public var haloWidth = DesignTokens.Metrics.haloWidth
    /// Increase Contrast doubles down on lines: 1.5 pt line and halo.
    public var increaseContrast = false
    /// Reduce Transparency makes labels fully opaque.
    public var reduceTransparency = false
    public var scale: Double = 2

    public init() {}

    var effectiveLine: Double { increaseContrast ? 1.5 : lineWidth }
    var effectiveHalo: Double { increaseContrast ? 1.5 : haloWidth }
    var labelOpacity: Double { reduceTransparency ? 1 : DesignTokens.Metrics.labelBgOpacity }
}

public extension RGBA {
    var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
}

// MARK: - Pixel grid

/// Snaps a coordinate so a line of `width` points is crisp at `scale`.
@inline(__always)
func crisp(_ v: Double, width: Double, scale: Double) -> Double {
    let px = (width * scale).rounded()
    let odd = Int(px) % 2 == 1
    return ((v * scale).rounded(.down) + (odd ? 0.5 : 0)) / scale
}

// MARK: - Lines

/// A line drawn on a halo so it reads on any background.
public func drawHaloLine(in ctx: CGContext, from a: CGPoint, to b: CGPoint,
                         color: RGBA, style: OverlayStyle, dash: [Double]? = nil) {
    let w = style.effectiveLine
    let (p, q) = crispSegment(a, b, width: w, scale: style.scale)
    ctx.saveGState()
    ctx.setLineCap(.butt)
    ctx.setStrokeColor(style.halo.cgColor)
    ctx.setLineWidth(w + 2 * style.effectiveHalo)
    ctx.strokeLineSegments(between: [p, q])
    ctx.setStrokeColor(color.cgColor)
    ctx.setLineWidth(w)
    if let dash { ctx.setLineDash(phase: 0, lengths: dash.map { CGFloat($0) }) }
    ctx.strokeLineSegments(between: [p, q])
    ctx.restoreGState()
}

private func crispSegment(_ a: CGPoint, _ b: CGPoint, width: Double, scale: Double) -> (CGPoint, CGPoint) {
    if a.y == b.y { // horizontal
        let y = crisp(a.y, width: width, scale: scale)
        return (CGPoint(x: a.x, y: y), CGPoint(x: b.x, y: y))
    }
    if a.x == b.x { // vertical
        let x = crisp(a.x, width: width, scale: scale)
        return (CGPoint(x: x, y: a.y), CGPoint(x: x, y: b.y))
    }
    return (a, b)
}

public enum Axis: Sendable { case horizontal, vertical }

/// Measuring line with perpendicular end caps (or snap dots). Turn a cap off
/// when that end ran off the screen instead of hitting an edge.
public func drawMeasuringLine(in ctx: CGContext, from a: CGPoint, to b: CGPoint,
                              style: OverlayStyle, snappedStart: Bool = false, snappedEnd: Bool = false,
                              capStart: Bool = true, capEnd: Bool = true) {
    drawHaloLine(in: ctx, from: a, to: b, color: style.measure, style: style)
    let cap = DesignTokens.Metrics.capLength / 2
    let horizontal = a.y == b.y
    for (pt, snapped, capped) in [(a, snappedStart, capStart), (b, snappedEnd, capEnd)] {
        if !capped && !snapped { continue }
        if snapped {
            drawSnapDot(in: ctx, at: pt, color: style.measure, style: style)
        } else if horizontal {
            drawHaloLine(in: ctx, from: CGPoint(x: pt.x, y: pt.y - cap), to: CGPoint(x: pt.x, y: pt.y + cap),
                         color: style.measure, style: style)
        } else {
            drawHaloLine(in: ctx, from: CGPoint(x: pt.x - cap, y: pt.y), to: CGPoint(x: pt.x + cap, y: pt.y),
                         color: style.measure, style: style)
        }
    }
}

public func drawSnapDot(in ctx: CGContext, at p: CGPoint, color: RGBA, style: OverlayStyle) {
    let r = 1.5 + style.effectiveHalo
    ctx.setFillColor(style.halo.cgColor)
    ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    ctx.setFillColor(color.cgColor)
    ctx.fillEllipse(in: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3))
}

/// Ticks along the top and left edges of a rect so W and H read separately.
public func drawSizeIndicators(in ctx: CGContext, rect: CGRect, style: OverlayStyle) {
    let gap = 10.0
    drawMeasuringLine(in: ctx, from: CGPoint(x: rect.minX, y: rect.minY - gap),
                      to: CGPoint(x: rect.maxX, y: rect.minY - gap), style: style)
    drawMeasuringLine(in: ctx, from: CGPoint(x: rect.minX - gap, y: rect.minY),
                      to: CGPoint(x: rect.minX - gap, y: rect.maxY), style: style)
}

// MARK: - Area box

public enum AreaState: Sendable { case dragging, snapped, raw, selected }

public func drawArea(in ctx: CGContext, rect: CGRect, state: AreaState, style: OverlayStyle) {
    let selected = state == .selected
    let w = selected ? DesignTokens.Metrics.areaStrokeWidthSelected : DesignTokens.Metrics.areaStrokeWidth
    let r = CGRect(x: crisp(rect.minX, width: w, scale: style.scale),
                   y: crisp(rect.minY, width: w, scale: style.scale),
                   width: rect.width.rounded(), height: rect.height.rounded())
    ctx.saveGState()
    ctx.setFillColor(style.measure.withAlpha(DesignTokens.Metrics.areaFillOpacity).cgColor)
    ctx.fill(r)
    ctx.setStrokeColor(style.halo.cgColor)
    ctx.setLineWidth(w + 2 * style.effectiveHalo)
    ctx.stroke(r)
    ctx.setStrokeColor(style.measure.cgColor)
    ctx.setLineWidth(w)
    if state == .raw || state == .dragging {
        ctx.setLineDash(phase: 0, lengths: DesignTokens.Metrics.rawAreaDash.map { CGFloat($0) })
    }
    ctx.stroke(r)
    ctx.restoreGState()
    if selected { drawHandles(in: ctx, rect: r, style: style) }
}

public func drawHandles(in ctx: CGContext, rect r: CGRect, style: OverlayStyle) {
    let s = DesignTokens.Metrics.handleSize
    // Same rule as hit-testing in OverlayModel (AreaGeometry).
    let points = AreaGeometry.handles(for: LogicalRect(x: r.minX, y: r.minY, width: r.width, height: r.height))
        .map { CGPoint(x: $0.at.x, y: $0.at.y) }
    ctx.saveGState()
    for p in points {
        let box = CGRect(x: p.x - s / 2, y: p.y - s / 2, width: s, height: s)
        let path = CGPath(roundedRect: box, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)
        ctx.addPath(path)
        ctx.setFillColor(DesignTokens.Overlay.handleFill.cgColor)
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(style.measure.cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()
    }
    ctx.restoreGState()
}

/// Dashed outline of what a screenshot will capture, padding included.
public func drawScreenshotRegion(in ctx: CGContext, rect: CGRect, padding: Double, style: OverlayStyle) {
    let r = rect.insetBy(dx: -padding, dy: -padding)
    ctx.saveGState()
    ctx.setStrokeColor(style.halo.cgColor)
    ctx.setLineWidth(1 + 2 * style.effectiveHalo)
    ctx.stroke(r)
    ctx.setStrokeColor(style.measure.cgColor)
    ctx.setLineWidth(1)
    ctx.setLineDash(phase: 0, lengths: DesignTokens.Metrics.rawAreaDash.map { CGFloat($0) })
    ctx.stroke(r)
    ctx.restoreGState()
}

// MARK: - Guides and crosshair

public enum GuideState: Sendable { case placing, placed, hover, selected, midpoint }

public func drawGuide(in ctx: CGContext, axis: Axis, position: Double, extent: ClosedRange<Double>,
                      state: GuideState, style: OverlayStyle) {
    var s = style
    if state == .hover || state == .selected { s.lineWidth = 1.5 }
    let dash: [Double]? = state == .midpoint ? DesignTokens.Metrics.rawAreaDash : nil
    switch axis {
    case .horizontal:
        drawHaloLine(in: ctx, from: CGPoint(x: extent.lowerBound, y: position),
                     to: CGPoint(x: extent.upperBound, y: position), color: s.guide, style: s, dash: dash)
    case .vertical:
        drawHaloLine(in: ctx, from: CGPoint(x: position, y: extent.lowerBound),
                     to: CGPoint(x: position, y: extent.upperBound), color: s.guide, style: s, dash: dash)
    }
}

/// Connector between two parallel guides with a centred distance badge.
public func drawGuideDistance(in ctx: CGContext, axis: Axis, from a: Double, to b: Double, at cross: Double,
                              unit: UnitDisplay = UnitDisplay(),
                              appearance: LabelAppearance, style: OverlayStyle) {
    let lo = min(a, b), hi = max(a, b)
    let text = valueRuns(hi - lo, unit: unit)
    switch axis {
    case .horizontal: // horizontal guides → vertical connector
        drawHaloLine(in: ctx, from: CGPoint(x: cross, y: lo), to: CGPoint(x: cross, y: hi), color: style.guide, style: style)
        drawLabel(in: ctx, runs: text, centeredAt: CGPoint(x: cross, y: (lo + hi) / 2), appearance: appearance, style: style)
    case .vertical:
        drawHaloLine(in: ctx, from: CGPoint(x: lo, y: cross), to: CGPoint(x: hi, y: cross), color: style.guide, style: style)
        drawLabel(in: ctx, runs: text, centeredAt: CGPoint(x: (lo + hi) / 2, y: cross), appearance: appearance, style: style)
    }
}

public func drawCrosshair(in ctx: CGContext, at p: CGPoint, bounds: CGRect, style: OverlayStyle) {
    drawHaloLine(in: ctx, from: CGPoint(x: bounds.minX, y: p.y), to: CGPoint(x: bounds.maxX, y: p.y),
                 color: style.crosshair, style: style)
    drawHaloLine(in: ctx, from: CGPoint(x: p.x, y: bounds.minY), to: CGPoint(x: p.x, y: bounds.maxY),
                 color: style.crosshair, style: style)
}

// MARK: - Labels

public struct LabelRun: Sendable {
    public enum Tone: Sendable { case primary, muted }
    public var text: String
    public var tone: Tone
    public init(_ text: String, _ tone: Tone = .primary) { self.text = text; self.tone = tone }
}

/// "128", "128.5": no trailing ".0".
public func format(_ v: Double) -> String {
    let r = (v * 10).rounded() / 10
    return r == r.rounded() ? String(Int(r)) : String(format: "%.1f", r)
}

/// The usual measurement content: "128 × 64 pt" with optional ratio. Sizes in points,
/// shown in `unit`.
public func sizeRuns(width: Double, height: Double, unit: UnitDisplay = UnitDisplay(), ratio: String? = nil) -> [LabelRun] {
    var runs = [LabelRun(unit.size(width, height))]
    if let s = unit.suffix { runs.append(LabelRun(" \(s)", .muted)) }
    if let ratio { runs.append(LabelRun("  \(ratio)", .muted)) }
    return runs
}

/// One length: "128 pt".
public func valueRuns(_ points: Double, unit: UnitDisplay = UnitDisplay()) -> [LabelRun] {
    [LabelRun(unit.text(points), .primary)] + (unit.suffix.map { [LabelRun(" \($0)", .muted)] } ?? [])
}

private func labelFont(size: Double, weight: NSFont.Weight) -> CTFont {
    NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight) as CTFont
}

private func makeLine(_ runs: [LabelRun], appearance: LabelAppearance, size: Double, weight: NSFont.Weight) -> CTLine {
    let font = labelFont(size: size, weight: weight)
    let primary = appearance == .dark ? DesignTokens.Overlay.labelText : DesignTokens.Overlay.labelTextLight
    let muted = appearance == .dark ? DesignTokens.Overlay.labelTextMuted : DesignTokens.Overlay.labelTextMutedLight
    let s = NSMutableAttributedString()
    for run in runs {
        let color = run.tone == .primary ? primary : muted
        s.append(NSAttributedString(string: run.text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor,
        ]))
    }
    return CTLineCreateWithAttributedString(s)
}

/// Size a label would take, for placement decisions before drawing.
public func labelSize(runs: [LabelRun], typeSize: Double = DesignTokens.Typography.label.size) -> CGSize {
    let line = makeLine(runs, appearance: .dark, size: typeSize, weight: .semibold)
    let w = CTLineGetTypographicBounds(line, nil, nil, nil)
    return CGSize(width: (w + 2 * DesignTokens.Metrics.labelPaddingX).rounded(.up),
                  height: DesignTokens.Metrics.labelHeight)
}

/// Pill label. Returns the rect it drew into.
@discardableResult
public func drawLabel(in ctx: CGContext, runs: [LabelRun], centeredAt c: CGPoint,
                      appearance: LabelAppearance, style: OverlayStyle, selected: Bool = false) -> CGRect {
    let size = labelSize(runs: runs)
    let rect = CGRect(x: (c.x - size.width / 2).rounded(), y: (c.y - size.height / 2).rounded(),
                      width: size.width, height: size.height)
    drawPill(in: ctx, rect: rect, runs: runs, appearance: appearance, style: style,
             radius: DesignTokens.Radius.label, typeSize: DesignTokens.Typography.label.size,
             weight: .semibold, selected: selected)
    return rect
}

/// Label placed next to the cursor: 12 pt below-right, flipped to stay inside `bounds`.
@discardableResult
public func drawCursorLabel(in ctx: CGContext, runs: [LabelRun], cursor: CGPoint, bounds: CGRect,
                            appearance: LabelAppearance, style: OverlayStyle) -> CGRect {
    let size = labelSize(runs: runs)
    let off = DesignTokens.Metrics.labelOffset, m = DesignTokens.Metrics.edgeMargin
    var x = cursor.x + off, y = cursor.y + off
    if x + size.width > bounds.maxX - m { x = cursor.x - off - size.width }
    if y + size.height > bounds.maxY - m { y = cursor.y - off - size.height }
    return drawLabel(in: ctx, runs: runs, centeredAt: CGPoint(x: x + size.width / 2, y: y + size.height / 2),
                     appearance: appearance, style: style)
}

private func drawPill(in ctx: CGContext, rect: CGRect, runs: [LabelRun], appearance: LabelAppearance,
                      style: OverlayStyle, radius: Double, typeSize: Double, weight: NSFont.Weight,
                      selected: Bool) {
    let bg = appearance == .dark ? DesignTokens.Overlay.labelBg : DesignTokens.Overlay.labelBgLight
    let r = min(radius, rect.height / 2)
    let path = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    ctx.saveGState()
    // shadow "label": 0 1px 2px rgba(0,0,0,.35). Flipped context, so +1 y is down.
    ctx.setShadow(offset: CGSize(width: 0, height: 1), blur: 2, color: RGBA(r: 0, g: 0, b: 0, a: 0.35).cgColor)
    ctx.addPath(path)
    ctx.setFillColor(bg.withAlpha(style.labelOpacity).cgColor)
    ctx.fillPath()
    ctx.restoreGState()
    if appearance == .light { // hairline so a white pill holds its edge on white-ish content
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(DesignTokens.Palette.border.cgColor)
        ctx.setLineWidth(0.5)
        ctx.strokePath()
        ctx.restoreGState()
    }
    if selected {
        ctx.saveGState()
        let ring = rect.insetBy(dx: -1.5, dy: -1.5)
        ctx.addPath(CGPath(roundedRect: ring, cornerWidth: r + 1.5, cornerHeight: r + 1.5, transform: nil))
        ctx.setStrokeColor(style.measure.cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()
        ctx.restoreGState()
    }
    let line = makeLine(runs, appearance: appearance, size: typeSize, weight: weight)
    var ascent: CGFloat = 0, descent: CGFloat = 0
    let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
    ctx.saveGState()
    // Context is flipped; flip text back.
    ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    let baseline = rect.midY + (ascent - descent) / 2
    ctx.textPosition = CGPoint(x: rect.midX - width / 2, y: baseline)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

// MARK: - Toast and chips

@discardableResult
public func drawToast(in ctx: CGContext, text: String, centeredAt c: CGPoint,
                      appearance: LabelAppearance = .dark, style: OverlayStyle) -> CGRect {
    let t = DesignTokens.Typography.headline
    let line = makeLine([LabelRun(text)], appearance: appearance, size: t.size, weight: .semibold)
    let w = CTLineGetTypographicBounds(line, nil, nil, nil) + 20
    let h = DesignTokens.Metrics.toastHeight
    let rect = CGRect(x: (c.x - w / 2).rounded(), y: (c.y - h / 2).rounded(), width: w.rounded(.up), height: h)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 12), blur: 32, color: RGBA(r: 16 / 255, g: 24 / 255, b: 40 / 255, a: 0.16).cgColor)
    drawPill(in: ctx, rect: rect, runs: [LabelRun(text)], appearance: appearance, style: style,
             radius: h / 2, typeSize: t.size, weight: .semibold, selected: false)
    ctx.restoreGState()
    return rect
}

// MARK: - Key tips card

/// One line of the key tips card: keycaps, then what they do.
public struct HintRow: Equatable, Sendable {
    public var keys: [String]
    public var action: String
    public var detail: String?      // muted, after the action (e.g. the current tolerance)

    public init(keys: [String], action: String, detail: String? = nil) {
        self.keys = keys
        self.action = action
        self.detail = detail
    }
}

private func hintLine(_ text: String, tone: LabelRun.Tone = .primary, weight: NSFont.Weight = .regular,
                      appearance: LabelAppearance) -> CTLine {
    makeLine([LabelRun(text, tone)], appearance: appearance, size: DesignTokens.Metrics.hintTypeSize, weight: weight)
}

private func lineWidth(_ l: CTLine) -> Double { CTLineGetTypographicBounds(l, nil, nil, nil) }

private func keysWidth(_ keys: [String], appearance: LabelAppearance) -> Double {
    let px = DesignTokens.Metrics.hintKeycapPaddingX
    let caps = keys.map { lineWidth(hintLine($0, weight: .semibold, appearance: appearance)) + 2 * px }
    return caps.reduce(0, +) + Double(max(0, keys.count - 1)) * px
}

private func actionRuns(_ r: HintRow) -> [LabelRun] {
    var runs = [LabelRun(r.action)]
    if let d = r.detail { runs.append(LabelRun("  \(d)", .muted)) }
    return runs
}

public func hintCardSize(rows: [HintRow], appearance: LabelAppearance = .dark) -> CGSize {
    let m = DesignTokens.Metrics.self
    let keyCol = rows.map { keysWidth($0.keys, appearance: appearance) }.max() ?? 0
    let actionCol = rows.map {
        lineWidth(makeLine(actionRuns($0), appearance: appearance, size: m.hintTypeSize, weight: .regular))
    }.max() ?? 0
    return CGSize(width: (2 * m.hintPadding + keyCol + m.hintColumnGap + actionCol).rounded(.up),
                  height: 2 * m.hintPadding + Double(rows.count) * m.hintRowHeight)
}

/// The card of common keys shown in a corner while measuring.
public func drawHintCard(in ctx: CGContext, rows: [HintRow], origin: CGPoint,
                         appearance: LabelAppearance = .dark, style: OverlayStyle) {
    let m = DesignTokens.Metrics.self
    let size = hintCardSize(rows: rows, appearance: appearance)
    let rect = CGRect(origin: origin, size: size)
    let bg = appearance == .dark ? DesignTokens.Overlay.labelBg : DesignTokens.Overlay.labelBgLight
    let fg = appearance == .dark ? DesignTokens.Overlay.labelText : DesignTokens.Overlay.labelTextLight
    let radius = 2 * m.hintKeycapRadius
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 12), blur: 32, color: RGBA(r: 16 / 255, g: 24 / 255, b: 40 / 255, a: 0.16).cgColor)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.setFillColor(bg.withAlpha(style.labelOpacity).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    let keyCol = rows.map { keysWidth($0.keys, appearance: appearance) }.max() ?? 0
    let px = m.hintKeycapPaddingX
    let capHeight = m.hintRowHeight - 6
    ctx.saveGState()
    ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)   // flipped context
    for (i, row) in rows.enumerated() {
        let midY = rect.minY + m.hintPadding + (Double(i) + 0.5) * m.hintRowHeight
        var x = rect.minX + m.hintPadding
        for key in row.keys {
            let line = hintLine(key, weight: .semibold, appearance: appearance)
            var ascent: CGFloat = 0, descent: CGFloat = 0
            let w = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            let cap = CGRect(x: x, y: midY - capHeight / 2, width: w + 2 * px, height: capHeight)
            ctx.addPath(CGPath(roundedRect: cap, cornerWidth: m.hintKeycapRadius, cornerHeight: m.hintKeycapRadius, transform: nil))
            ctx.setFillColor(fg.withAlpha(m.hintKeycapOpacity).cgColor)
            ctx.fillPath()
            ctx.textPosition = CGPoint(x: x + px, y: midY + (ascent - descent) / 2)
            CTLineDraw(line, ctx)
            x += cap.width + px
        }
        let line = makeLine(actionRuns(row), appearance: appearance, size: m.hintTypeSize, weight: .regular)
        var ascent: CGFloat = 0, descent: CGFloat = 0
        _ = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        ctx.textPosition = CGPoint(x: rect.minX + m.hintPadding + keyCol + m.hintColumnGap, y: midY + (ascent - descent) / 2)
        CTLineDraw(line, ctx)
    }
    ctx.restoreGState()
}

/// Small status chip, e.g. "Frozen" at the top centre of a display.
@discardableResult
public func drawChip(in ctx: CGContext, text: String, centeredAt c: CGPoint,
                     appearance: LabelAppearance = .dark, style: OverlayStyle) -> CGRect {
    drawLabel(in: ctx, runs: [LabelRun(text)], centeredAt: c, appearance: appearance, style: style)
}
#endif

// MARK: - Loupe

/// Where the loupe sits: beside the cursor (below-right), flipped to stay inside `bounds`.
public func loupeRect(cursor c: CGPoint, bounds: CGRect) -> CGRect {
    let d = DesignTokens.Metrics.loupeSize, off = DesignTokens.Metrics.loupeOffset
    let m = DesignTokens.Metrics.edgeMargin
    var x = c.x + off, y = c.y + off
    if x + d > bounds.maxX - m { x = c.x - off - d }
    if y + d > bounds.maxY - m { y = c.y - off - d }
    return CGRect(x: max(bounds.minX + m, x), y: max(bounds.minY + m, y), width: d, height: d)
}

/// A round magnifier showing the captured pixels around `focus`, one source
/// pixel per square, with the guide being placed (or the crosshair's two
/// lines) drawn through it.
///
/// - image: the display's captured frame (covers the view; `imageScale` pixels per point)
/// - focus: the point to magnify, in the view's coordinates (flipped, points)
/// - lines: axis and position (view coordinates) of each line to draw across the loupe
public func drawLoupe(in ctx: CGContext, image: CGImage, imageScale: Double, focus: CGPoint,
                      rect: CGRect, lines: [(axis: Axis, position: Double)], snapped: Bool,
                      style: OverlayStyle) {
    let zoom = DesignTokens.Metrics.loupeZoom
    let ring = DesignTokens.Metrics.loupeRingWidth
    // Each source pixel becomes `px` points, and the focus pixel sits in the middle.
    let px = zoom / imageScale
    let n = Int((rect.width / px).rounded(.up)) | 1          // odd, so one pixel is the centre
    let fx = Int((focus.x * imageScale).rounded(.down)), fy = Int((focus.y * imageScale).rounded(.down))
    let src = CGRect(x: fx - n / 2, y: fy - n / 2, width: n, height: n)
    let grid = CGRect(x: rect.midX - Double(n) * px / 2, y: rect.midY - Double(n) * px / 2,
                      width: Double(n) * px, height: Double(n) * px)
    // Map a view coordinate to the loupe.
    func mapX(_ x: Double) -> Double { grid.minX + (x * imageScale - src.minX) * px }
    func mapY(_ y: Double) -> Double { grid.minY + (y * imageScale - src.minY) * px }

    ctx.saveGState()
    ctx.addEllipse(in: rect)
    ctx.clip()
    ctx.setFillColor(style.halo.cgColor)
    ctx.fill(rect)

    let visible = src.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
    if !visible.isNull, let crop = image.cropping(to: visible) {
        let dest = CGRect(x: grid.minX + (visible.minX - src.minX) * px,
                          y: grid.minY + (visible.minY - src.minY) * px,
                          width: visible.width * px, height: visible.height * px)
        ctx.saveGState()
        ctx.interpolationQuality = .none
        // The view is flipped; CGImage draws bottom-up, so flip around the destination.
        ctx.translateBy(x: 0, y: dest.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(crop, in: CGRect(x: dest.minX, y: 0, width: dest.width, height: dest.height))
        ctx.restoreGState()
    }

    // The lines through the loupe, at their magnified positions.
    for g in lines {
        var s = style
        s.lineWidth = 1
        switch g.axis {
        case .vertical:
            let x = mapX(g.position)
            drawHaloLine(in: ctx, from: CGPoint(x: x, y: rect.minY), to: CGPoint(x: x, y: rect.maxY), color: s.guide, style: s)
        case .horizontal:
            let y = mapY(g.position)
            drawHaloLine(in: ctx, from: CGPoint(x: rect.minX, y: y), to: CGPoint(x: rect.maxX, y: y), color: s.guide, style: s)
        }
    }
    // The focus pixel, outlined.
    let centre = CGRect(x: grid.minX + Double(n / 2) * px, y: grid.minY + Double(n / 2) * px, width: px, height: px)
    ctx.setStrokeColor(style.halo.cgColor)
    ctx.setLineWidth(2)
    ctx.stroke(centre.insetBy(dx: -1, dy: -1))
    ctx.setStrokeColor((snapped ? style.guide : style.crosshair).cgColor)
    ctx.setLineWidth(1)
    ctx.stroke(centre.insetBy(dx: -0.5, dy: -0.5))
    ctx.restoreGState()

    // Ring: halo outside, guide colour inside, so it reads on any background.
    ctx.saveGState()
    ctx.setStrokeColor(style.halo.cgColor)
    ctx.setLineWidth(ring + 2 * style.effectiveHalo)
    ctx.strokeEllipse(in: rect)
    ctx.setStrokeColor((snapped ? style.guide : style.crosshair).cgColor)
    ctx.setLineWidth(ring)
    ctx.strokeEllipse(in: rect)
    ctx.restoreGState()
}
