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
    /// Measurements left on screen after the overlay closes (Keep measurements on screen).
    private var backgroundPanels: [UInt32: OverlayPanel] = [:]
    private let sessionStore = MeasurementSessionStore.standard
    /// ⌥ held: C / S do the opposite of the margin setting, and the outline shows it.
    private var optionHeld = false
    /// The key tips card moves to the other bottom corner when the pointer comes near it.
    private var hintsOnLeft = false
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
        closeBackground()
        self.frames = frames
        for screen in screens {
            guard let frame = frames[screen.displayID] else { continue }
            let panel = OverlayPanel(screen: screen, display: frame.display)
            panel.overlayView.units = prefs.units(scale: frame.display.scale)
            panel.overlayView.measureColor = prefs.measureColor
            panel.overlayView.guideColor = prefs.guideColor
            panel.overlayView.image = images[screen.displayID]
            panel.orderFrontRegardless()
            panels[screen.displayID] = panel
        }
        isActive = true
        watchdog.arm()
        model.tolerance = tolerance
        model.unit = prefs.unit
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
        model.areaEdit = nil
        model.guideDrag = nil
        model.shift = false
        model.space = false
        optionHeld = false
        saveSession()
        showBackground()
    }

    /// Menu "Clear All" works whether or not the overlay is up.
    func clearAll() {
        let effects = model.apply(.clearAll, pixels: lookup)
        labelLooks = [:]
        closeBackground()
        saveSession()
        if isActive { perform(effects); render() }
    }

    // MARK: session and background

    /// At launch: bring back the last session (if that setting is on) and show it.
    func restoreSession() {
        prefs = Prefs.current
        guard prefs.restoreSession else { sessionStore.clear(); return }
        let ids = Set(NSScreen.screens.map(\.displayID))
        let saved = sessionStore.load().keeping(displays: ids)
        guard !saved.isEmpty else { return }
        model.restore(saved)
        DiagnosticsLog.write("restored \(saved.areas.count) areas, \(saved.guides.count) guides, \(saved.held.count) lines")
        showBackground()
    }

    /// Saved on close, Clear All and quit; with the setting off, nothing is kept.
    func saveSession() {
        guard Prefs.current.restoreSession else { sessionStore.clear(); return }
        do { try sessionStore.save(model.session) } catch { DiagnosticsLog.write("session not saved: \(error)") }
    }

    /// Show what was measured over other apps, click-through, until cleared or the overlay reopens.
    private func showBackground() {
        closeBackground()
        guard Prefs.current.backgroundMode, !model.isEmpty else { return }
        for screen in NSScreen.screens {
            let display = screen.displayInfo
            let scene = makeScene(display.id, display: display, frame: nil, here: false)
            guard !(scene.areas.isEmpty && scene.guides.isEmpty && scene.held.isEmpty) else { continue }
            let panel = OverlayPanel(screen: screen, display: display, interactive: false)
            panel.overlayView.units = prefs.units(scale: display.scale)
            panel.overlayView.measureColor = prefs.measureColor
            panel.overlayView.guideColor = prefs.guideColor
            panel.overlayView.scene = scene
            panel.orderFrontRegardless()
            backgroundPanels[display.id] = panel
        }
    }

    func closeBackground() {
        for p in backgroundPanels.values { p.orderOut(nil) }
        backgroundPanels = [:]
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
            let option = event.modifierFlags.contains(.option)
            if option != optionHeld { optionHeld = option; render() }
            let shift = event.modifierFlags.contains(.shift)
            if shift != model.shift { send(.shift(shift)) }
        case .keyUp:
            if event.keyCode == KeyCode.space { send(.space(false)) }
        case .keyDown:
            if event.keyCode == KeyCode.space {
                if !event.isARepeat { send(.space(true)) }
                return nil
            }
            if event.characters == "?" {          // any layout: whatever key types "?"
                prefs.showHints.toggle()
                UserDefaults.standard.set(prefs.showHints, forKey: PrefKey.showHints)
                render()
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
        case (KeyCode.c, []), (KeyCode.c, .option): return .screenshot(save: false)
        case (KeyCode.s, []), (KeyCode.s, .option): return .screenshot(save: true)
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
        view.distance = nil; view.toast = nil; view.loupe = nil; view.crosshair = nil; view.hints = nil
        scene.chip = nil
        scene.shot = nil       // the ⌥ outline is a preview, not part of the picture
        view.scene = scene

        let pad = shotPadding
        let r = view.bounds.intersection(view.areaLabelRect(area.rect)
            .union(CGRect(x: area.rect.minX - view.display.frame.minX, y: area.rect.minY - view.display.frame.minY,
                          width: area.rect.size.width, height: area.rect.size.height))
            .insetBy(dx: -pad, dy: -pad).integral)
        let picture = view.export(region: r)

        view.distance = distance; view.toast = toast; view.loupe = loupe; view.crosshair = crosshair
        render()

        guard let full = picture else {
            showToast("Couldn't make the picture")
            return
        }
        let finished = prefs.screenshotDownscale ? downscaled(full, toPoints: r.size) : full
        guard let png = NSBitmapImageRep(cgImage: finished).representation(using: .png, properties: [:]) else {
            showToast("Couldn't make the picture")
            return
        }
        if prefs.screenshotSound { NSSound(named: "Tink")?.play() }
        if save {
            let folder = prefs.screenshotFolder
                ?? FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
            let url = folder.appendingPathComponent("PixelMe \(f.string(from: Date())).png")
            do {
                try png.write(to: url)
                showToast("Saved to \(FileManager.default.displayName(atPath: folder.path))")
                DiagnosticsLog.write("screenshot saved: \(url.lastPathComponent) \(finished.width)×\(finished.height) px")
            } catch {
                showToast("Couldn't save: \(error.localizedDescription)")
            }
        } else {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(png, forType: .png)
            showToast("Picture copied")
        }
    }

    // MARK: key tips

    /// The card's lines for the current tool, keys as typed on this Mac's layout.
    private func hintRows() -> [HintRow] {
        func key(_ code: UInt16, _ fallback: String) -> String {
            KeyboardLayout.character(code, fallback: fallback).uppercased()
        }
        let precision = HintRow(keys: [key(KeyCode.toleranceDown, "["), key(KeyCode.toleranceUp, "]")],
                                action: "Edge precision", detail: model.tolerance.label.capitalized)
        let hide = HintRow(keys: ["?"], action: "Hide these tips")
        switch model.mode {
        case .guide(let axis):
            let vertical = axis == .vertical
            return [
                HintRow(keys: ["Click"], action: vertical ? "Place a vertical guide" : "Place a horizontal guide"),
                HintRow(keys: ["Tab"], action: vertical ? "Switch to horizontal guides" : "Switch to vertical guides"),
                HintRow(keys: ["Drag"], action: "Move a placed guide"),
                HintRow(keys: [key(KeyCode.g, "G"), "Esc"], action: "Back to measuring"),
                precision, hide,
            ]
        case .measure:
            return [
                HintRow(keys: [key(KeyCode.g, "G")], action: "Guides: click to place"),
                HintRow(keys: ["⇧"], action: "Hold for the crosshair"),
                HintRow(keys: [key(KeyCode.h, "H"), key(KeyCode.v, "V")], action: "Pin the horizontal / vertical distance"),
                HintRow(keys: ["Drag"], action: "Measure an area"),
                precision, hide,
            ]
        }
    }

    /// Bottom right of the display, or bottom left while the pointer is near it.
    /// Kept inside the area the Dock and menu bar leave free, wherever the Dock is.
    private func hints(on display: DisplayInfo, cursor c: LogicalPoint) -> OverlayView.Hints {
        let rows = hintRows()
        let size = hintCardSize(rows: rows)
        var f = display.frame
        if let screen = NSScreen.screens.first(where: { $0.displayID == display.id }) {
            let v = screen.visibleFrame
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            f = LogicalRect(x: v.minX, y: primaryHeight - v.maxY, width: v.width, height: v.height)
        }
        let m = DesignTokens.Metrics.hintMargin
        let w = Double(size.width), h = Double(size.height)
        func origin(_ left: Bool) -> LogicalPoint {
            LogicalPoint(x: left ? f.minX + m : f.maxX - m - w, y: f.maxY - m - h)
        }
        func near(_ o: LogicalPoint) -> Bool {
            c.x > o.x - 60 && c.x < o.x + w + 60 && c.y > o.y - 60
        }
        if near(origin(hintsOnLeft)) { hintsOnLeft.toggle() }
        return .init(rows: rows, origin: origin(hintsOnLeft))
    }

    /// The margin C / S use now: the setting, flipped while ⌥ is held.
    private var shotPadding: Double {
        prefs.screenshotPadding != optionHeld ? DesignTokens.Metrics.screenshotPadding : 0
    }

    /// The picture at one pixel per point (the "1x" setting).
    private func downscaled(_ image: CGImage, toPoints size: CGSize) -> CGImage {
        let w = Int(size.width.rounded()), h = Int(size.height.rounded())
        guard w > 0, h > 0, image.width > w,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? image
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

            view.hints = here && prefs.showHints ? cursor.map { hints(on: frame.display, cursor: $0) } : nil
            var scene = makeScene(id, display: frame.display, frame: frame, here: here)
            if optionHeld, let sel = model.selection, let a = model.areas.first(where: { $0.id == sel && $0.displayID == id }) {
                scene.shot = .init(rect: a.rect, padding: shotPadding)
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
            view.scene = scene
        }
    }

    /// What one display shows: measurements, plus the in-progress drag, guide
    /// preview and mode chip when the pointer is on it. `frame` is nil for the
    /// background panels, which have no capture: labels then use the contrast
    /// remembered from when they were measured.
    private func makeScene(_ id: UInt32, display: DisplayInfo, frame: LumaBuffer?, here: Bool) -> OverlayView.Scene {
        let cursor = model.cursor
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
            let cross = axis == .vertical ? display.frame.minY + 60 : display.frame.minX + 80
            for gap in GuideSnapper.gaps(model.guides, axis: axis, displayID: id) {
                scene.gaps.append(.init(axis: axis, from: gap.from, to: gap.to, cross: cross, appearance: .dark))
            }
        }
        // A selected guide: its distance to both screen edges.
        if let sel = model.selection, let g = model.guides.first(where: { $0.id == sel && $0.displayID == id }) {
            let f = display.frame
            let (lo, hi, cross) = g.axis == .vertical ? (f.minX, f.maxX, f.minY + 100) : (f.minY, f.maxY, f.minX + 140)
            if g.position > lo { scene.gaps.append(.init(axis: g.axis, from: lo, to: g.position, cross: cross, appearance: .dark)) }
            if g.position < hi { scene.gaps.append(.init(axis: g.axis, from: g.position, to: hi, cross: cross, appearance: .dark)) }
        }
        for h in model.held where h.displayID == id {
            let mid = LogicalPoint(x: (h.start.x + h.end.x) / 2, y: (h.start.y + h.end.y) / 2)
            scene.held.append(.init(held: h, appearance: cachedLook(h.id, frame) { look(near: mid, w: h.length, h: 0, in: frame) }))
        }
        if here, case .guide(let axis) = model.mode {
            scene.chip = axis == .vertical ? "Vertical guide · Tab for horizontal" : "Horizontal guide · Tab for vertical"
        }
        return scene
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
    private func look(near p: LogicalPoint, w: Double, h: Double, in frame: LumaBuffer?) -> LabelAppearance {
        let s = labelSize(runs: sizeRuns(width: w, height: h))
        let off = DesignTokens.Metrics.labelOffset
        let probe = LogicalRect(x: p.x + off, y: p.y + off, width: s.width, height: s.height)
        return prefs.label(forLuminance: frame?.averageLuminance(in: probe))
    }

    /// Auto contrast for the label under an area box.
    private func look(below r: LogicalRect, in frame: LumaBuffer?) -> LabelAppearance {
        let s = labelSize(runs: sizeRuns(width: r.size.width, height: r.size.height))
        let probe = LogicalRect(x: r.midX - s.width / 2, y: r.maxY + 8, width: s.width, height: s.height)
        return prefs.label(forLuminance: frame?.averageLuminance(in: probe))
    }

    private func labelLook(_ id: UUID, for r: LogicalRect, in frame: LumaBuffer?) -> LabelAppearance {
        cachedLook(id, frame) { look(below: r, in: frame) }
    }

    /// A label's contrast is read once from the capture it was measured on and remembered.
    private func cachedLook(_ id: UUID, _ frame: LumaBuffer?, _ read: () -> LabelAppearance) -> LabelAppearance {
        if let known = labelLooks[id] { return known }
        let a = read()
        if frame != nil { labelLooks[id] = a }   // without a capture it's a guess: don't keep it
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
        let u = UnitDisplay(unit: prefs.unit, scale: lookup(r.cursor)?.scale ?? 2)
        return "Width \(u.text(r.width)) \(prefs.unit.spoken), height \(u.text(r.height)) \(prefs.unit.spoken)"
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
