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

    init(screen: NSScreen, display: DisplayInfo) {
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
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class OverlayView: NSView {

    struct Distance {
        var result: DistanceResult
        var appearance: LabelAppearance
    }

    struct Toast {
        var text: String
        var at: LogicalPoint   // global
        var appearance: LabelAppearance
    }

    let display: DisplayInfo
    var showUnits = true

    var distance: Distance? { didSet { invalidate() } }
    var toast: Toast? { didSet { invalidate() } }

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

    private func labelRuns(_ r: DistanceResult) -> [LabelRun] {
        sizeRuns(width: r.width, height: r.height, units: showUnits)
    }

    /// Only redraw the strips and labels that changed, not the whole 5K panel.
    private func invalidate() {
        var dirty: [NSRect] = []
        if let d = distance {
            let c = local(d.result.cursor)
            dirty.append(NSRect(x: 0, y: c.y - 8, width: bounds.width, height: 16))
            dirty.append(NSRect(x: c.x - 8, y: 0, width: 16, height: bounds.height))
            let s = labelSize(runs: labelRuns(d.result))
            let off = DesignTokens.Metrics.labelOffset
            dirty.append(NSRect(x: c.x - off - s.width - 8, y: c.y - off - s.height - 8,
                                width: 2 * (off + s.width + 8), height: 2 * (off + s.height + 8)))
        }
        if let t = toast {
            let c = local(t.at)
            dirty.append(NSRect(x: c.x - 200, y: c.y - 40, width: 400, height: 80))
        }
        for r in lastDirty + dirty { setNeedsDisplay(r) }
        lastDirty = dirty
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        var style = OverlayStyle()
        style.scale = window.map { Double($0.backingScaleFactor) } ?? display.scale
        style.increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        style.reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency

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
            drawCursorLabel(in: ctx, runs: labelRuns(r), cursor: c, bounds: bounds,
                            appearance: d.appearance, style: style)
        }
        if let t = toast {
            drawToast(in: ctx, text: t.text, centeredAt: local(t.at), appearance: t.appearance, style: style)
        }
    }
}
#endif
