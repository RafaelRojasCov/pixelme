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
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var shown: [ShortcutGroup] { ShortcutCatalog.filter(groups, query) }

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Form {
                if shown.isEmpty {
                    Section {
                        Text("No shortcut matches “\(query)”. Try a key, like G or ⇧, or a word, like guide.")
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(shown) { group in
                    Section(group.title) {
                        ForEach(group.items) { item in
                            LabeledContent(item.action) { KeyList(keys: item.keys) }
                        }
                    }
                }
                if query.isEmpty {
                    Section {
                        Text("Change the start shortcut in Settings → Shortcuts.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
        }
        // Scrolls inside a fixed height instead of growing past the screen.
        .frame(minWidth: 480, idealWidth: 640, maxWidth: 960, minHeight: 360, idealHeight: 720)
        .onAppear { searchFocused = true }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search shortcuts: an action or a key", text: $query)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onExitCommand { query = "" }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Clear the search")
                    .accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary))
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 4)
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
