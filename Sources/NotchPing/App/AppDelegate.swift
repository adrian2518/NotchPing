import AppKit

/// App lifecycle. Wiring lives in `AppCoordinator`; menus in `StatusItemController` and `MainMenu`.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let coordinator = AppCoordinator()
    private var statusItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        coordinator.start()
        statusItem = StatusItemController(coordinator: coordinator)
        NSApp.mainMenu = MainMenu.build(showSettings: { [weak self] in self?.coordinator.showSettings() })
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()  // puts the banner window back and closes held banners
    }

    /// Opening the app again (Spotlight, Applications, Dock icon) shows Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        coordinator.showSettings()
        return false
    }

    /// Dock icon menu: the same quick actions as the menu bar (macOS adds Quit itself).
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        statusItem?.buildMenu(includeQuit: false)
    }
}
