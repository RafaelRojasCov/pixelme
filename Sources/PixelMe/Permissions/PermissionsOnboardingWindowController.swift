/// Onboarding window shown when required permissions are missing.

#if os(macOS)
import AppKit
import PixelMeCore

public final class PermissionsOnboardingWindowController: NSWindowController {

    private let missingPermissions: [PermissionType]
    private let provider: PermissionsProvider

    public init(missingPermissions: [PermissionType], provider: PermissionsProvider) {
        self.missingPermissions = missingPermissions
        self.provider = provider

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 320),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "PixelMe"
        window.center()
        super.init(window: window)
        buildUI()
    }

    required init?(coder: NSCoder) { fatalError("Use init(missingPermissions:provider:)") }

    // MARK: UI construction

    private func buildUI() {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)

        stack.addArrangedSubview(makeLabel("Let PixelMe see your screen", fontSize: 17, bold: true))

        let lines = missingPermissions.map { permission -> String in
            switch permission {
            case .screenRecording:
                return "PixelMe measures by reading the pixels under your cursor. macOS calls this Screen Recording. Nothing is recorded or sent anywhere; pixels never leave this Mac."
            case .accessibility:
                return "Accessibility lets PixelMe read the zoom level in Figma and Affinity, so sizes match your design."
            }
        }
        let body = makeLabel(lines.joined(separator: "\n\n"), fontSize: 13)
        body.widthAnchor.constraint(equalToConstant: 432).isActive = true
        stack.addArrangedSubview(body)

        let steps = makeLabel("1. Click Open System Settings and turn PixelMe on.\n2. Come back and click Reopen PixelMe.", fontSize: 13)
        steps.widthAnchor.constraint(equalToConstant: 432).isActive = true
        stack.addArrangedSubview(steps)

        let open = NSButton(title: "Open System Settings", target: self, action: #selector(grantTapped))
        open.bezelStyle = .rounded
        open.keyEquivalent = "\r"
        let reopen = NSButton(title: "Reopen PixelMe", target: self, action: #selector(relaunchTapped))
        reopen.bezelStyle = .rounded
        let buttons = NSStackView(views: [open, reopen])
        buttons.spacing = 8
        stack.addArrangedSubview(buttons)

        window?.contentView = stack
        window?.setContentSize(stack.fittingSize)
        window?.title = "PixelMe"
    }

    @objc private func grantTapped() {
        for permission in missingPermissions {
            provider.requestPermission(permission)
        }
    }

    /// macOS applies a new Screen Recording grant only to a fresh process.
    @objc private func relaunchTapped() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        let url = Bundle.main.bundleURL
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    // MARK: Helper

    private func makeLabel(_ text: String, fontSize: CGFloat, bold: Bool = false) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = bold ? .boldSystemFont(ofSize: fontSize) : .systemFont(ofSize: fontSize)
        field.isEditable = false
        field.isBordered = false
        field.backgroundColor = .clear
        return field
    }
}
#endif
