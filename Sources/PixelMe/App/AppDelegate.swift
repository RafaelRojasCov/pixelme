/// App shell: menu bar item (S01), global hotkey, permissions onboarding (S15),
/// and the overlay coordinator.

#if os(macOS)
import AppKit
import KeyboardShortcuts
import PixelMeCore

extension KeyboardShortcuts.Name {
    /// Opens and closes the measuring overlay. Default ⌃⌥M; rebindable in S11 (milestone 3).
    static let measure = Self("measure", default: .init(.m, modifiers: [.control, .option]))
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem?
    private let watchdog = Watchdog()
    private lazy var overlay = OverlayCoordinator(watchdog: watchdog)
    private let permissions = PermissionsManager()
    private var onboarding: PermissionsOnboardingWindowController?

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
            MainActor.assumeIsolated { self?.overlay.deactivate() }
        }

        DiagnosticsLog.write("launched from \(Bundle.main.bundlePath)")
        Task { @MainActor in
            if await !ScreenAccess.check() { showOnboarding() }
        }
    }

    /// Opening PixelMe again while it runs: show what it needs, or start measuring.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Task { @MainActor in
            if await ScreenAccess.check() { overlay.activate() } else { showOnboarding() }
        }
        return false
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
        let measure = NSMenuItem(title: "Measure", action: #selector(measureFromMenu), keyEquivalent: "")
        measure.setShortcut(for: .measure)
        menu.addItem(measure)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Screen Recording Access…", action: #selector(openOnboarding), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openPreferences), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit PixelMe", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        for i in menu.items where i.action != #selector(NSApplication.terminate(_:)) { i.target = self }
        item.menu = menu
        statusItem = item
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

    @objc private func openPreferences() {
        NSApp.activate()
        PreferencesWindowController.shared.showWindow(nil)
        PreferencesWindowController.shared.window?.orderFrontRegardless()
    }

    // MARK: S15 permissions

    @objc private func openOnboarding() { showOnboarding() }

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
            showOnboarding()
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
