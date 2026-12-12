/// Runs the measuring overlay: capture → panels on every display → measure under
/// the cursor → keys → close. Action names match the action catalogue in
/// replica/architecture.md.
///
/// Milestone 1 (vertical slice): activate, deactivate, measureDistance,
/// copyMeasurement, cancel, tolerance ±.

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
    private var current: DistanceResult?

    private let capture = DisplayCapture()
    private let watchdog: Watchdog

    /// Called when capture fails (no permission, ...), so the app can explain.
    var onError: ((Error) -> Void)?

    var tolerance: Tolerance {
        get { Tolerance(rawValue: UserDefaults.standard.integer(forKey: "app.pixelme.tolerance")) ?? .medium }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "app.pixelme.tolerance") }
    }

    init(watchdog: Watchdog) {
        self.watchdog = watchdog
        if UserDefaults.standard.object(forKey: "app.pixelme.tolerance") == nil { tolerance = .medium }
    }

    // MARK: activate / deactivate

    func toggle() { isActive || isActivating ? deactivate() : activate() }

    func activate() {
        guard !isActive, !isActivating else { return }
        isActivating = true
        generation += 1
        let gen = generation
        let screens = NSScreen.screens
        let displays = screens.map(\.displayInfo)
        let started = Date()
        Task { @MainActor in
            do {
                let shots = try await capture.captureAll(displays: displays)
                guard gen == generation else { return }   // closed while capturing
                isActivating = false
                present(screens: screens, frames: shots)
                DiagnosticsLog.write(String(format: "overlay ready in %.0f ms on %d display(s)",
                                            Date().timeIntervalSince(started) * 1000, shots.count))
            } catch {
                guard gen == generation else { return }
                isActivating = false
                onError?(error)
            }
        }
    }

    private func present(screens: [NSScreen], frames: [UInt32: LumaBuffer]) {
        self.frames = frames
        for screen in screens {
            guard let frame = frames[screen.displayID] else { continue }
            let panel = OverlayPanel(screen: screen, display: frame.display)
            panel.orderFrontRegardless()
            panels[screen.displayID] = panel
        }
        isActive = true
        watchdog.arm()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .keyDown]) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
        NSCursor.crosshair.push()
        update()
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
        for panel in panels.values { panel.orderOut(nil) }
        panels = [:]
        frames = [:]     // a 5K frame is ~15 MB of luma; don't keep it
        current = nil
    }

    // MARK: events

    private func handle(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .mouseMoved, .leftMouseDragged:
            update()
            return nil
        case .keyDown:
            return handleKey(event)
        default:
            return event
        }
    }

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        switch (event.keyCode, flags) {
        case (53, _):                                   // Esc: cancel → close (layering grows in M2)
            deactivate()
        case (8, .command):                             // ⌘C
            copyMeasurement()
        case (33, []):                                  // [
            changeTolerance(tolerance.lowered)
        case (30, []):                                  // ]
            changeTolerance(tolerance.raised)
        default:
            break                                       // swallow: typing must not leak into other apps
        }
        return nil
    }

    // MARK: measureDistance

    private func mouseLocation() -> LogicalPoint {
        let m = NSEvent.mouseLocation
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return ScreenSpace.topLeft(fromAppKit: LogicalPoint(x: m.x, y: m.y), primaryHeight: primaryHeight)
    }

    private func update() {
        let p = mouseLocation()
        current = nil
        for (id, panel) in panels {
            guard let frame = frames[id], frame.display.contains(p),
                  let result = EdgeScanner.distances(at: p, in: frame, tolerance: tolerance) else {
                panel.overlayView.distance = nil
                continue
            }
            current = result
            panel.overlayView.distance = .init(result: result, appearance: appearance(near: p, runs:
                sizeRuns(width: result.width, height: result.height), in: frame))
            if !panel.isKeyWindow { panel.makeKey() }
            announce(spoken(result))
        }
    }

    /// Auto contrast: read the pixels where the label will sit.
    private func appearance(near p: LogicalPoint, runs: [LabelRun], in frame: LumaBuffer) -> LabelAppearance {
        let s = labelSize(runs: runs)
        let off = DesignTokens.Metrics.labelOffset
        let probe = LogicalRect(x: p.x + off, y: p.y + off, width: s.width, height: s.height)
        guard let lum = frame.averageLuminance(in: probe) else { return .dark }
        return AutoContrast.appearance(forBackgroundLuminance: lum)
    }

    // MARK: copyMeasurement

    private func copyMeasurement() {
        guard let r = current else { return }
        let text = "\(format(r.width)) × \(format(r.height))"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        showToast("Copied \(text)")
        announce("Copied \(spoken(r))", force: true)
    }

    // MARK: tolerance

    private func changeTolerance(_ t: Tolerance) {
        tolerance = t
        update()
        showToast("Tolerance: \(t.name)")
    }

    // MARK: toast

    private func showToast(_ text: String) {
        let p = mouseLocation()
        let at = LogicalPoint(x: p.x, y: p.y - 36)
        for (id, panel) in panels {
            guard let frame = frames[id], frame.display.contains(p) else { panel.overlayView.toast = nil; continue }
            let lum = frame.averageLuminance(in: LogicalRect(x: at.x - 80, y: at.y - 14, width: 160, height: 28)) ?? 1
            panel.overlayView.toast = .init(text: text, at: at,
                                            appearance: AutoContrast.appearance(forBackgroundLuminance: lum))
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
        "Width \(format(r.width)) points, height \(format(r.height)) points"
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

extension Tolerance {
    var name: String {
        switch self {
        case .zero: return "zero"
        case .low: return "low"
        case .medium: return "medium"
        case .high: return "high"
        }
    }
}
#endif
