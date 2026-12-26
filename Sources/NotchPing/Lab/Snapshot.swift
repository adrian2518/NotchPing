#if DEBUG
    import AppKit
    import NotchPingCore
    import SwiftUI

    /// `NotchPing --snapshot <carpeta>` renderiza cada estado de la UI a PNG (sin abrir la app).
    /// Útil para revisar el diseño sin permisos de captura de pantalla.
    @MainActor
    enum Snapshot {
        static func run(into dir: String) {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

            let samples: [NotificationPayload] = [
                .init(title: "Marta", body: "¿Vamos a comer algo al mediodía? Te espero en la puerta.", app: "Telegram"),
                .init(title: "Reunión en 10 minutos", body: "Daily del equipo · Sala 2", app: "Calendario"),
                .init(title: "Build terminado", body: "swift build · 0 errores", app: "Terminal", icon: "hammer.fill"),
                .init(title: "Factura #2041", app: "Mail"),
            ]

            func render(_ name: String, prepare: (NotchModel) -> Void) {
                let suite = "notchping.snapshot"
                UserDefaults().removePersistentDomain(forName: suite)
                let model = NotchModel(settings: Settings(defaults: UserDefaults(suiteName: suite)!))
                prepare(model)
                let view = NotchRootView(model: model)
                    .frame(width: 640, height: 380, alignment: .top)
                    .background(Color(white: 0.35))  // "fondo de pantalla" para ver el contraste
                    .overlay(alignment: .top) {
                        // contorno del notch de hardware (esa zona no tiene píxeles en la pantalla real)
                        Rectangle().stroke(Color.red.opacity(0.8), lineWidth: 1)
                            .frame(width: model.metrics.width, height: model.metrics.height)
                            .allowsHitTesting(false)
                    }
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                guard let image = renderer.nsImage,
                    let tiff = image.tiffRepresentation,
                    let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
                else {
                    print("no pude renderizar \(name)"); return
                }
                let path = "\(dir)/\(name).png"
                try? png.write(to: URL(fileURLWithPath: path))
                print("ok \(path)  (cuerpo \(model.bodySize), notch \(model.metrics.width)x\(model.metrics.height))")
            }

            render("1-idle") { _ in }
            render("2-peek") { $0.post(samples[0]) }
            render("3-idle-unread") { m in
                m.post(samples[0]); m.post(samples[1]); m.debugSet(.idle)
            }
            render("4-expanded") { m in
                samples.reversed().forEach { m.post($0) }
                m.debugSet(.expanded)
            }
            render("5-empty") { $0.debugSet(.expanded) }

            let long = NotificationPayload(
                title: "Equipo Backend · Lucía Fernández",
                body:
                    "Che, ya mergeé el PR del refactor de pagos. Falta que alguien revise la migración de la tabla de órdenes antes del deploy de las 18:00, porque toca índices y puede bloquear escrituras unos minutos si no se hace en la ventana. ¿Podés mirarla vos? Te dejé comentarios en las líneas más delicadas.",
                bundleId: "com.apple.mail")
            render("6-peek-long") { $0.post(long) }
            render("7-expanded-long") { m in
                m.post(long); m.post(samples[0]); m.post(samples[1]); m.debugSet(.expanded)
            }
            render("9-actions") { m in
                m.post(
                    NotificationPayload(title: "Reunión de equipo", body: "Empieza en 10 minutos", bundleId: "com.apple.iCal"),
                    banner: BannerInfo(id: "x1", actions: ["Posponer", "Terminado"], canReply: false))
                m.post(
                    NotificationPayload(title: "Lucía", body: "¿Llegaste bien?", bundleId: "net.whatsapp.WhatsApp"),
                    banner: BannerInfo(id: "x2", actions: [], canReply: true))
                m.debugSet(.expanded)
            }
            render("10-reply") { m in
                let id = m.post(
                    NotificationPayload(title: "Lucía", body: "¿Llegaste bien?", bundleId: "net.whatsapp.WhatsApp"),
                    banner: BannerInfo(id: "x2", actions: [], canReply: true))
                m.post(samples[0])
                if let id { m.startReply(id); m.replyText = "Sí, recién llego" }
            }
            render("11-icons-2") { m in
                m.post(NotificationPayload(title: "A", bundleId: "net.whatsapp.WhatsApp"))
                m.post(NotificationPayload(title: "B", bundleId: "net.whatsapp.WhatsApp"))
                for t in ["C", "D", "E", "F"] { m.post(NotificationPayload(title: t, bundleId: "ru.keepcoder.Telegram")) }
                m.debugSet(.idle)
            }
            render("12-icons-3") { m in
                m.post(NotificationPayload(title: "A", bundleId: "net.whatsapp.WhatsApp"))
                m.post(NotificationPayload(title: "B", bundleId: "ru.keepcoder.Telegram"))
                m.post(NotificationPayload(title: "C", bundleId: "com.apple.mail"))
                m.debugSet(.idle)
            }
            render("13-icons-many") { m in
                for b in ["com.apple.iCal", "com.apple.mail", "ru.keepcoder.Telegram", "net.whatsapp.WhatsApp", "com.apple.reminders"] {
                    m.post(NotificationPayload(title: "x", bundleId: b))
                }
                m.debugSet(.idle)
            }
            render("8-privacy") { m in
                m.settings.manualMode = .privacy
                m.post(samples[0]); m.post(samples[1]); m.debugSet(.expanded)
            }
        }
    }

    /// `NotchPing --demo-collapse <carpeta>`: abre el panel real, lo expande, lo colapsa y guarda
    /// cuadros de la animación para revisar cómo se comporta el contenido mientras el contenedor se achica.
    @MainActor
    enum DemoCollapse {
        static var controller: NotchWindowController?
        static var model: NotchModel?

        static func run(into dir: String) {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)

            let suite = "notchping.demo"
            UserDefaults().removePersistentDomain(forName: suite)
            let m = NotchModel(settings: Settings(defaults: UserDefaults(suiteName: suite)!))
            model = m
            controller = NotchWindowController(model: m)
            controller?.show()

            let samples: [NotificationPayload] = [
                .init(title: "Marta", body: "¿Vamos a comer algo al mediodía? Te espero en la puerta.", app: "Telegram"),
                .init(title: "Reunión en 10 minutos", body: "Daily del equipo · Sala 2", app: "Calendario"),
                .init(title: "Build terminado", body: "swift build · 0 errores", app: "Terminal", icon: "hammer.fill"),
            ]
            samples.reversed().forEach { m.post($0) }
            m.debugSet(.expanded)

            func capture(_ name: String) {
                guard let view = controller?.contentView,
                    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
                else { return }
                view.cacheDisplay(in: view.bounds, to: rep)
                // recortamos la franja superior donde vive el notch
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
                }
            }

            // 1) esperar a que termine de expandirse, 2) colapsar y capturar cuadros
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                capture("0-expandido")
                m.debugSet(.idle)
                for ms in [30, 70, 110, 160, 240] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(ms)) { capture("1-colapso-\(ms)ms") }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { NSApp.terminate(nil) }
            }
            app.run()
        }
    }

    /// `NotchPing --settings-shot <carpeta>`: captura cada panel de la ventana de configuración (ventana real, sin permisos).
    @MainActor
    enum SettingsShot {
        static func run(dir: String) {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let settings = Settings()
            let model = NotchModel(settings: settings)
            let controls = SettingsControls()
            controls.refresh()
            for pane in SettingsPane.allCases {
                let hosting = NSHostingController(
                    rootView: SettingsView(settings: settings, model: model, controls: controls, initial: pane))
                let w = NSWindow(contentViewController: hosting)
                w.styleMask = [.titled, .closable, .fullSizeContentView]
                w.titlebarAppearsTransparent = true
                w.title = "NotchPing"
                w.setContentSize(NSSize(width: 720, height: 500))
                w.setFrameOrigin(NSPoint(x: -3000, y: -3000))
                w.orderFrontRegardless()
                RunLoop.main.run(until: Date().addingTimeInterval(0.8))
                guard let view = w.contentView?.superview ?? w.contentView,
                    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
                else { continue }
                view.cacheDisplay(in: view.bounds, to: rep)
                let path = "\(dir)/settings-\(pane.rawValue).png"
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                print("ok \(path)")
                w.close()
            }
        }
    }
#endif
