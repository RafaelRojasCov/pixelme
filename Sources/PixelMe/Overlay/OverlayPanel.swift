/// One borderless, transparent panel per display, and the view that draws the
/// overlay with the PixelMeUI primitives.
///
/// The panel is non-activating: it becomes key to receive keystrokes without
/// activating PixelMe, so the app you were using stays frontmost and gets focus
/// back the moment the overlay closes.

#if os(macOS)
import AppKit
import PixelMeCore
import PixelMeUI

final class OverlayPanel: NSPanel {

    let overlayView: OverlayView
    /// False for background panels: they show measurements over other apps but
    /// never take clicks or keys.
    let interactive: Bool

    init(screen: NSScreen, display: DisplayInfo, interactive: Bool = true) {
        self.interactive = interactive
        overlayView = OverlayView(frame: NSRect(origin: .zero, size: screen.frame.size), display: display)
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        // Above the menu bar and Dock, below system alerts. Never .screenSaver.
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        setFrame(screen.frame, display: false)
        contentView = overlayView
        if !interactive {
            ignoresMouseEvents = true
            acceptsMouseMovedEvents = false
            level = .floating          // over app windows, under menus and pop-ups
        }
    }

    override var canBecomeKey: Bool { interactive }
    override var canBecomeMain: Bool { false }
}

final class OverlayView: NSView {

    struct Distance: Equatable {
        var result: DistanceResult
        var appearance: LabelAppearance
    }

    struct Toast: Equatable {
        var text: String
        var at: LogicalPoint   // global
        var appearance: LabelAppearance
    }

    struct AreaItem: Equatable {
        var rect: LogicalRect
        var state: AreaState
        var label: LabelAppearance?   // nil: no label
        var ratio: String? = nil      // shown after the size when the setting is on
        var indicators = false        // width / height ticks along the top and left
    }

    struct GuideItem: Equatable {
        var axis: GuideAxis
        var position: Double
        var state: GuideState
        /// Where the guide snapped to something (global), for the snap dot.
        var snapPoint: LogicalPoint?
    }

    struct GapItem: Equatable {
        var axis: GuideAxis
        var from: Double, to: Double
        var cross: Double
        var appearance: LabelAppearance
    }

    struct HeldItem: Equatable {
        var held: HeldDistance
        var appearance: LabelAppearance
    }

    /// The magnifier shown while placing a guide.
    /// The magnifier shown while placing or moving a guide, and with the crosshair.
    struct Loupe: Equatable {
        struct Line: Equatable {
            var axis: GuideAxis
            var position: Double     // global
        }
        var cursor: LogicalPoint     // global; the loupe sits beside it
        var focus: LogicalPoint      // global; the magnified point
        var lines: [Line]
        var snapped: Bool
        /// Shown under the loupe (global); nil to leave that coordinate out.
        var x: Double?
        var y: Double?
    }

    /// The dashed outline of what C or S would capture (shown while ⌥ is held).
    struct ShotPreview: Equatable {
        var rect: LogicalRect
        var padding: Double
    }

    /// What was measured on this display, plus the guide preview and the mode chip.
    struct Scene: Equatable {
        var shot: ShotPreview?
        var areas: [AreaItem] = []
        var guides: [GuideItem] = []
        var gaps: [GapItem] = []
        var held: [HeldItem] = []
        var chip: String?
    }

    let display: DisplayInfo
    /// The unit labels use, with this display's scale.
    var units = UnitDisplay()
    var measureColor = DesignTokens.Overlay.measure
    var guideColor = DesignTokens.Overlay.guide

    var distance: Distance? { didSet { if distance != oldValue { invalidateLive() } } }
    var toast: Toast? { didSet { if toast != oldValue { invalidateLive() } } }
    var loupe: Loupe? { didSet { if loupe != oldValue { invalidateLive() } } }
    /// ⇧ held: crosshair through this point (global).
    var crosshair: LogicalPoint? { didSet { if crosshair != oldValue { invalidateLive() } } }

    /// The key tips card, at a corner of this display.
    struct Hints: Equatable {
        var rows: [HintRow]
        var origin: LogicalPoint
    }
    var hints: Hints? {
        didSet {
            guard hints != oldValue else { return }
            for h in [oldValue, hints].compactMap({ $0 }) { setNeedsDisplay(hintRect(h).insetBy(dx: -40, dy: -40)) }
        }
    }

    private func hintRect(_ h: Hints) -> CGRect {
        CGRect(origin: local(h.origin), size: hintCardSize(rows: h.rows))
    }
    /// This display's captured colour frame, for the loupe. Dropped with the panel.
    var image: CGImage?
    var scene = Scene() { didSet { if scene != oldValue { invalidate(from: oldValue, to: scene) } } }

    private var lastDirty: [NSRect] = []

    init(frame: NSRect, display: DisplayInfo) {
        self.display = display
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    // Global top-left point → this view's local point.
    private func local(_ p: LogicalPoint) -> CGPoint {
        let l = display.local(p)
        return CGPoint(x: l.x, y: l.y)
    }

    private func local(_ r: LogicalRect) -> CGRect {
        let o = local(r.origin)
        return CGRect(x: o.x, y: o.y, width: r.size.width, height: r.size.height)
    }

    private func localPosition(_ axis: GuideAxis, _ v: Double) -> Double {
        axis == .vertical ? v - display.frame.minX : v - display.frame.minY
    }

    private func labelRuns(_ w: Double, _ h: Double) -> [LabelRun] {
        sizeRuns(width: w, height: h, unit: units)
    }

    // MARK: invalidation: only what changed, never the whole 5K panel per mouse move

    private func invalidateLive() {
        var dirty: [NSRect] = []
        if let d = distance {
            let c = local(d.result.cursor)
            dirty.append(NSRect(x: 0, y: c.y - 8, width: bounds.width, height: 16))
            dirty.append(NSRect(x: c.x - 8, y: 0, width: 16, height: bounds.height))
            let s = labelSize(runs: labelRuns(d.result.width, d.result.height))
            let off = DesignTokens.Metrics.labelOffset
            dirty.append(NSRect(x: c.x - off - s.width - 8, y: c.y - off - s.height - 8,
                                width: 2 * (off + s.width + 8), height: 2 * (off + s.height + 8)))
        }
        if let t = toast {
            let c = local(t.at)
            dirty.append(NSRect(x: c.x - 200, y: c.y - 40, width: 400, height: 80))
        }
        if let p = crosshair {
            let c = local(p)
            dirty.append(NSRect(x: 0, y: c.y - 8, width: bounds.width, height: 16))
            dirty.append(NSRect(x: c.x - 8, y: 0, width: 16, height: bounds.height))
            dirty.append(NSRect(x: c.x - 200, y: c.y - 60, width: 400, height: 120))
        }
        if let l = loupe {
            // the loupe, the label under it, and the guide preview strip it follows
            dirty.append(loupeRect(cursor: local(l.cursor), bounds: bounds).insetBy(dx: -40, dy: -40))
        }
        for r in lastDirty + dirty { setNeedsDisplay(r) }
        lastDirty = dirty
    }

    private func invalidate(from old: Scene, to new: Scene) {
        func boxes(_ s: Scene) -> [NSRect] {
            var out: [NSRect] = []
            for a in s.areas { out.append(local(a.rect).insetBy(dx: -24, dy: -40)) }
            for g in s.guides {
                let p = localPosition(g.axis, g.position)
                out.append(g.axis == .vertical ? NSRect(x: p - 8, y: 0, width: 16, height: bounds.height)
                                               : NSRect(x: 0, y: p - 8, width: bounds.width, height: 16))
            }
            for g in s.gaps {
                let lo = localPosition(g.axis, g.from), hi = localPosition(g.axis, g.to)
                let c = localPosition(g.axis == .vertical ? .horizontal : .vertical, g.cross)
                out.append(g.axis == .vertical ? NSRect(x: lo, y: c - 20, width: hi - lo, height: 40)
                                               : NSRect(x: c - 60, y: lo, width: 120, height: hi - lo))
            }
            for h in s.held {
                let a = local(h.held.start), b = local(h.held.end)
                out.append(NSRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
                    .insetBy(dx: -60, dy: -20))
            }
            if s.chip != nil { out.append(NSRect(x: bounds.midX - 200, y: 0, width: 400, height: 80)) }
            if let p = s.shot { out.append(local(p.rect).insetBy(dx: -p.padding - 8, dy: -p.padding - 8)) }
            return out
        }
        // Small scenes: redraw every box of both. Cheap next to a full-panel redraw.
        for r in boxes(old) + boxes(new) { setNeedsDisplay(r.intersection(bounds)) }
    }

    /// Where an area's size label goes: centred under it, or above it near the bottom edge.
    func areaLabelRect(_ a: LogicalRect, ratio: String? = nil) -> CGRect {
        let r = local(a)
        let s = labelSize(runs: sizeRuns(width: a.size.width, height: a.size.height, unit: units, ratio: ratio))
        var y = r.maxY + 8
        if y + s.height > bounds.maxY - DesignTokens.Metrics.edgeMargin { y = r.minY - 8 - s.height }
        return CGRect(x: r.midX - s.width / 2, y: y, width: s.width, height: s.height)
    }

    /// A picture of `region` (view points): the captured pixels with everything
    /// drawn on top, at the display's full resolution. Live parts (cursor
    /// label, loupe, toast, crosshair) should be cleared by the caller first.
    func export(region: NSRect) -> CGImage? {
        guard let image else { return nil }
        let s = Double(image.width) / bounds.width
        let px = CGRect(x: region.minX * s, y: region.minY * s, width: region.width * s, height: region.height * s)
            .integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard !px.isEmpty, let crop = image.cropping(to: px),
              let rep = bitmapImageRepForCachingDisplay(in: region) else { return nil }
        cacheDisplay(in: region, to: rep)
        guard let ctx = CGContext(data: nil, width: crop.width, height: crop.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let full = CGRect(x: 0, y: 0, width: crop.width, height: crop.height)
        ctx.interpolationQuality = .high
        ctx.draw(crop, in: full)
        if let drawn = rep.cgImage { ctx.draw(drawn, in: full) }
        return ctx.makeImage()
    }

    // MARK: drawing (order: fills → guides → lines → handles → labels → toast/chips)

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        var style = OverlayStyle()
        style.measure = measureColor
        style.crosshair = measureColor
        style.guide = guideColor
        style.scale = window.map { Double($0.backingScaleFactor) } ?? display.scale
        style.increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        style.reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency

        // fills and outlines
        for a in scene.areas {
            drawArea(in: ctx, rect: local(a.rect), state: a.state, style: style)
        }
        if let p = scene.shot {
            drawScreenshotRegion(in: ctx, rect: local(p.rect), padding: p.padding, style: style)
        }
        for a in scene.areas where a.indicators {
            drawSizeIndicators(in: ctx, rect: local(a.rect), style: style)
        }
        // guides
        for g in scene.guides {
            let p = localPosition(g.axis, g.position)
            let extent = 0...Double(g.axis == .vertical ? bounds.height : bounds.width)
            drawGuide(in: ctx, axis: g.axis == .vertical ? .vertical : .horizontal, position: p,
                      extent: extent, state: g.state, style: style)
            if let sp = g.snapPoint { drawSnapDot(in: ctx, at: local(sp), color: style.guide, style: style) }
        }
        // lines
        for h in scene.held {
            drawMeasuringLine(in: ctx, from: local(h.held.start), to: local(h.held.end), style: style)
        }
        if let d = distance {
            let r = d.result
            let c = local(r.cursor)
            let left = local(LogicalPoint(x: r.left, y: r.cursor.y)).x
            let right = local(LogicalPoint(x: r.right, y: r.cursor.y)).x
            let top = local(LogicalPoint(x: r.cursor.x, y: r.top)).y
            let bottom = local(LogicalPoint(x: r.cursor.x, y: r.bottom)).y
            drawMeasuringLine(in: ctx, from: CGPoint(x: left, y: c.y), to: CGPoint(x: right, y: c.y),
                              style: style, capStart: r.hitLeft, capEnd: r.hitRight)
            drawMeasuringLine(in: ctx, from: CGPoint(x: c.x, y: top), to: CGPoint(x: c.x, y: bottom),
                              style: style, capStart: r.hitTop, capEnd: r.hitBottom)
        }
        if let p = crosshair {
            drawCrosshair(in: ctx, at: local(p), bounds: bounds, style: style)
        }
        // handles
        for a in scene.areas where a.state == .selected {
            drawHandles(in: ctx, rect: local(a.rect), style: style)
        }
        // labels
        for g in scene.gaps {
            drawGuideDistance(in: ctx, axis: g.axis == .vertical ? .vertical : .horizontal,
                              from: localPosition(g.axis, g.from), to: localPosition(g.axis, g.to),
                              at: localPosition(g.axis == .vertical ? .horizontal : .vertical, g.cross),
                              unit: units, appearance: g.appearance, style: style)
        }
        for h in scene.held {
            let a = local(h.held.start), b = local(h.held.end)
            let runs = valueRuns(h.held.length, unit: units)
            drawLabel(in: ctx, runs: runs, centeredAt: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2),
                      appearance: h.appearance, style: style)
        }
        for a in scene.areas {
            guard let appearance = a.label else { continue }
            let runs = sizeRuns(width: a.rect.size.width, height: a.rect.size.height, unit: units, ratio: a.ratio)
            let lr = areaLabelRect(a.rect, ratio: a.ratio)
            drawLabel(in: ctx, runs: runs, centeredAt: CGPoint(x: lr.midX, y: lr.midY), appearance: appearance,
                      style: style, selected: a.state == .selected)
        }
        if let d = distance {
            drawCursorLabel(in: ctx, runs: labelRuns(d.result.width, d.result.height), cursor: local(d.result.cursor),
                            bounds: bounds, appearance: d.appearance, style: style)
        }
        // loupe, then its position label
        if let l = loupe, let image {
            let r = loupeRect(cursor: local(l.cursor), bounds: bounds)
            drawLoupe(in: ctx, image: image, imageScale: Double(image.width) / bounds.width, focus: local(l.focus),
                      rect: r, lines: l.lines.map { ($0.axis == .vertical ? .vertical : .horizontal, localPosition($0.axis, $0.position)) },
                      snapped: l.snapped, style: style)
            var runs: [LabelRun] = []
            if let x = l.x { runs += [LabelRun("x ", .muted), LabelRun(units.text(localPosition(.vertical, x)), .primary)] }
            if let y = l.y { runs += [LabelRun(runs.isEmpty ? "y " : "  y ", .muted), LabelRun(units.text(localPosition(.horizontal, y)), .primary)] }
            if let s = units.suffix { runs.append(LabelRun(" \(s)", .muted)) }
            let below = r.maxY + 16 + DesignTokens.Metrics.labelHeight / 2 <= bounds.maxY
            drawLabel(in: ctx, runs: runs, centeredAt: CGPoint(x: r.midX, y: below ? r.maxY + 16 : r.minY - 16),
                      appearance: .dark, style: style)
        }
        // toast and chips
        if let h = hints {
            drawHintCard(in: ctx, rows: h.rows, origin: local(h.origin), style: style)
        }
        if let chip = scene.chip {
            drawChip(in: ctx, text: chip, centeredAt: CGPoint(x: bounds.midX, y: 40), style: style)
        }
        if let t = toast {
            drawToast(in: ctx, text: t.text, centeredAt: local(t.at), appearance: t.appearance, style: style)
        }
    }
}
#endif
