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
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show() {
        // Rebuild so a changed hotkey or keyboard layout shows up.
        window?.contentViewController = NSHostingController(rootView: ShortcutsSheet())
        NSApp.activate()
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
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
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
