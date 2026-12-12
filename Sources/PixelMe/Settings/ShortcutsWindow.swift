/// "Keyboard Shortcuts" window, opened from the menu bar menu: every shortcut,
/// grouped, with the keys as they appear on this Mac's keyboard.

#if os(macOS)
import AppKit
import SwiftUI

@MainActor
final class ShortcutsWindowController: NSWindowController {

    init() {
        let window = NSWindow(contentViewController: NSHostingController(rootView: ShortcutsSheet()))
        window.title = "PixelMe Keyboard Shortcuts"
        window.styleMask = [.titled, .closable, .resizable]
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show() {
        // Rebuild so a changed hotkey or keyboard layout shows up.
        window?.contentViewController = NSHostingController(rootView: ShortcutsSheet())
        NSApp.activate()
        window?.fitOnScreen()
        window?.center()
        window?.level = .floating          // an accessory app's window otherwise opens behind
        window?.orderFrontRegardless()
        window?.makeKey()
    }
}

struct ShortcutsSheet: View {
    let groups = ShortcutCatalog.groups()

    var body: some View {
        Form {
            ForEach(groups) { group in
                Section(group.title) {
                    ForEach(group.items) { item in
                        LabeledContent(item.action) { KeyList(keys: item.keys) }
                    }
                }
            }
            Section {
                Text("Change the start shortcut in Settings → Shortcuts.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        // Scrolls inside a fixed height instead of growing past the screen.
        .frame(minWidth: 480, idealWidth: 520, maxWidth: 720, minHeight: 300, idealHeight: 460)
    }
}

extension NSWindow {
    /// Never taller than the screen it opens on (small laptops, big text sizes).
    func fitOnScreen() {
        guard let visible = (screen ?? NSScreen.main)?.visibleFrame else { return }
        var f = frame
        let maxHeight = visible.height - 40
        if f.height > maxHeight { f.size.height = maxHeight; setFrame(f, display: false) }
    }
}

/// Keys drawn as keycaps, "or" between alternatives.
struct KeyList: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(keys.enumerated()), id: \.offset) { i, key in
                if i > 0 { Text("or").foregroundStyle(.secondary) }
                Text(key)
                    .font(.body.monospaced())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
            }
        }
    }
}
#endif
