/// Every keyboard shortcut PixelMe has, in one list, so the Shortcuts window,
/// the Settings tab and the overlay's key handling can't drift apart.
///
/// Keys PixelMe reads by position (key codes) are shown as the character on
/// the user's own keyboard: the tolerance keys are [ and ] on a US layout and
/// ´ and + on a Spanish one.

#if os(macOS)
import AppKit
import Carbon.HIToolbox
import KeyboardShortcuts

enum KeyCode {
    static let escape: UInt16 = 53, c: UInt16 = 8, delete: UInt16 = 51, forwardDelete: UInt16 = 117
    static let h: UInt16 = 4, v: UInt16 = 9, g: UInt16 = 5, s: UInt16 = 1, tab: UInt16 = 48
    static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126, space: UInt16 = 49
    static let toleranceDown: UInt16 = 33, toleranceUp: UInt16 = 30   // [ and ] on a US keyboard
}

struct ShortcutGroup: Identifiable {
    let title: String
    let items: [Shortcut]
    var id: String { title }
}

extension ShortcutCatalog {
    /// Groups whose title matches keep every line; otherwise only lines whose
    /// action or keys match. Case and accents are ignored.
    static func filter(_ groups: [ShortcutGroup], _ query: String) -> [ShortcutGroup] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return groups }
        func matches(_ text: String) -> Bool { words.allSatisfy { text.localizedStandardContains($0) } }
        return groups.compactMap { g in
            if matches(g.title) { return g }
            let items = g.items.filter { matches($0.action + " " + $0.keys.joined(separator: " ") + " " + g.title) }
            return items.isEmpty ? nil : ShortcutGroup(title: g.title, items: items)
        }
    }
}

struct Shortcut: Identifiable {
    let action: String
    /// Alternatives, shown as "A or B".
    let keys: [String]
    var id: String { action }
}

enum ShortcutCatalog {

    @MainActor static func groups() -> [ShortcutGroup] {
        let k = KeyboardLayout.character
        let start = KeyboardShortcuts.getShortcut(for: .measure)?.description ?? "not set"
        return [
            ShortcutGroup(title: "Start", items: [
                Shortcut(action: "Start or stop measuring (from any app)", keys: [start]),
            ]),
            ShortcutGroup(title: "Measure", items: [
                Shortcut(action: "Distances to the nearest edges", keys: ["Move the pointer"]),
                Shortcut(action: "Copy the measurement", keys: ["⌘C"]),
                Shortcut(action: "Keep the horizontal line on screen", keys: [k(KeyCode.h, "H")]),
                Shortcut(action: "Keep the vertical line on screen", keys: [k(KeyCode.v, "V")]),
                Shortcut(action: "Less edge tolerance", keys: [k(KeyCode.toleranceDown, "[")]),
                Shortcut(action: "More edge tolerance (looks past shadows)", keys: [k(KeyCode.toleranceUp, "]")]),
            ]),
            ShortcutGroup(title: "Areas", items: [
                Shortcut(action: "Draw an area that shrinks to the object inside", keys: ["Drag"]),
                Shortcut(action: "Draw an area exactly as drawn", keys: ["Right-drag", "⌘-drag"]),
                Shortcut(action: "Move the box while drawing it", keys: ["Hold Space", "Hold ⇧"]),
                Shortcut(action: "Move the selected area", keys: ["Drag inside it"]),
                Shortcut(action: "Resize the selected area (⇧ keeps its proportions)", keys: ["Drag a handle"]),
                Shortcut(action: "Select an area or guide", keys: ["Click"]),
                Shortcut(action: "Copy the selected area's size", keys: ["⌘C"]),
                Shortcut(action: "Delete the selected item", keys: ["⌫"]),
                Shortcut(action: "Move the selected area or guide by 1 pt (⇧ for 10 pt)", keys: ["← → ↑ ↓"]),
            ]),
            ShortcutGroup(title: "Guides", items: [
                Shortcut(action: "Guide tool on or off", keys: [k(KeyCode.g, "G")]),
                Shortcut(action: "Switch between vertical and horizontal", keys: ["Tab"]),
                Shortcut(action: "Place a guide (the loupe shows exactly where)", keys: ["Click"]),
                Shortcut(action: "Move a guide (arrows on the pointer: it can move); it snaps to the nearest edge", keys: ["Drag it"]),
                Shortcut(action: "With the guide tool on, only guides in the direction you're placing move; leave the tool to move any",
                         keys: [k(KeyCode.g, "G")]),
            ]),
            ShortcutGroup(title: "Crosshair", items: [
                Shortcut(action: "Lines across the whole screen that snap to nearby edges, with a loupe", keys: ["Hold ⇧"]),
            ]),
            ShortcutGroup(title: "Screenshots", items: [
                Shortcut(action: "Copy a picture of the selected area with its measurements", keys: [k(KeyCode.c, "C")]),
                Shortcut(action: "Save that picture (folder in Settings → Screenshots)", keys: [k(KeyCode.s, "S")]),
                Shortcut(action: "Margin the other way for one picture; the outline shows it", keys: ["Hold ⌥"]),
            ]),
            ShortcutGroup(title: "Key tips", items: [
                Shortcut(action: "Hide or show the key tips card", keys: ["?"]),
            ]),
            ShortcutGroup(title: "Clear and close", items: [
                Shortcut(action: "Clear everything measured", keys: ["⌘⌫"]),
                Shortcut(action: "Step back: drag, guide tool, selection, then close", keys: ["Esc"]),
            ]),
        ]
    }
}

/// What a physical key types on the current keyboard layout.
enum KeyboardLayout {
    static func character(_ keyCode: UInt16, fallback: String) -> String {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return fallback }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = data.withUnsafeBytes { bytes -> OSStatus in
            guard let layout = bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return -1 }
            return UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                  OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, chars.count, &length, &chars)
        }
        guard status == noErr, length > 0 else { return fallback }
        let s = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? fallback : s.uppercased()
    }
}
#endif
