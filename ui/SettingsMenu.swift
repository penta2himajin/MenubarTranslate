import AppKit
import ServiceManagement
import SwiftUI
import MenubarTranslateCore

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func setEnabled(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            print("login item: \(error)")
        }
    }
}

struct SettingsMenu: NSViewRepresentable {
    var onQuit: () -> Void
    var onToggleHTTPLoopback: (Bool) -> Void
    var onChooseModel: () -> Void
    var onUseDefaultModel: () -> Void
    var onSelectModelID: (String) -> Void

    func makeNSView(context: Context) -> SettingsMenuNSView {
        let view = SettingsMenuNSView()
        view.onQuit = onQuit
        view.onToggleHTTPLoopback = onToggleHTTPLoopback
        view.onChooseModel = onChooseModel
        view.onUseDefaultModel = onUseDefaultModel
        view.onSelectModelID = onSelectModelID
        return view
    }

    func updateNSView(_ view: SettingsMenuNSView, context: Context) {
        view.onQuit = onQuit
        view.onToggleHTTPLoopback = onToggleHTTPLoopback
        view.onChooseModel = onChooseModel
        view.onUseDefaultModel = onUseDefaultModel
        view.onSelectModelID = onSelectModelID
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SettingsMenuNSView, context: Context)
        -> CGSize?
    {
        nsView.intrinsicContentSize
    }
}

final class SettingsMenuNSView: NSView {
    var onQuit: () -> Void = {}
    var onToggleHTTPLoopback: (Bool) -> Void = { _ in }
    var onChooseModel: () -> Void = {}
    var onUseDefaultModel: () -> Void = {}
    var onSelectModelID: (String) -> Void = { _ in }

    private let icon = NSImageView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        icon.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings")?
            .withSymbolConfiguration(config)
        icon.contentTintColor = .labelColor
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 14),
            icon.heightAnchor.constraint(equalToConstant: 14),
        ])
        setAccessibilityIdentifier("settings-menu")
        setAccessibilityRole(.button)
        setAccessibilityLabel("Settings")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var intrinsicContentSize: NSSize { NSSize(width: 16, height: 16) }
    override var isFlipped: Bool { true }

    override func mouseDown(with event: NSEvent) {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let login = NSMenuItem(
            title: "Open at Login",
            action: #selector(toggleLogin),
            keyEquivalent: ""
        )
        login.target = self
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)

        let http = NSMenuItem(
            title: "HTTP Loopback (\(ImmersiveTranslate.port()))",
            action: #selector(toggleHTTP),
            keyEquivalent: ""
        )
        http.target = self
        http.state = LoopbackPreference.isEnabled() ? .on : .off
        menu.addItem(http)
        menu.addItem(.separator())

        // The active checkpoint, then the catalog. Both entries are first-class: the
        // default is `ModelCatalog.defaultModel`, not a Gemma-shaped assumption, and an
        // uninstalled candidate is listed but disabled rather than hidden.
        let active = NSMenuItem(
            title: ModelPath.displayName(),
            action: nil,
            keyEquivalent: ""
        )
        active.isEnabled = false
        menu.addItem(active)

        let installed = NSMenuItem(title: "Installed Models", action: nil, keyEquivalent: "")
        let installedSub = NSMenu()
        let resolvedPath = ModelPath.llamaGGUF()
        for model in ModelCatalog.all {
            let path = ModelPath.applicationSupportFile(for: model).path
            let item = NSMenuItem(
                title: model.name,
                action: #selector(selectModel(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = model.id
            item.state = resolvedPath == path ? .on : .off
            item.isEnabled = FileManager.default.fileExists(atPath: path)
            installedSub.addItem(item)
        }
        installed.submenu = installedSub
        menu.addItem(installed)

        let choose = NSMenuItem(
            title: "Choose Model…",
            action: #selector(chooseModel),
            keyEquivalent: ""
        )
        choose.target = self
        menu.addItem(choose)

        let useDefault = NSMenuItem(
            title: "Use Default Model",
            action: #selector(useDefaultModel),
            keyEquivalent: ""
        )
        useDefault.target = self
        useDefault.isEnabled = ModelPreference.hasCustomPath()
        menu.addItem(useDefault)
        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        menu.popUp(
            positioning: nil,
            at: NSPoint(x: bounds.maxX - menu.size.width, y: bounds.maxY + 4),
            in: self
        )
    }

    @objc private func toggleLogin() {
        LoginItem.setEnabled(!LoginItem.isEnabled)
    }

    @objc private func toggleHTTP() {
        onToggleHTTPLoopback(!LoopbackPreference.isEnabled())
    }

    @objc private func chooseModel() {
        onChooseModel()
    }

    @objc private func useDefaultModel() {
        onUseDefaultModel()
    }

    @objc private func selectModel(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        onSelectModelID(id)
    }

    @objc private func quit() {
        onQuit()
    }
}
