#if DEBUG
    import AppKit

    /// Development tools, compiled only in debug builds (`swift build`, `swift run NotchPing --…`).
    ///
    /// They were used to reverse-engineer Notification Center (AX tree, actions, timings) and to render
    /// snapshots and the app icon. Release builds (`scripts/bundle.sh`) do not contain any of this.
    @MainActor
    enum LabCommands {
        /// Runs the tool named in `args`, if any. Returns true if one ran (the app must not start).
        static func run(_ args: [String]) -> Bool {
            func value(_ flag: String, _ count: Int) -> [String]? {
                guard let i = args.firstIndex(of: flag), i + count < args.count else { return nil }
                return Array(args[(i + 1)...(i + count)])
            }
            if let v = value("--snapshot", 1) { _ = NSApplication.shared; Snapshot.run(into: v[0]); return true }
            if let v = value("--probe", 1) { Probe.run(outputPath: v[0]); return true }
            if let v = value("--demo-collapse", 1) { DemoCollapse.run(into: v[0]); return true }
            if let v = value("--probe-actions", 1) { ProbeActions.run(outputPath: v[0]); return true }
            if let v = value("--ax-experiment", 2) { AXExperiment.run(outputPath: v[0], strategy: v[1]); return true }
            if let v = value("--ax-actions", 3) {
                let text = args.firstIndex(of: "--ax-actions").flatMap { $0 + 4 < args.count ? args[$0 + 4] : nil }
                AXActions.run(outputPath: v[0], seconds: Double(v[1]) ?? 60, hidden: v[2] == "hidden", sendText: text)
                return true
            }
            if let v = value("--ax-queue", 2) { AXQueue.run(outputPath: v[0], seconds: Double(v[1]) ?? 120); return true }
            if let v = value("--ax-nc", 2) { AXNC.run(outputPath: v[0], seconds: Double(v[1]) ?? 120); return true }
            if let v = value("--ax-track", 2) { AXTrack.run(outputPath: v[0], seconds: Double(v[1]) ?? 10); return true }
            if let v = value("--ax-probe", 2) { AXProbe.run(outputPath: v[0], seconds: Double(v[1]) ?? 20); return true }
            if let v = value("--watch", 2) { Watch.run(outputPath: v[0], seconds: Double(v[1]) ?? 20); return true }
            if let v = value("--settings-shot", 1) { SettingsShot.run(dir: v[0]); return true }
            if let v = value("--make-icon", 1) { MakeIcon.run(dir: v[0]); return true }
            if let v = value("--design-sheet", 1) { DesignSheet.run(dir: v[0]); return true }
            if let v = value("--readme-shots", 1) { ReadmeShots.run(dir: v[0]); return true }
            return false
        }
    }
#endif
