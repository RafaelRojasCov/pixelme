/// Settings (S09 General, S11 Shortcuts, S14 Licence) in one SwiftUI window.
/// Appearance (S10), Screenshots (S12) and Integrations (S13) come in milestone 3.

#if os(macOS)
import AppKit
import KeyboardShortcuts
import PixelMeCore
import ServiceManagement
import SwiftUI

enum SettingsTab: Hashable { case general, shortcuts, licence }

enum PrefKey {
    static let tolerance = "app.pixelme.tolerance"
    static let showUnits = "app.pixelme.showUnits"
}

@MainActor
final class SettingsWindowController: NSWindowController {

    private let selection: SettingsSelection

    init(licence: LicenceModel) {
        selection = SettingsSelection()
        let root = SettingsView(licence: licence, selection: selection)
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
    @ObservedObject var licence: LicenceModel
    @ObservedObject var selection: SettingsSelection

    var body: some View {
        TabView(selection: $selection.tab) {
            GeneralTab()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            ShortcutsTab()
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
                .tag(SettingsTab.shortcuts)
            LicenceTab(model: licence)
                .tabItem { Label("Licence", systemImage: "key") }
                .tag(SettingsTab.licence)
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
    private let keys: [(String, String)] = [
        ("Close, or step back one level", "Esc"),
        ("Copy the measurement", "⌘C"),
        ("Keep the horizontal / vertical line", "H / V"),
        ("Draw an area (snaps to what's inside)", "Drag"),
        ("Draw an area without snapping", "Right-drag or ⌘-drag"),
        ("Guide tool / switch its direction", "G / Tab"),
        ("Delete the selected item", "⌫"),
        ("Clear everything", "⌘⌫"),
        ("Less / more edge tolerance", "[ / ]"),
    ]

    var body: some View {
        Form {
            Section {
                KeyboardShortcuts.Recorder("Start measuring:", name: .measure)
            }
            Section("While measuring") {
                ForEach(keys, id: \.0) { item in
                    LabeledContent(item.0) {
                        Text(item.1).font(.body.monospaced()).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: S14 Licence

struct LicenceTab: View {
    @ObservedObject var model: LicenceModel
    @State private var key = ""

    var body: some View {
        Form {
            Section {
                LabeledContent("Status") { Text(status).multilineTextAlignment(.trailing) }
                if let email = model.record.customerEmail, model.record.key != nil {
                    LabeledContent("Licensed to", value: email)
                }
            }
            if model.record.key == nil || model.record.status == .invalid {
                Section("Licence key") {
                    TextField("Licence key", text: $key, prompt: Text("Paste your licence key"))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                        .onSubmit(activate)
                    HStack {
                        if model.busy { ProgressView().controlSize(.small) }
                        Spacer()
                        Button("Activate", action: activate)
                            .keyboardShortcut(.defaultAction)
                            .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty || model.busy)
                    }
                }
            } else {
                Section {
                    HStack {
                        Text("Moving to a new Mac? Deactivate here to free this seat.")
                            .font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Button("Deactivate", action: model.deactivate).disabled(model.busy)
                    }
                }
            }
            if let message = model.message {
                Text(message).font(.callout).foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: model.refresh)
    }

    private func activate() {
        guard !model.busy else { return }
        model.activate(key)
    }

    private var status: String {
        switch model.access {
        case .trial(let days):
            return days == 1 ? "Trial: last day" : "Trial: \(days) days left"
        case .licensed:
            return "Licensed"
        case .grace(let days):
            return "Licensed. PixelMe hasn't reached the licence server lately and needs to within \(days) days."
        case .locked(.trialOver):
            return "The trial has ended. Enter a licence key to keep measuring."
        case .locked(.keyRejected):
            return model.record.problem ?? "This key no longer works."
        case .locked(.offlineTooLong):
            return "PixelMe needs to reach the licence server once to keep working. Check your connection."
        }
    }
}
#endif
