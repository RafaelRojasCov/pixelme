/// Runs the measuring overlay: capture → panels on every display → measure under
/// the cursor → keys → close. Action names match the action catalogue in
/// replica/architecture.md.
///
/// The rules live in `OverlayModel` (Core, tested); this class turns mouse and
/// keys into model inputs, carries out the model's effects, and hands each
/// display's view the part of the model it shows.

#if os(macOS)
import AppKit
import PixelMeCore
import PixelMeUI

@MainActor
final class OverlayCoordinator {

    private(set) var isActive = false
    private var isActivating = false
    /// Bumped on every activate/deactivate so a late capture can't reopen a closed overlay.
    private var generation = 0

    private var panels: [UInt32: OverlayPanel] = [:]
    private var frames: [UInt32: LumaBuffer] = [:]
    private var monitor: Any?
    private var toastTimer: Timer?
    private var lastAnnouncement = Date.distantPast
    /// Areas, guides and held lines survive closing the overlay; only Clear All removes them.
    private(set) var model = OverlayModel()
    /// Label contrast per item, read once from the frame the item was measured on.
    private var labelLooks: [UUID: LabelAppearance] = [:]
    /// The pointer currently shown, so it's only changed when it needs to be.
    private var pointer: NSCursor?
    /// Settings, read each time the overlay opens.
    private(set) var prefs = Prefs.current

    private let capture = DisplayCapture()
    private let watchdog: Watchdog

    /// Called when capture fails (no permission, ...), so the app can explain.
    var onError: ((Error) -> Void)?

    var tolerance: Tolerance {
        get { Tolerance(rawValue: UserDefaults.standard.integer(forKey: PrefKey.tolerance)) ?? .medium }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: PrefKey.tolerance) }
    }

    init(watchdog: Watchdog) {
        self.watchdog = watchdog
        if UserDefaults.standard.object(forKey: PrefKey.tolerance) == nil { tolerance = .medium }
    }

    // MARK: activate / deactivate

    func toggle() { isActive || isActivating ? deactivate() : activate() }

    func activate() {
        guard !isActive, !isActivating else { return }
        isActivating = true
        prefs = Prefs.current
        generation += 1
        let gen = generation
        let screens = NSScreen.screens
        let displays = screens.map(\.displayInfo)
        let started = Date()
        Task { @MainActor in
            do {
                let (shots, images, timing) = try await capture.captureAll(displays: displays)
                guard gen == generation else { return }   // closed while capturing
                isActivating = false
                present(screens: screens, frames: shots, images: images)
                DiagnosticsLog.write(String(format: "overlay ready in %.0f ms on %d display(s): %@",
                                            Date().timeIntervalSince(started) * 1000, shots.count, timing.description))
            } catch {
                guard gen == generation else { return }
                isActivating = false
                onError?(error)
            }
        }
    }

    private func present(screens: [NSScreen], frames: [UInt32: LumaBuffer], images: [UInt32: CGImage]) {
        self.frames = frames
        for screen in screens {
            guard let frame = frames[screen.displayID] else { continue }
            let panel = OverlayPanel(screen: screen, display: frame.display)
            panel.overlayView.showUnits = prefs.showUnits
            panel.overlayView.measureColor = prefs.measureColor
            panel.overlayView.guideColor = prefs.guideColor
            panel.overlayView.image = images[screen.displayID]
            panel.orderFrontRegardless()
            panels[screen.displayID] = panel
        }
        isActive = true
        watchdog.arm()
        model.tolerance = tolerance
        monitor = NSEvent.addLocalMonitorForEvents(matching: [
            .mouseMoved, .keyDown, .keyUp, .flagsChanged,
            .leftMouseDown, .leftMouseDragged, .leftMouseUp,
            .rightMouseDown, .rightMouseDragged, .rightMouseUp,
        ]) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
        NSCursor.crosshair.push()
        send(.move(mouseLocation()))
    }

    func deactivate() {
        generation += 1
        isActivating = false
        guard isActive else { return }
        isActive = false
        watchdog.disarm()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        toastTimer?.invalidate()
        NSCursor.pop()
        pointer = nil
        for panel in panels.values { panel.orderOut(nil) }
        panels = [:]
        frames = [:]     // a 5K frame is ~15 MB of luma; don't keep it
        model.drag = nil
        model.selection = nil
        model.mode = .measure
        model.distance = nil
        model.guidePreview = nil
    }

    /// Menu "Clear All" works whether or not the overlay is up.
    func clearAll() {
        let effects = model.apply(.clearAll, pixels: lookup)
        labelLooks = [:]
        if isActive { perform(effects); render() }
    }

    var hasMeasurements: Bool { !model.isEmpty }

    // MARK: events

    private func handle(_ event: NSEvent) -> NSEvent? {
        let p = mouseLocation()
        let raw = event.modifierFlags.contains(.command)
        switch event.type {
        case .mouseMoved:
            send(.move(p))
        case .leftMouseDown:
            send(.press(p, raw: raw))
        case .rightMouseDown:
            send(.press(p, raw: true))
        case .leftMouseDragged:
            send(.drag(p, raw: raw))
        case .rightMouseDragged:
            send(.drag(p, raw: true))
        case .leftMouseUp:
            send(.release(p, raw: raw))
        case .rightMouseUp:
            send(.release(p, raw: true))
        case .flagsChanged:
            let shift = event.modifierFlags.contains(.shift)
            if shift != model.shift { send(.shift(shift)) }
        case .keyUp:
            if event.keyCode == KeyCode.space { send(.space(false)) }
        case .keyDown:
            if event.keyCode == KeyCode.space {
                if !event.isARepeat { send(.space(true)) }
                return nil
            }
            if let input = input(for: event) { send(input) }
            // every other key is swallowed: typing must not leak into other apps
        default:
            return event
        }
        return nil
    }

    /// Keys from the action catalogue (replica/architecture.md), by key code so
    /// they work on any keyboard layout's physical positions.
    private func input(for event: NSEvent) -> OverlayInput? {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch (event.keyCode, flags) {
        // Keep in step with ShortcutCatalog, which shows these to the user.
        case (KeyCode.escape, _): return .escape
        case (KeyCode.c, .command): return .copy
        case (KeyCode.delete, .command): return .clearAll
        case (KeyCode.delete, []), (KeyCode.forwardDelete, []): return .delete
        case (KeyCode.h, []): return .holdHorizontal
        case (KeyCode.v, []): return .holdVertical
        case (KeyCode.g, []): return .guideTool
        case (KeyCode.tab, []): return .toggleGuideAxis
        case (KeyCode.toleranceDown, []): return .toleranceDown   // [ on US, ´ on Spanish
        case (KeyCode.toleranceUp, []): return .toleranceUp       // ] on US, + on Spanish
        case (KeyCode.c, []): return .screenshot(save: false)
        case (KeyCode.s, []): return .screenshot(save: true)
        case (KeyCode.left, let f) where f.isSubset(of: .shift): return .nudge(dx: f.isEmpty ? -1 : -10, dy: 0)
        case (KeyCode.right, let f) where f.isSubset(of: .shift): return .nudge(dx: f.isEmpty ? 1 : 10, dy: 0)
        case (KeyCode.up, let f) where f.isSubset(of: .shift): return .nudge(dx: 0, dy: f.isEmpty ? -1 : -10)
        case (KeyCode.down, let f) where f.isSubset(of: .shift): return .nudge(dx: 0, dy: f.isEmpty ? 1 : 10)
        default: return nil
        }
    }

    private var lookup: PixelLookup {
        { [frames] p in frames.values.first { $0.display.contains(p) } }
    }

    private func send(_ input: OverlayInput) {
        let effects = model.apply(input, pixels: lookup)
        perform(effects)
        if isActive { render() }
    }

    private func perform(_ effects: [OverlayEffect]) {
        for e in effects {
            switch e {
            case .close:
                deactivate()
            case .copy(let text):
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                announce("Copied \(text.replacingOccurrences(of: "×", with: "by"))", force: true)
            case .toast(let text):
                showToast(text)
            case .toleranceChanged(let t):
                tolerance = t
            case .screenshot(let id, let save):
                screenshot(id, save: save)
            }
        }
    }

    private func mouseLocation() -> LogicalPoint {
        let m = NSEvent.mouseLocation
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return ScreenSpace.topLeft(fromAppKit: LogicalPoint(x: m.x, y: m.y), primaryHeight: primaryHeight)
    }

    // MARK: screenshots (C copies, S saves to the Desktop)

    private func screenshot(_ id: UUID, save: Bool) {
        guard let area = model.areas.first(where: { $0.id == id }), let panel = panels[area.displayID] else { return }
        let view = panel.overlayView
        // Draw the area as a finished measurement: no handles, size label on.
        var scene = view.scene
        let look = frames[area.displayID].map { labelLook(id, for: area.rect, in: $0) } ?? .dark
        if let i = scene.areas.firstIndex(where: { $0.rect == area.rect }) {
            scene.areas[i].state = area.snapped ? .snapped : .raw
            scene.areas[i].label = look
        }
        let (distance, toast, loupe, crosshair) = (view.distance, view.toast, view.loupe, view.crosshair)
        view.distance = nil; view.toast = nil; view.loupe = nil; view.crosshair = nil
        scene.chip = nil
        view.scene = scene

        let pad = DesignTokens.Metrics.screenshotPadding
        let r = view.bounds.intersection(view.areaLabelRect(area.rect)
            .union(CGRect(x: area.rect.minX - view.display.frame.minX, y: area.rect.minY - view.display.frame.minY,
                          width: area.rect.size.width, height: area.rect.size.height))
            .insetBy(dx: -pad, dy: -pad).integral)
        let picture = view.export(region: r)

        view.distance = distance; view.toast = toast; view.loupe = loupe; view.crosshair = crosshair
        render()

        guard let picture, let png = NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:]) else {
            showToast("Couldn't make the picture")
            return
        }
        if save {
            let folder = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
            let url = folder.appendingPathComponent("PixelMe \(f.string(from: Date())).png")
            do {
                try png.write(to: url)
                showToast("Saved to Desktop")
                DiagnosticsLog.write("screenshot saved: \(url.lastPathComponent) \(picture.width)×\(picture.height) px")
            } catch {
                showToast("Couldn't save: \(error.localizedDescription)")
            }
        } else {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(png, forType: .png)
            showToast("Picture copied")
        }
    }

    // MARK: render: model → each display's view

    private func render() {
        updatePointer()
        let cursor = model.cursor
        for (id, panel) in panels {
            guard let frame = frames[id] else { continue }
            let view = panel.overlayView
            let here = cursor.map(frame.display.contains) ?? false

            // crosshair replaces the live distance while ⇧ is held
            view.crosshair = here ? model.crosshairAt?.point : nil

            // live distance
            if here, !model.crosshair, let r = model.distance {
                view.distance = .init(result: r, appearance: look(near: r.cursor, w: r.width, h: r.height, in: frame))
                if !panel.isKeyWindow { panel.makeKey() }
                announce(spoken(r))
            } else {
                view.distance = nil
            }
            if here, !panel.isKeyWindow { panel.makeKey() }

            var scene = OverlayView.Scene()
            for a in model.areas where a.displayID == id {
                let selected = model.selection == a.id
                let editing = model.areaEdit?.id == a.id
                scene.areas.append(.init(rect: a.rect,
                                         state: selected ? .selected : (a.snapped ? .snapped : .raw),
                                         label: selected ? (editing ? look(below: a.rect, in: frame) : labelLook(a.id, for: a.rect, in: frame)) : nil,
                                         ratio: ratio(a.rect),
                                         indicators: prefs.showSizeIndicators && selected))
            }
            if here, let d = model.drag {
                scene.areas.append(.init(rect: d.rect, state: .dragging,
                                         label: look(below: d.rect, in: frame),
                                         ratio: ratio(d.rect), indicators: prefs.showSizeIndicators))
            }
            for g in model.guides where g.displayID == id {
                scene.guides.append(.init(axis: g.axis, position: g.position,
                                          state: model.selection == g.id ? .selected
                                              : (model.hover == g.id || model.guideDrag?.id == g.id ? .hover : .placed),
                                          snapPoint: nil))
            }
            if here, let p = model.guidePreview, let c = cursor {
                let snap = p.kind == .free ? nil
                    : (p.axis == .vertical ? LogicalPoint(x: p.position, y: c.y) : LogicalPoint(x: c.x, y: p.position))
                scene.guides.append(.init(axis: p.axis, position: p.position,
                                          state: p.kind == .midpoint ? .midpoint : .placing, snapPoint: snap))
            }
            for axis in [GuideAxis.vertical, .horizontal] {
                let cross = axis == .vertical ? frame.display.frame.minY + 60 : frame.display.frame.minX + 80
                for gap in GuideSnapper.gaps(model.guides, axis: axis, displayID: id) {
                    scene.gaps.append(.init(axis: axis, from: gap.from, to: gap.to, cross: cross, appearance: .dark))
                }
            }
            // A selected guide: its distance to both screen edges.
            if let sel = model.selection, let g = model.guides.first(where: { $0.id == sel && $0.displayID == id }) {
                let f = frame.display.frame
                let (lo, hi, cross) = g.axis == .vertical ? (f.minX, f.maxX, f.minY + 100) : (f.minY, f.maxY, f.minX + 140)
                if g.position > lo { scene.gaps.append(.init(axis: g.axis, from: lo, to: g.position, cross: cross, appearance: .dark)) }
                if g.position < hi { scene.gaps.append(.init(axis: g.axis, from: g.position, to: hi, cross: cross, appearance: .dark)) }
            }
            for h in model.held where h.displayID == id {
                let mid = LogicalPoint(x: (h.start.x + h.end.x) / 2, y: (h.start.y + h.end.y) / 2)
                scene.held.append(.init(held: h, appearance: labelLooks[h.id] ?? remember(h.id, look(near: mid, w: h.length, h: 0, in: frame))))
            }
            // Loupe while placing a guide, centred on where the guide would land.
            if here, let p = model.guidePreview, let c = cursor {
                let focus = p.axis == .vertical ? LogicalPoint(x: p.position, y: c.y) : LogicalPoint(x: c.x, y: p.position)
                view.loupe = .init(cursor: c, focus: focus, lines: [.init(axis: p.axis, position: p.position)],
                                   snapped: p.kind != .free,
                                   x: p.axis == .vertical ? p.position : nil, y: p.axis == .horizontal ? p.position : nil)
            } else if here, let ch = model.crosshairAt, let c = cursor {
                view.loupe = .init(cursor: c, focus: ch.point,
                                   lines: [.init(axis: .vertical, position: ch.x.position),
                                           .init(axis: .horizontal, position: ch.y.position)],
                                   snapped: ch.snapped, x: ch.x.position, y: ch.y.position)
            } else {
                view.loupe = nil
            }
            if here, case .guide(let axis) = model.mode {
                scene.chip = axis == .vertical ? "Vertical guide · Tab for horizontal" : "Horizontal guide · Tab for vertical"
            }
            view.scene = scene
        }
    }

    /// Over a guide a press would grab (or while dragging one): arrows along the
    /// direction it moves. Everywhere else: the crosshair pointer.
    private func updatePointer() {
        let id = model.guideDrag?.id ?? model.hover
        let wanted: NSCursor
        if let id, let g = model.guides.first(where: { $0.id == id }) {
            wanted = g.axis == .vertical ? .resizeLeftRight : .resizeUpDown
        } else if let e = model.areaEdit {
            switch e.kind {
            case .move: wanted = .closedHand
            case .resize(let h): wanted = resizePointer(h)
            }
        } else if let h = model.hoverArea {
            switch h {
            case .move: wanted = .openHand
            case .resize(let handle): wanted = resizePointer(handle)
            }
        } else {
            wanted = .crosshair
        }
        guard wanted !== pointer else { return }
        wanted.set()
        pointer = wanted
    }

    private func resizePointer(_ h: AreaHandle) -> NSCursor {
        if #available(macOS 15.0, *) {
            let pos: NSCursor.FrameResizePosition
            switch h {
            case .topLeft: pos = .topLeft
            case .top: pos = .top
            case .topRight: pos = .topRight
            case .right: pos = .right
            case .bottomRight: pos = .bottomRight
            case .bottom: pos = .bottom
            case .bottomLeft: pos = .bottomLeft
            case .left: pos = .left
            }
            return NSCursor.frameResize(position: pos, directions: .all)
        }
        if h.horizontalOnly { return .resizeLeftRight }
        if h.verticalOnly { return .resizeUpDown }
        return .crosshair
    }

    private func ratio(_ r: LogicalRect) -> String? {
        prefs.showAspectRatio ? AreaGeometry.aspectRatio(width: r.size.width, height: r.size.height) : nil
    }

    /// Auto contrast: read the pixels where a cursor label will sit.
    private func look(near p: LogicalPoint, w: Double, h: Double, in frame: LumaBuffer) -> LabelAppearance {
        let s = labelSize(runs: sizeRuns(width: w, height: h))
        let off = DesignTokens.Metrics.labelOffset
        let probe = LogicalRect(x: p.x + off, y: p.y + off, width: s.width, height: s.height)
        guard let lum = frame.averageLuminance(in: probe) else { return .dark }
        return prefs.label(forLuminance: lum)
    }

    /// Auto contrast for the label under an area box.
    private func look(below r: LogicalRect, in frame: LumaBuffer) -> LabelAppearance {
        let s = labelSize(runs: sizeRuns(width: r.size.width, height: r.size.height))
        let probe = LogicalRect(x: r.midX - s.width / 2, y: r.maxY + 8, width: s.width, height: s.height)
        guard let lum = frame.averageLuminance(in: probe) else { return .dark }
        return prefs.label(forLuminance: lum)
    }

    private func labelLook(_ id: UUID, for r: LogicalRect, in frame: LumaBuffer) -> LabelAppearance {
        labelLooks[id] ?? remember(id, look(below: r, in: frame))
    }

    private func remember(_ id: UUID, _ a: LabelAppearance) -> LabelAppearance {
        labelLooks[id] = a
        return a
    }

    // MARK: toast

    private func showToast(_ text: String) {
        let p = mouseLocation()
        let at = LogicalPoint(x: p.x, y: p.y - 36)
        for (id, panel) in panels {
            guard let frame = frames[id], frame.display.contains(p) else { panel.overlayView.toast = nil; continue }
            let lum = frame.averageLuminance(in: LogicalRect(x: at.x - 80, y: at.y - 14, width: 160, height: 28)) ?? 1
            panel.overlayView.toast = .init(text: text, at: at,
                                            appearance: prefs.label(forLuminance: lum))
        }
        toastTimer?.invalidate()
        toastTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.panels.values.forEach { $0.overlayView.toast = nil }
            }
        }
    }

    // MARK: VoiceOver

    private func spoken(_ r: DistanceResult) -> String {
        "Width \(MeasureFormat.points(r.width)) points, height \(MeasureFormat.points(r.height)) points"
    }

    /// At most two announcements a second while the cursor moves.
    private func announce(_ text: String, force: Bool = false) {
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        guard force || Date().timeIntervalSince(lastAnnouncement) > 0.5 else { return }
        lastAnnouncement = Date()
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: text,
            .priority: NSAccessibilityPriorityLevel.medium.rawValue,
        ])
    }
}

#endif
