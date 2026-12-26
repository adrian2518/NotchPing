#if DEBUG
    import AppKit
    import NotchPingCore
    import SwiftUI

    /// `NotchPing --readme-shots <dir>`: renders the README screenshots with made-up content and isolated settings
    /// (never the user's notifications or preferences).
    @MainActor
    enum ReadmeShots {
        private static let suite = "notchping.readme-shots"

        static func run(dir: String) {
            NSApplication.shared.setActivationPolicy(.accessory)
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

            let messages = "com.apple.MobileSMS"
            let calendar = "com.apple.iCal"
            let mail = "com.apple.mail"
            let reminders = "com.apple.reminders"

            shot("peek", dir: dir, height: 190) { m in
                m.post(NotificationPayload(title: "Alex Rivera", body: "Lunch at noon? I'll wait for you at the door.", bundleId: messages))
            }
            shot("list", dir: dir, height: 375) { m in
                m.post(NotificationPayload(title: "Invoice #2041", body: "Your receipt from Example Store", bundleId: mail))
                m.post(NotificationPayload(title: "Build finished", body: "swift build · 0 errors", app: "Terminal", icon: "hammer.fill"))
                m.post(
                    NotificationPayload(title: "Team sync", body: "Starts in 10 minutes · Room 2", bundleId: calendar),
                    banner: BannerInfo(id: "c", actions: ["Snooze"], canReply: false))
                m.post(
                    NotificationPayload(title: "Alex Rivera", body: "Lunch at noon? I'll wait for you at the door.", bundleId: messages),
                    banner: BannerInfo(id: "m", actions: [], canReply: true))
                m.debugSet(.expanded)
            }
            shot("reply", dir: dir, height: 225) { m in
                m.post(NotificationPayload(title: "Team sync", body: "Starts in 10 minutes · Room 2", bundleId: calendar))
                let id = m.post(
                    NotificationPayload(title: "Alex Rivera", body: "Lunch at noon? I'll wait for you at the door.", bundleId: messages),
                    banner: BannerInfo(id: "m", actions: [], canReply: true))
                if let id {
                    m.startReply(id)
                    m.replyText = "Sure, see you there!"
                }
            }
            shot("idle", dir: dir, height: 120) { m in
                m.post(NotificationPayload(title: "a", bundleId: reminders))
                m.post(NotificationPayload(title: "b", bundleId: mail))
                m.post(NotificationPayload(title: "c", bundleId: messages))
                m.post(NotificationPayload(title: "d", bundleId: messages))
                m.debugSet(.idle)
            }
            settingsShot(dir: dir)
        }

        private static func isolatedSettings() -> Settings {
            UserDefaults().removePersistentDomain(forName: suite)
            let settings = Settings(defaults: UserDefaults(suiteName: suite)!)
            settings.learn(id: "com.apple.MobileSMS", name: "Messages")
            settings.learn(id: "com.apple.mail", name: "Mail")
            return settings
        }

        private static func shot(_ name: String, dir: String, height: CGFloat = 400, prepare: (NotchModel) -> Void) {
            let model = NotchModel(settings: isolatedSettings())
            prepare(model)
            let width: CGFloat = 1000
            let menuBar = model.metrics.height
            let view = ZStack(alignment: .top) {
                LinearGradient(
                    colors: [
                        Color(red: 0.16, green: 0.20, blue: 0.42), Color(red: 0.45, green: 0.27, blue: 0.55),
                        Color(red: 0.93, green: 0.55, blue: 0.45),
                    ],
                    startPoint: .top, endPoint: .bottom)
                // menu bar
                HStack(spacing: 18) {
                    Image(systemName: "apple.logo").font(.system(size: 15, weight: .medium))
                    Text("Finder").font(.system(size: 13, weight: .bold))
                    ForEach(["File", "Edit", "View", "Go", "Window"], id: \.self) { Text($0).font(.system(size: 13)) }
                    Spacer()
                    Image(systemName: "wifi").font(.system(size: 13, weight: .medium))
                    Image(systemName: "battery.75percent").font(.system(size: 15))
                    Text("Mon 9:41").font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(width: width, height: menuBar)
                .background(.black.opacity(0.18))
                NotchRootView(model: model)
                    .frame(width: width, height: height, alignment: .top)
            }
            .frame(width: width, height: height, alignment: .top)
            .environment(\.colorScheme, .dark)
            capture(NSHostingView(rootView: view), size: NSSize(width: width, height: height), to: "\(dir)/\(name).png")
        }

        /// Renders a view in a real (off-screen) window: correct colors and native controls such as text fields.
        private static func capture(_ content: NSView, size: NSSize, to path: String) {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            w.contentView = content
            w.appearance = NSAppearance(named: .darkAqua)
            w.colorSpace = .sRGB
            w.setFrameOrigin(NSPoint(x: -4000, y: -4000))
            w.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))  // let the open animations finish
            guard let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return }
            content.cacheDisplay(in: content.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            print("ok \(path)")
            w.close()
        }

        private static func settingsShot(dir: String) {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let settings = isolatedSettings()
            let model = NotchModel(settings: settings)
            let controls = SettingsControls()
            controls.refresh()
            controls.hasAccessibility = true  // the screenshot shows the app as set up
            controls.hasDiskAccess = true
            let hosting = NSHostingController(
                rootView: SettingsView(settings: settings, model: model, controls: controls, initial: .general))
            let w = NSWindow(contentViewController: hosting)
            w.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.title = "NotchPing"
            w.appearance = NSAppearance(named: .darkAqua)
            w.setContentSize(NSSize(width: 720, height: 500))
            w.setFrameOrigin(NSPoint(x: -3000, y: -3000))
            w.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(1.0))
            guard let view = w.contentView?.superview ?? w.contentView,
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            let path = "\(dir)/settings.png"
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            print("ok \(path)")
            w.close()
            UserDefaults().removePersistentDomain(forName: suite)
        }

    }
#endif
