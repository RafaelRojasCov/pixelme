/// Settings (S09 General, S11 Shortcuts) in one SwiftUI window. Appearance (S10),
/// Screenshots (S12) and Integrations (S13) come in milestone 3. There is no
/// Licence tab (S14): PixelMe is free for now.

#if os(macOS)
import AppKit
import KeyboardShortcuts
import PixelMeCore
import ServiceManagement
import SwiftUI

enum SettingsTab: Hashable { case general, shortcuts }

enum PrefKey {
    static let tolerance = "app.pixelme.tolerance"
    static let showUnits = "app.pixelme.showUnits"
}

@MainActor
final class SettingsWindowController: NSWindowController {

    private let selection: SettingsSelection

    init() {
        selection = SettingsSelection()
        let root = SettingsView(selection: selection)
        let window = NSWindow(contentViewController: NSHostingController(rootView: root))
        window.title = "PixelMe Settings"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ tab: SettingsTab) {
        selection.tab = tab
        NSApp.activate()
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
            ShortcutsTab()
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
                .tag(SettingsTab.shortcuts)
        }
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: S09 General

struct GeneralTab: View {
    @AppStorage(PrefKey.tolerance) private var tolerance = Tolerance.medium.rawValue
    @AppStorage(PrefKey.showUnits) private var showUnits = true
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
                Picker("Edge tolerance", selection: $tolerance) {
                    ForEach(Tolerance.allCases, id: \.rawValue) { t in
                        Text(t.label.capitalized).tag(t.rawValue)
                    }
                }
                Text("Higher tolerance looks past soft shadows and faint borders. Change it while measuring with [ and ].")
                    .font(.callout).foregroundStyle(.secondary)
                Toggle("Show “pt” after numbers", isOn: $showUnits)
            }
        }
        .formStyle(.grouped)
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

// MARK: S11 Shortcuts

struct ShortcutsTab: View {
    let groups = ShortcutCatalog.groups().filter { $0.title != "Start" }

    var body: some View {
        Form {
            Section {
                KeyboardShortcuts.Recorder("Start measuring:", name: .measure)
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
}
#endif
