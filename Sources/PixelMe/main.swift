/// Entry point. PixelMe is a menu-bar app (LSUIElement): no Dock icon, no main window.

#if os(macOS)
import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
#endif
