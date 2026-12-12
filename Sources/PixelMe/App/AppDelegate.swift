/// App shell: menu bar item (S01), global hotkey, settings (S09–S11),
/// keyboard shortcuts window, permissions onboarding (S15), and the overlay
/// coordinator. PixelMe is free for now: no trial, no licence check.

#if os(macOS)
import AppKit
import KeyboardShortcuts
import PixelMeCore

extension KeyboardShortcuts.Name {
    /// Opens and closes the measuring overlay. Default ⌃⌥M; rebindable in Settings → Shortcuts.
    static let measure = Self("measure", default: .init(.m, modifiers: [.control, .option]))
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    private var statusItem: NSStatusItem?
    private let watchdog = Watchdog()
    private lazy var overlay = OverlayCoordinator(watchdog: watchdog)
    private let permissions = PermissionsManager()
    private var onboarding: PermissionsOnboardingWindowController?
    private lazy var settings = SettingsWindowController()
    private lazy var shortcuts = ShortcutsWindowController()
    private var clearItem: NSMenuItem?
    private var toleranceItems: [NSMenuItem] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        watchdog.start()
        setUpStatusItem()

        KeyboardShortcuts.onKeyDown(for: .measure) { [weak self] in
            self?.measureRequested()
        }
        overlay.onError = { [weak self] error in self?.showCaptureError(error) }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            // Display layout changed under an open overlay: close it rather than draw in the wrong place.
            MainActor.assumeIsolated {
                self?.overlay.deactivate()
                self?.overlay.closeBackground()   // positions belong to the old layout
            }
            Task { await ShareableContentCache.shared.invalidate() }
        }

        // Apps that keep the start shortcut for themselves (Settings → Shortcuts).
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateHotkeyForFrontApp() }
        }
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateHotkeyForFrontApp() }
        }

        DiagnosticsLog.write("launched from \(Bundle.main.bundlePath)")
        overlay.restoreSession()
        Task { @MainActor in
            if await !ScreenAccess.check() { accessMissing() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        overlay.saveSession()
    }

    /// Opening PixelMe again while it runs: show what it needs, or start measuring.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Task { @MainActor in
            if await ScreenAccess.check() { measureRequested() } else { accessMissing() }
        }
        return false
    }

    private var hotkeyDisabledFor: String?

    /// Turn the start shortcut off while an app from the list is in front, so the key reaches it.
    private func updateHotkeyForFrontApp() {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let list = UserDefaults.standard.stringArray(forKey: PrefKey.disabledApps) ?? []
        let blocked = front.flatMap { list.contains($0) ? $0 : nil }
        guard blocked != hotkeyDisabledFor else { return }
        if blocked != nil { KeyboardShortcuts.disable(.measure) } else { KeyboardShortcuts.enable(.measure) }
        hotkeyDisabledFor = blocked
        DiagnosticsLog.write(blocked.map { "start shortcut off while \($0) is in front" } ?? "start shortcut on")
    }

    // MARK: S01 menu bar

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "ruler", accessibilityDescription: "PixelMe")
            image?.isTemplate = true
            button.image = image
        }
        let menu = NSMenu()
        menu.delegate = self
        let measure = NSMenuItem(title: "Measure", action: #selector(measureFromMenu), keyEquivalent: "")
        measure.setShortcut(for: .measure)
        menu.addItem(measure)
        let clear = NSMenuItem(title: "Clear All Measurements", action: #selector(clearAll), keyEquivalent: "")
        menu.addItem(clear)
        clearItem = clear

        let tolerance = NSMenuItem(title: "Edge Tolerance", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for t in Tolerance.allCases {
            let i = NSMenuItem(title: t.label.capitalized, action: #selector(pickTolerance(_:)), keyEquivalent: "")
            i.tag = t.rawValue
            i.target = self
            sub.addItem(i)
        }
        toleranceItems = sub.items
        tolerance.submenu = sub
        menu.addItem(tolerance)
        menu.addItem(.separator())

        menu.addItem(NSMenuItem(title: "Keyboard Shortcuts…", action: #selector(openShortcuts), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Screen Recording Access…", action: #selector(openOnboarding), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openPreferences), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit PixelMe", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        for i in menu.items where i.action != #selector(NSApplication.terminate(_:)) && i.action != nil { i.target = self }
        item.menu = menu
        statusItem = item
    }

    /// Refresh the menu's live parts each time it opens.
    func menuNeedsUpdate(_ menu: NSMenu) {
        clearItem?.isEnabled = overlay.hasMeasurements
        let current = overlay.tolerance
        for i in toleranceItems { i.state = i.tag == current.rawValue ? .on : .off }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action == #selector(clearAll) ? overlay.hasMeasurements : true
    }

    @objc private func clearAll() { overlay.clearAll() }

    @objc private func openShortcuts() { shortcuts.show() }

    @objc private func pickTolerance(_ sender: NSMenuItem) {
        if let t = Tolerance(rawValue: sender.tag) { overlay.tolerance = t }
    }

    @objc private func measureFromMenu() {
        // Let the menu finish closing before capturing the screen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            MainActor.assumeIsolated { self?.measureRequested() }
        }
    }

    /// No permission gate here: the capture itself is the check, and a refusal
    /// comes back through `onError` as `CaptureError.noPermission`.
    private func measureRequested() {
        overlay.toggle()
    }

    @objc private func openPreferences() { settings.show(.general) }

    // MARK: S15 permissions

    @objc private func openOnboarding() { showOnboarding() }

    /// Screen Recording is missing. Checking access already made macOS show its own
    /// prompt, which it does once per app (each rebuild is a new app to it): that
    /// time the system's window is enough. After that macOS stays quiet, so
    /// PixelMe's window explains where to switch it on.
    private func accessMissing() {
        let key = "app.pixelme.systemPromptedBuild"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        if UserDefaults.standard.string(forKey: key) != build {
            UserDefaults.standard.set(build, forKey: key)
            DiagnosticsLog.write("screen access missing: leaving it to the system's prompt")
            return
        }
        showOnboarding()
    }

    private func showOnboarding() {
        let controller = PermissionsOnboardingWindowController(missingPermissions: [.screenRecording],
                                                               provider: permissions)
        onboarding = controller
        NSApp.activate()
        controller.showWindow(nil)
        controller.window?.level = .floating          // an accessory app's window otherwise opens behind
        controller.window?.center()
        controller.window?.orderFrontRegardless()
        controller.window?.makeKey()
    }

    private func showCaptureError(_ error: Error) {
        DiagnosticsLog.write("capture failed: \(error)")
        if case CaptureError.noPermission = error {
            accessMissing()
            return
        }
        let alert = NSAlert()
        alert.messageText = "PixelMe couldn't start measuring"
        alert.informativeText = String(describing: error)
        NSApp.activate()
        alert.runModal()
    }
}
#endif
