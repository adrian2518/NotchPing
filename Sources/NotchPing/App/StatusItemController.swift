import AppKit
import Combine
import NotchPingCore

/// The menu bar icon and its menu, plus the Dock icon (both optional, see Settings → General).
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let coordinator: AppCoordinator
    private let item: NSStatusItem
    private var observers = Set<AnyCancellable>()

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        updateIcon()
        applyPresence()

        // the icon reflects the effective mode
        coordinator.model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateIcon() }
        }.store(in: &observers)
        coordinator.settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.applyPresence() }
        }.store(in: &observers)
    }

    private func updateIcon() {
        let image = MenuBarIcon.image(mode: coordinator.model.effectiveMode)
        if item.button?.image !== image { item.button?.image = image }
    }

    /// Shows or hides the menu bar and Dock icons according to the settings.
    private func applyPresence() {
        let settings = coordinator.settings
        item.isVisible = settings.showMenuBarIcon
        let policy: NSApplication.ActivationPolicy = settings.showInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        if policy == .regular {
            NSApp.applicationIconImage = nil  // the bundle's AppIcon
        } else if coordinator.isSettingsVisible {
            // switching to .accessory deactivates the app and orders its windows out: bring Settings back
            // once the switch is done (without the delay the system hides it again)
            for delay in [0.05, 0.25] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    NSApp.unhide(nil)
                    self?.coordinator.showSettings()
                }
            }
        }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for entry in buildMenu(includeQuit: true).items {
            entry.menu?.removeItem(entry)
            menu.addItem(entry)
        }
    }

    func buildMenu(includeQuit: Bool) -> NSMenu {
        let menu = NSMenu()
        let model = coordinator.model
        let settings = coordinator.settings

        var status = String(localized: "Mode: \(model.effectiveMode.label)")
        if model.inCall {
            let apps = model.callApps.isEmpty ? "" : " (\(model.callApps.joined(separator: ", ")))"
            status += " · " + String(localized: "in a call") + apps
        }
        menu.addItem(ClosureMenuItem(status, enabled: false))
        if coordinator.permissionsMissing {
            menu.addItem(ClosureMenuItem(String(localized: "⚠︎ Missing permissions (see Settings → Permissions)"), enabled: false))
        }
        menu.addItem(.separator())

        let modes = NSMenu()
        for mode in NotchMode.allCases {
            modes.addItem(ClosureMenuItem(mode.label, checked: settings.manualMode == mode) { settings.manualMode = mode })
        }
        let modeItem = NSMenuItem(title: String(localized: "Mode"), action: nil, keyEquivalent: "")
        modeItem.submenu = modes
        menu.addItem(modeItem)
        menu.addItem(ClosureMenuItem(String(localized: "I'm in a call"), checked: settings.manualInCall) { settings.manualInCall.toggle() })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(String(localized: "Send test notification")) { [weak self] in self?.coordinator.sendTest() })
        menu.addItem(ClosureMenuItem(String(localized: "Clear all"), enabled: !model.items.isEmpty) { model.clearAll() })
        menu.addItem(.separator())
        let prefs = ClosureMenuItem(String(localized: "Settings…")) { [weak self] in self?.coordinator.showSettings() }
        prefs.keyEquivalent = ","
        menu.addItem(prefs)
        if includeQuit {
            menu.addItem(.separator())
            menu.addItem(ClosureMenuItem(String(localized: "Quit NotchPing")) { NSApp.terminate(nil) })
        }
        return menu
    }
}
