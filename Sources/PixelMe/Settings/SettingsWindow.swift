/// Settings in one SwiftUI window: S09 General, S10 Appearance, S12 Screenshots,
/// S11 Shortcuts. Integrations (S13) come with the design-app zoom features.
/// There is no Licence tab (S14): PixelMe is free for now.

#if os(macOS)
import AppKit
import KeyboardShortcuts
import PixelMeCore
import ServiceManagement
import SwiftUI

enum SettingsTab: Hashable { case general, appearance, screenshots, shortcuts }


@MainActor
final class SettingsWindowController: NSWindowController {

    private let selection: SettingsSelection

    init() {
        selection = SettingsSelection()
        let root = SettingsView(selection: selection)
        let window = NSWindow(contentViewController: NSHostingController(rootView: root))
        window.title = "PixelMe Settings"
        window.styleMask = [.titled, .closable, .resizable]
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ tab: SettingsTab) {
        selection.tab = tab
        NSApp.activate()
        window?.fitOnScreen()
        window?.center()
        window?.level = .floating          // an accessory app's window otherwise opens behind
        window?.orderFrontRegardless()
        window?.makeKey()
    }
}

@MainActor
final class SettingsSelection: ObservableObject {
    @Published var tab: SettingsTab = .general
}

struct SettingsView: View {
    @ObservedObject var selection: SettingsSelection

    var body: some View {
        TabView(selection: $selection.tab) {
            GeneralTab()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            AppearanceTab()
                .tabItem { Label("Appearance", systemImage: "paintpalette") }
                .tag(SettingsTab.appearance)
            ScreenshotsTab()
                .tabItem { Label("Screenshots", systemImage: "camera.viewfinder") }
                .tag(SettingsTab.screenshots)
            ShortcutsTab()
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
                .tag(SettingsTab.shortcuts)
        }
        // Fixed, scrolling height: the Shortcuts tab is taller than a laptop screen.
        .frame(minWidth: 480, idealWidth: 480, maxWidth: 640, minHeight: 320, idealHeight: 460)
    }
}

// MARK: S09 General

struct GeneralTab: View {
    @AppStorage(PrefKey.tolerance) private var tolerance = Tolerance.medium.rawValue
    @AppStorage(PrefKey.backgroundMode) private var backgroundMode = true
    @AppStorage(PrefKey.restoreSession) private var restoreSession = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open PixelMe when you log in", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.red)
                }
            }
            Section {
                Toggle("Keep measurements on screen after closing", isOn: $backgroundMode)
                Text("They stay visible over your apps without catching clicks, until you clear them.")
                    .font(.callout).foregroundStyle(.secondary)
                Toggle("Bring back measurements when PixelMe opens", isOn: $restoreSession)
            }
            Section {
                Picker("Edge tolerance", selection: $tolerance) {
                    ForEach(Tolerance.allCases, id: \.rawValue) { t in
                        Text(t.label.capitalized).tag(t.rawValue)
                    }
                }
                Text("Higher tolerance looks past faint borders. “Ignore patterns” looks past textured backgrounds, doodles, text and thin lines, and stops where a different colour area starts. Change it while measuring with \(toleranceKeys).")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var toleranceKeys: String {
        "\(KeyboardLayout.character(KeyCode.toleranceDown, fallback: "[")) and \(KeyboardLayout.character(KeyCode.toleranceUp, fallback: "]"))"
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "macOS didn't allow it: \(error.localizedDescription)"
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

// MARK: S10 Appearance

struct AppearanceTab: View {
    @AppStorage(PrefKey.labelStyle) private var labelStyle = LabelStyle.auto.rawValue
    @AppStorage(PrefKey.measureColor) private var measureHex = ""
    @AppStorage(PrefKey.guideColor) private var guideHex = ""
    @AppStorage(PrefKey.showUnits) private var showUnits = true
    @AppStorage(PrefKey.unit) private var unit = MeasureUnit.points.rawValue
    @AppStorage(PrefKey.showAspectRatio) private var showAspectRatio = false
    @AppStorage(PrefKey.showSizeIndicators) private var showSizeIndicators = false
    @AppStorage(PrefKey.showHints) private var showHints = true

    var body: some View {
        Form {
            Section {
                Picker("Labels", selection: $labelStyle) {
                    Text("Automatic (dark or light, whichever reads better)").tag(LabelStyle.auto.rawValue)
                    Text("Always dark").tag(LabelStyle.dark.rawValue)
                    Text("Always light").tag(LabelStyle.light.rawValue)
                }
                colorRow("Measurements", hex: $measureHex, fallback: DesignTokens.Overlay.measure)
                colorRow("Guides", hex: $guideHex, fallback: DesignTokens.Overlay.guide)
            }
            Section {
                Picker("Units", selection: $unit) {
                    Text("Points (pt)").tag(MeasureUnit.points.rawValue)
                    Text("Pixels (px), as in Figma, Sketch and CSS").tag(MeasureUnit.pixels.rawValue)
                    Text("Screen pixels (px), the display's real pixels").tag(MeasureUnit.screenPixels.rawValue)
                }
                Text(unitHelp).font(.callout).foregroundStyle(.secondary)
                Toggle("Show the unit after numbers", isOn: $showUnits)
                Toggle("Show the aspect ratio of areas", isOn: $showAspectRatio)
                Toggle("Show width and height marks on areas", isOn: $showSizeIndicators)
                Toggle("Show key tips in a corner while measuring", isOn: $showHints)
                Text("Press ? while measuring to hide or show them.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section {
                Text("Changes apply the next time you start measuring.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var unitHelp: String {
        switch MeasureUnit(rawValue: unit) ?? .points {
        case .points: return "What macOS and Xcode lay out in."
        case .pixels: return "Design tools and CSS call points “px”: the numbers are the same as points, so they match your design files."
        case .screenPixels: return "Points × the display's scale: twice the numbers on a Retina display. Copied numbers use this unit too."
        }
    }

    private func colorRow(_ title: String, hex: Binding<String>, fallback: RGBA) -> some View {
        HStack {
            ColorPicker(title, selection: Binding(
                get: {
                    let c = RGBA(hexString: hex.wrappedValue) ?? fallback
                    return Color(.sRGB, red: c.r, green: c.g, blue: c.b)
                },
                set: { color in
                    guard let ns = NSColor(color).usingColorSpace(.sRGB) else { return }
                    hex.wrappedValue = RGBA(r: Double(ns.redComponent), g: Double(ns.greenComponent),
                                            b: Double(ns.blueComponent), a: 1).hexString
                }), supportsOpacity: false)
            Button("Reset") { hex.wrappedValue = "" }
                .disabled(hex.wrappedValue.isEmpty)
        }
    }
}

// MARK: S12 Screenshots

struct ScreenshotsTab: View {
    @AppStorage(PrefKey.screenshotFolder) private var folder = ""
    @AppStorage(PrefKey.screenshotPadding) private var padding = true
    @AppStorage(PrefKey.screenshotDownscale) private var downscale = false
    @AppStorage(PrefKey.screenshotSound) private var sound = true

    var body: some View {
        Form {
            Section {
                LabeledContent("Save to") {
                    HStack {
                        Text(folder.isEmpty ? "Desktop" : (folder as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1).truncationMode(.middle)
                        Button("Choose…", action: choose)
                        if !folder.isEmpty { Button("Desktop") { folder = "" } }
                    }
                }
            }
            Section {
                Toggle("Leave a margin around the area", isOn: $padding)
                Text("Hold ⌥ while pressing C or S to do the opposite for one picture. The dashed outline shows what will be in it.")
                    .font(.callout).foregroundStyle(.secondary)
                Toggle("Save at standard resolution (1x) on Retina displays", isOn: $downscale)
                Toggle("Play a sound", isOn: $sound)
            }
        }
        .formStyle(.grouped)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Use This Folder"
        if panel.runModal() == .OK, let url = panel.url { folder = url.path }
    }
}

// MARK: S11 Shortcuts

struct ShortcutsTab: View {
    let groups = ShortcutCatalog.groups().filter { $0.title != "Start" }

    var body: some View {
        Form {
            Section {
                KeyboardShortcuts.Recorder("Start measuring:", name: .measure)
            }
            Section {
                ForEach(disabledApps, id: \.self) { id in
                    HStack {
                        AppRow(bundleID: id)
                        Spacer()
                        Button("Remove") { disabledApps.removeAll { $0 == id } }
                    }
                }
                Button("Add App…", action: addApp)
            } header: {
                Text("Let these apps have the start shortcut")
            } footer: {
                Text("While one of them is in front, the shortcut goes to that app instead of starting PixelMe.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            ForEach(groups) { group in
                Section(group.title) {
                    ForEach(group.items) { item in
                        LabeledContent(item.action) { KeyList(keys: item.keys) }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    @State private var disabledApps: [String] = UserDefaults.standard.stringArray(forKey: PrefKey.disabledApps) ?? [] {
        didSet { UserDefaults.standard.set(disabledApps, forKey: PrefKey.disabledApps) }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier,
              !disabledApps.contains(id) else { return }
        disabledApps.append(id)
    }
}

/// An app's icon and name from its bundle id.
struct AppRow: View {
    let bundleID: String

    var body: some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        HStack(spacing: 8) {
            Image(nsImage: url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage())
                .resizable().frame(width: 20, height: 20)
            Text(url.map { FileManager.default.displayName(atPath: $0.path) } ?? bundleID)
        }
    }
}
#endif
