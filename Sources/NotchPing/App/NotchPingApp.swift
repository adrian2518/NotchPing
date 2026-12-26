import AppKit

@main
struct NotchPingApp {
    static func main() {
        MainActor.assumeIsolated {
            #if DEBUG
                // development tools (probes, snapshots, icon generator): see Lab/LabCommands.swift
                if LabCommands.run(CommandLine.arguments) { return }
            #endif
            let app = NSApplication.shared
            let delegate = AppDelegate()
            app.delegate = delegate
            app.setActivationPolicy(.accessory)  // no Dock icon unless the user asks for it
            app.run()
        }
    }
}
