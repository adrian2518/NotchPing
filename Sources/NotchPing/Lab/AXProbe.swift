#if DEBUG
    import AppKit
    import ApplicationServices

    /// `open -n NotchPing.app --args --ax-probe <archivo> <segundos>`
    /// Mira, vía Accesibilidad, la ventana de banners de Notification Center mientras llega un aviso.
    /// Registra roles, acciones y *largos* de texto (nunca el texto) y los tiempos de aparición.
    enum AXProbe {
        static func run(outputPath: String, seconds: Double) {
            var out = ""
            func save() { try? out.write(toFile: outputPath, atomically: true, encoding: .utf8) }

            let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            let trusted = AXIsProcessTrustedWithOptions(opts)
            out += "AXIsProcessTrusted = \(trusted)\n"
            guard trusted else {
                out += "Falta el permiso de Accesibilidad para NotchPing.app.\n"
                return save()
            }

            guard let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else {
                out += "No encuentro el proceso com.apple.notificationcenterui\n"
                return save()
            }
            let app = AXUIElementCreateApplication(nc.processIdentifier)
            out += "NotificationCenter pid=\(nc.processIdentifier)\n"

            let start = Date()
            var last = ""
            while Date().timeIntervalSince(start) < seconds {
                var tree = ""
                let windows = attr(app, "AXWindows") as? [AXUIElement] ?? []
                tree += "windows=\(windows.count)\n"
                for w in windows { dump(w, depth: 1, into: &tree) }
                if tree != last {
                    out += String(format: "\n+%.2fs  now=%.2f\n", Date().timeIntervalSince(start), Date().timeIntervalSince1970) + tree
                    last = tree
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
            save()
        }

        private static func attr(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
            var v: CFTypeRef?
            return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
        }

        private static func dump(_ e: AXUIElement, depth: Int, into out: inout String) {
            guard depth <= 10 else { return }
            let pad = String(repeating: "  ", count: depth)
            var parts: [String] = [(attr(e, "AXRole") as? String) ?? "?"]
            if let s = attr(e, "AXSubrole") as? String { parts.append("subrole=\(s)") }
            if let s = attr(e, "AXIdentifier") as? String, !s.isEmpty { parts.append("id=\(s)") }
            for key in ["AXTitle", "AXValue", "AXDescription", "AXHelp"] {
                if let s = attr(e, key) as? String, !s.isEmpty { parts.append("\(key)=len\(s.count)") }
            }
            var names: CFArray?
            if AXUIElementCopyActionNames(e, &names) == .success, let n = names as? [String], !n.isEmpty {
                parts.append("actions=\(n.map { $0.replacingOccurrences(of: "\n", with: " ") })")
            }
            if let pos = attr(e, "AXPosition"), let size = attr(e, "AXSize") {
                var p = CGPoint.zero, s = CGSize.zero
                AXValueGetValue(pos as! AXValue, .cgPoint, &p)
                AXValueGetValue(size as! AXValue, .cgSize, &s)
                parts.append(String(format: "frame=(%.0f,%.0f %.0fx%.0f)", p.x, p.y, s.width, s.height))
            }
            out += pad + parts.joined(separator: " ") + "\n"

            let kids = attr(e, "AXChildren") as? [AXUIElement] ?? []
            for k in kids.prefix(25) { dump(k, depth: depth + 1, into: &out) }
        }
    }

    /// `open -n NotchPing.app --args --ax-track <archivo> <segundos>`
    /// Sigue la posición del banner nativo cada ~2 ms desde que aparece hasta que desaparece.
    /// Sirve para ver cuánto de él llega a quedar visible aunque lo cerremos enseguida.
    enum AXTrack {
        static func run(outputPath: String, seconds: Double) {
            var out = ""
            func save() { try? out.write(toFile: outputPath, atomically: true, encoding: .utf8) }
            guard AXIsProcessTrusted() else { out = "sin permiso de Accesibilidad\n"; return save() }
            guard let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else {
                return
            }
            let app = AXUIElementCreateApplication(nc.processIdentifier)
            AXUIElementSetMessagingTimeout(app, 0.3)

            func attr(_ e: AXUIElement, _ n: String) -> CFTypeRef? {
                var v: CFTypeRef?
                return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
            }
            func findBanner(_ e: AXUIElement, _ d: Int) -> AXUIElement? {
                guard d <= 8 else { return nil }
                if (attr(e, "AXSubrole") as? String) == "AXNotificationCenterBanner" { return e }
                for c in (attr(e, "AXChildren") as? [AXUIElement]) ?? [] { if let b = findBanner(c, d + 1) { return b } }
                return nil
            }
            func position(_ e: AXUIElement) -> CGPoint? {
                guard let v = attr(e, "AXPosition") else { return nil }
                var p = CGPoint.zero
                AXValueGetValue(v as! AXValue, .cgPoint, &p)
                return p
            }

            let start = Date()
            var banner: AXUIElement?
            var t0: Date?
            var lastX = -99999
            while Date().timeIntervalSince(start) < seconds {
                if banner == nil {
                    for w in (attr(app, "AXWindows") as? [AXUIElement]) ?? [] where (attr(w, "AXSubrole") as? String) == "AXSystemDialog" {
                        if let b = findBanner(w, 0) { banner = b; t0 = Date(); out += "banner visto\n"; break }
                    }
                }
                if let b = banner, let t0 {
                    let ms = Int(Date().timeIntervalSince(t0) * 1000)
                    if let p = position(b) {
                        if Int(p.x) != lastX { out += "+\(ms)ms x=\(Int(p.x)) y=\(Int(p.y))\n"; lastX = Int(p.x) }
                    } else {
                        out += "+\(ms)ms DESAPARECIÓ\n"
                        banner = nil; lastX = -99999
                    }
                }
                usleep(1500)
            }
            save()
        }
    }

    /// `open -n NotchPing.app --args --ax-experiment <archivo> <estrategia>`
    /// Prueba formas de sacar el banner nativo ANTES de que termine de deslizarse.
    /// Estrategias: attrs | close | move | cancel | buttons
    enum AXExperiment {
        static func run(outputPath: String, strategy: String) {
            var out = "estrategia=\(strategy)\n"
            func save() { try? out.write(toFile: outputPath, atomically: true, encoding: .utf8) }
            guard AXIsProcessTrusted() else { out += "sin permiso\n"; return save() }
            guard let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else {
                return
            }
            let app = AXUIElementCreateApplication(nc.processIdentifier)
            AXUIElementSetMessagingTimeout(app, 0.3)

            func attr(_ e: AXUIElement, _ n: String) -> CFTypeRef? {
                var v: CFTypeRef?
                return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
            }
            func find(_ e: AXUIElement, _ d: Int, _ path: [AXUIElement]) -> [AXUIElement]? {
                guard d <= 8 else { return nil }
                let here = path + [e]
                if (attr(e, "AXSubrole") as? String) == "AXNotificationCenterBanner" { return here }
                for c in (attr(e, "AXChildren") as? [AXUIElement]) ?? [] { if let p = find(c, d + 1, here) { return p } }
                return nil
            }
            func pos(_ e: AXUIElement) -> CGPoint? {
                guard let v = attr(e, "AXPosition") else { return nil }
                var p = CGPoint.zero
                AXValueGetValue(v as! AXValue, .cgPoint, &p)
                return p
            }
            func settable(_ e: AXUIElement, _ name: String) -> String {
                var s: DarwinBoolean = false
                let r = AXUIElementIsAttributeSettable(e, name as CFString, &s)
                return r == .success ? (s.boolValue ? "sí" : "no") : "err\(r.rawValue)"
            }
            func describe(_ e: AXUIElement) -> String {
                var names: CFArray?
                AXUIElementCopyActionNames(e, &names)
                return
                    "\(attr(e, "AXRole") as? String ?? "?")/\(attr(e, "AXSubrole") as? String ?? "-") acciones=\((names as? [String]) ?? [])"
            }

            // esperar el banner
            let waitStart = Date()
            var path: [AXUIElement]?
            while path == nil, Date().timeIntervalSince(waitStart) < 14 {
                for w in (attr(app, "AXWindows") as? [AXUIElement]) ?? [] where (attr(w, "AXSubrole") as? String) == "AXSystemDialog" {
                    if let p = find(w, 0, []) { path = [w] == [w] ? [w] + p.dropFirst(0) : p; path = p; break }
                }
                usleep(1000)
            }
            guard let path, let banner = path.last else { out += "no apareció banner\n"; return save() }
            let t0 = Date()
            func ms() -> Int { Int(Date().timeIntervalSince(t0) * 1000) }
            out += "detectado x=\(pos(banner).map { Int($0.x) } ?? -1)\n"

            switch strategy {
            case "attrs":
                for (i, e) in path.enumerated() {
                    out +=
                        "[\(i)] \(describe(e)) | posición modificable=\(settable(e, "AXPosition")) tamaño=\(settable(e, "AXSize")) oculto=\(settable(e, "AXHidden"))\n"
                }
                var names: CFArray?
                AXUIElementCopyAttributeNames(banner, &names)
                out += "atributos del banner: \((names as? [String]) ?? [])\n"
                for c in (attr(banner, "AXChildren") as? [AXUIElement]) ?? [] { out += "  hijo: \(describe(c))\n" }
                return save()
            case "buttons":
                func walk(_ e: AXUIElement, _ d: Int) {
                    guard d <= 6 else { return }
                    out += String(repeating: "  ", count: d) + describe(e) + "\n"
                    for c in (attr(e, "AXChildren") as? [AXUIElement]) ?? [] { walk(c, d + 1) }
                }
                walk(banner, 0)
                return save()
            case "close":
                var names: CFArray?
                AXUIElementCopyActionNames(banner, &names)
                if let n = (names as? [String])?.last(where: { $0.hasPrefix("Name:") }) {
                    out += "+\(ms())ms acción \(n.prefix(20)) → \(AXUIElementPerformAction(banner, n as CFString).rawValue)\n"
                }
            case "move":
                var p = CGPoint(x: 4000, y: 46)
                if let v = AXValueCreate(.cgPoint, &p) {
                    let r = AXUIElementSetAttributeValue(banner, "AXPosition" as CFString, v)
                    out += "+\(ms())ms mover banner → resultado \(r.rawValue)\n"
                }
            case "movewin":
                // ventana contenedora fuera de pantalla + cerrar el banner; se restaura al final
                let window = path[0]
                let original = pos(window) ?? .zero
                func setPos(_ e: AXUIElement, _ x: CGFloat, _ y: CGFloat) -> Int32 {
                    var p = CGPoint(x: x, y: y)
                    guard let v = AXValueCreate(.cgPoint, &p) else { return -1 }
                    return AXUIElementSetAttributeValue(e, "AXPosition" as CFString, v).rawValue
                }
                func cgBounds() -> String {
                    let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
                    return list.filter {
                        ($0[kCGWindowOwnerName as String] as? String) == "NotificationCenter"
                            && ($0[kCGWindowLayer as String] as? Int ?? 0) > 0
                    }
                    .map { w -> String in
                        let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
                        return "x=\(b["X"] ?? "?") y=\(b["Y"] ?? "?") \(b["Width"] ?? "?")x\(b["Height"] ?? "?")"
                    }.joined(separator: " | ")
                }
                out += "ventana original en \(original)\n"
                out += "+\(ms())ms CG antes: \(cgBounds())\n"
                out += "+\(ms())ms mover ventana → \(setPos(window, 6000, 0))\n"
                var names: CFArray?
                AXUIElementCopyActionNames(banner, &names)
                if let n = (names as? [String])?.last(where: { $0.hasPrefix("Name:") }) {
                    out += "+\(ms())ms cerrar → \(AXUIElementPerformAction(banner, n as CFString).rawValue)\n"
                }
                var last = -99999
                let restored = false
                while Date().timeIntervalSince(t0) < 1.6 {
                    if let p = pos(banner) {
                        if Int(p.x) != last {
                            out +=
                                "+\(ms())ms banner x=\(Int(p.x)) | ventana x=\(pos(window).map { Int($0.x) } ?? -1) | CG: \(cgBounds())\n";
                            last = Int(p.x)
                        }
                    } else if !restored {
                        out += "+\(ms())ms DESAPARECIÓ\n"
                    }
                    usleep(1500)
                }
                out += "restaurar ventana → \(setPos(window, original.x, original.y)) ; CG después: \(cgBounds())\n"
                return save()
            case "cancel":
                out += "+\(ms())ms AXCancel → \(AXUIElementPerformAction(banner, "AXCancel" as CFString).rawValue)\n"
            default: break
            }

            // seguir la posición ~1,5 s
            var last = -99999
            var gone = false
            while Date().timeIntervalSince(t0) < 1.6 {
                if let p = pos(banner) {
                    if Int(p.x) != last { out += "+\(ms())ms x=\(Int(p.x))\n"; last = Int(p.x) }
                } else if !gone {
                    out += "+\(ms())ms DESAPARECIÓ\n"; gone = true
                }
                usleep(1500)
            }
            save()
        }
    }

    /// `open -n NotchPing.app --args --ax-actions <archivo> <segundos> <visible|hidden>`
    /// Experimento: cuando llega el primer banner, vuelca TODO su árbol (botones y acciones nativas),
    /// prueba "Marcar como leído" o "Responder" (sin enviar nada) y después lo cierra.
    /// Los textos de la notificación se registran solo como largos; los nombres de botones y acciones, completos.
    /// Hay que cerrar la NotchPing normal antes (si no, ella cierra el banner primero).
    enum AXActions {
        static func run(outputPath: String, seconds: Double, hidden: Bool, sendText: String? = nil) {
            var out = ""
            func save() { try? out.write(toFile: outputPath, atomically: true, encoding: .utf8) }
            let t0 = Date()
            func ms() -> Int { Int(Date().timeIntervalSince(t0) * 1000) }
            func log(_ s: String) { out += String(format: "[+%5dms] ", ms()) + s + "\n"; save() }

            guard AXIsProcessTrusted() else { log("Falta Accesibilidad"); return }
            guard let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else {
                log("No hay notificationcenterui"); return
            }
            let app = AXUIElementCreateApplication(nc.processIdentifier)
            log("modo: \(hidden ? "banner FUERA de pantalla" : "banner visible"); esperando una notificación…")

            func attr(_ e: AXUIElement, _ n: String) -> CFTypeRef? {
                var v: CFTypeRef?
                return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
            }
            func actions(_ e: AXUIElement) -> [String] {
                var names: CFArray?
                guard AXUIElementCopyActionNames(e, &names) == .success else { return [] }
                return (names as? [String]) ?? []
            }
            func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
            func windows() -> [AXUIElement] { attr(app, "AXWindows") as? [AXUIElement] ?? [] }

            func findBanner(_ e: AXUIElement, _ d: Int) -> AXUIElement? {
                if d > 12 { return nil }
                if (attr(e, "AXSubrole") as? String) == "AXNotificationCenterBanner" { return e }
                for k in kids(e) { if let b = findBanner(k, d + 1) { return b } }
                return nil
            }
            func firstBanner() -> (AXUIElement, AXUIElement)? {
                for w in windows() { if let b = findBanner(w, 0) { return (w, b) } }
                return nil
            }

            func describe(_ e: AXUIElement) -> String {
                let role = (attr(e, "AXRole") as? String) ?? "?"
                var parts = [role]
                if let s = attr(e, "AXSubrole") as? String { parts.append("subrole=\(s)") }
                if let s = attr(e, "AXIdentifier") as? String, !s.isEmpty { parts.append("id=\(s)") }
                let showText = ["AXButton", "AXMenuButton", "AXPopUpButton", "AXRadioButton", "AXCheckBox"].contains(role)
                for key in ["AXTitle", "AXValue", "AXDescription", "AXHelp", "AXPlaceholderValue"] {
                    if let s = attr(e, key) as? String, !s.isEmpty {
                        parts.append(showText && key != "AXValue" ? "\(key)=\"\(s)\"" : "\(key)=len\(s.count)")
                    }
                }
                let acts = actions(e)
                if !acts.isEmpty { parts.append("actions=\(acts.map { $0.replacingOccurrences(of: "\n", with: " ") })") }
                var settable: DarwinBoolean = false
                if AXUIElementIsAttributeSettable(e, "AXValue" as CFString, &settable) == .success, settable.boolValue {
                    parts.append("AXValue-editable")
                }
                if let f = attr(e, "AXFocused") as? Bool { parts.append("focused=\(f)") }
                return parts.joined(separator: " ")
            }
            func dump(_ e: AXUIElement, _ d: Int) {
                guard d <= 14 else { return }
                out += String(repeating: "  ", count: d + 1) + describe(e) + "\n"
                for k in kids(e) { dump(k, d + 1) }
            }
            /// (elemento, nombre de acción) de todo el árbol.
            func allActions(_ e: AXUIElement, _ d: Int = 0) -> [(AXUIElement, String)] {
                guard d <= 14 else { return [] }
                var r = actions(e).map { (e, $0) }
                for k in kids(e) { r += allActions(k, d + 1) }
                return r
            }
            func allElements(_ e: AXUIElement, _ d: Int = 0) -> [AXUIElement] {
                guard d <= 14 else { return [] }
                return [e] + kids(e).flatMap { allElements($0, d + 1) }
            }
            func clean(_ n: String) -> String {
                // "Name:Responder\nTarget:0x0\nSelector:(null)" -> "Responder"
                if let r = n.range(of: "Name:") {
                    let rest = n[r.upperBound...]
                    return String(rest.prefix { $0 != "\n" })
                }
                return n
            }
            func hasWord(_ n: String, _ words: [String]) -> Bool {
                let l = clean(n).lowercased()
                return words.contains { l.contains($0) }
            }
            func setPos(_ w: AXUIElement, _ p: CGPoint) -> AXError {
                var pt = p
                return AXUIElementSetAttributeValue(w, "AXPosition" as CFString, AXValueCreate(.cgPoint, &pt)!)
            }
            func pos(_ w: AXUIElement) -> CGPoint? {
                guard let v = attr(w, "AXPosition") else { return nil }
                var p = CGPoint.zero
                AXValueGetValue(v as! AXValue, .cgPoint, &p)
                return p
            }

            var window: AXUIElement?
            var original: CGPoint?
            defer {
                if let w = window, let o = original { _ = setPos(w, o) }
                log("fin (ventana restaurada)")
            }

            // 1) esperar el banner
            var found: (AXUIElement, AXUIElement)?
            while Date().timeIntervalSince(t0) < seconds {
                if let f = firstBanner() { found = f; break }
                Thread.sleep(forTimeInterval: 0.02)
            }
            guard let (w, banner) = found else { log("no llegó ninguna notificación"); return }
            window = w
            log("banner detectado")
            if hidden {
                original = pos(w)
                let e = setPos(w, CGPoint(x: 30000, y: -30000))
                log("ventana movida fuera de pantalla (AXError \(e.rawValue))")
            }

            // 2) volcar árbol
            out += "--- árbol del banner ---\n"
            dump(banner, 0)
            out += "--- acciones encontradas (limpias) ---\n"
            let acts = allActions(banner)
            for (_, n) in acts { out += "  • \(clean(n))   [\(n.replacingOccurrences(of: "\n", with: " ⏎ "))]\n" }
            save()

            Thread.sleep(forTimeInterval: 0.4)

            // 3) probar una acción segura
            let readWords = ["mark as read", "leído", "leido", "marcar como"]
            let replyWords = ["reply", "respond", "contest"]
            if let (el, n) = acts.first(where: { hasWord($0.1, readWords) }) {
                let r = AXUIElementPerformAction(el, n as CFString)
                log("ACCIÓN «\(clean(n))» → AXError \(r.rawValue) (0 = ok)")
                Thread.sleep(forTimeInterval: 0.6)
                log("¿el banner sigue en el árbol? \(firstBanner() != nil)")
            } else if let (el, n) = acts.first(where: { hasWord($0.1, replyWords) }) {
                let r = AXUIElementPerformAction(el, n as CFString)
                log("ACCIÓN «\(clean(n))» → AXError \(r.rawValue) (0 = ok)")
                Thread.sleep(forTimeInterval: 0.6)
                out += "--- árbol de TODAS las ventanas tras «\(clean(n))» ---\n"
                for win in windows() { dump(win, 0) }
                let fields = windows().flatMap { allElements($0) }.filter {
                    let role = (attr($0, "AXRole") as? String) ?? ""
                    return role == "AXTextField" || role == "AXTextArea"
                }
                log("campos de texto encontrados: \(fields.count)")
                if let f = fields.first {
                    let text = sendText ?? ""
                    let r1 = AXUIElementSetAttributeValue(f, "AXValue" as CFString, text as CFString)
                    log("escribir en el campo (\(text.count) caracteres) → AXError \(r1.rawValue)")
                    Thread.sleep(forTimeInterval: 0.3)
                    log("lectura del campo: largo \((attr(f, "AXValue") as? String)?.count ?? -1)")
                    if sendText != nil {
                        let all = firstBanner().map { allActions($0.1) } ?? []
                        if let (el, n) = all.first(where: { hasWord($0.1, ["enviar", "send"]) }) {
                            let r2 = AXUIElementPerformAction(el, n as CFString)
                            log("ENVIAR vía acción «\(clean(n))» → AXError \(r2.rawValue)")
                        } else {
                            log("no encontré la acción Enviar")
                        }
                        Thread.sleep(forTimeInterval: 1.0)
                        log("¿el banner sigue? \(firstBanner() != nil)")
                    }
                }
            } else {
                log("el banner no tiene acciones de leído/responder; no pruebo nada")
            }

            // 4) cerrar el banner
            if let b = firstBanner()?.1 {
                let acts2 = allActions(b)
                if let (el, n) = acts2.first(where: { hasWord($0.1, ["cerrar", "close", "dismiss", "descartar"]) }) {
                    log("cierro con «\(clean(n))» → AXError \(AXUIElementPerformAction(el, n as CFString).rawValue)")
                }
            }
            Thread.sleep(forTimeInterval: 1.5)
        }
    }

    /// `open -n NotchPing.app --args --ax-queue <archivo> <segundos>`
    /// Experimento: ¿se muestran banners nuevos mientras hay uno expandido (con el campo enfocado)? ¿Y si le quitamos el foco?
    /// Expande el primer banner (Responder), lo deja enfocado ~25 s, después le quita el foco, y registra qué banners
    /// aparecen/desaparecen todo el tiempo. Al final cierra todo. Sin NotchPing normal corriendo.
    enum AXQueue {
        static func run(outputPath: String, seconds: Double) {
            var out = ""
            func save() { try? out.write(toFile: outputPath, atomically: true, encoding: .utf8) }
            let t0 = Date()
            func ms() -> Int { Int(Date().timeIntervalSince(t0) * 1000) }
            func log(_ s: String) { out += String(format: "[+%6.1fs] ", Double(ms()) / 1000) + s + "\n"; save() }
            guard AXIsProcessTrusted(),
                let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
            else {
                log("sin permiso / sin NC"); return
            }
            let app = AXUIElementCreateApplication(nc.processIdentifier)
            func attr(_ e: AXUIElement, _ n: String) -> CFTypeRef? {
                var v: CFTypeRef?
                return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
            }
            func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
            func banners(_ e: AXUIElement, _ d: Int = 0) -> [AXUIElement] {
                if d > 10 { return [] }
                if let sr = attr(e, "AXSubrole") as? String, sr == "AXNotificationCenterBanner" || sr == "AXNotificationCenterAlert" {
                    return [e]
                }
                return kids(e).flatMap { banners($0, d + 1) }
            }
            func dialogs() -> [AXUIElement] {
                (attr(app, "AXWindows") as? [AXUIElement] ?? []).filter { (attr($0, "AXSubrole") as? String) == "AXSystemDialog" }
            }
            func textArea(_ e: AXUIElement, _ d: Int = 0) -> AXUIElement? {
                if d > 8 { return nil }
                if let r = attr(e, "AXRole") as? String, r == "AXTextArea" || r == "AXTextField" { return e }
                for k in kids(e) { if let t = textArea(k, d + 1) { return t } }
                return nil
            }
            func rawActions(_ e: AXUIElement) -> [String] {
                var n: CFArray?
                return AXUIElementCopyActionNames(e, &n) == .success ? (n as? [String] ?? []) : []
            }
            func setPos(_ w: AXUIElement, _ p: CGPoint) {
                var pt = p
                if let v = AXValueCreate(.cgPoint, &pt) { AXUIElementSetAttributeValue(w, "AXPosition" as CFString, v) }
            }
            func pos(_ w: AXUIElement) -> CGPoint? {
                guard let v = attr(w, "AXPosition") else { return nil }
                var p = CGPoint.zero; AXValueGetValue(v as! AXValue, .cgPoint, &p); return p
            }

            log("esperando banners…")
            var known: [String: Int] = [:]  // id → ms de aparición
            var expandedID: String?
            var unfocused = false
            var originalPos: CGPoint?
            var lastWin: AXUIElement?
            var lastFocusLog = 0

            while Date().timeIntervalSince(t0) < seconds {
                var live = Set<String>()
                for w in dialogs() {
                    let bs = banners(w)
                    if !bs.isEmpty {
                        lastWin = w
                        if originalPos == nil, let p = pos(w), p.x < 5000 { originalPos = p }
                        if let p = pos(w), p.x < 5000 { setPos(w, CGPoint(x: 30000, y: -30000)) }
                    }
                    for b in bs {
                        let id = (attr(b, "AXIdentifier") as? String) ?? "?"
                        live.insert(id)
                        if known[id] == nil {
                            known[id] = ms()
                            let sr = (attr(b, "AXSubrole") as? String) ?? ""
                            log(
                                "APARECE \(id.prefix(6)) (\(sr.replacingOccurrences(of: "AXNotificationCenter", with: ""))) — banners vivos ahora: \(bs.count)"
                            )
                            if expandedID == nil,
                                let reply = rawActions(b).first(where: {
                                    $0.lowercased().contains("respon") || $0.lowercased().contains("reply")
                                })
                            {
                                _ = AXUIElementPerformAction(b, reply as CFString)
                                expandedID = id
                                log("expandido \(id.prefix(6)) con Responder; el campo queda enfocado")
                            }
                        }
                    }
                }
                for (id, t) in known where !live.contains(id) && t >= 0 {
                    log("DESAPARECE \(id.prefix(6)) (vivió \(String(format: "%.1f", Double(ms() - t) / 1000)) s)")
                    known[id] = -1
                }
                // a los 25 s del primer expandido, quitar el foco
                if let e = expandedID, !unfocused, let t = known[e], t >= 0, ms() - t > 25000 {
                    unfocused = true
                    for w in dialogs() {
                        for b in banners(w) where (attr(b, "AXIdentifier") as? String) == e {
                            if let ta = textArea(b) {
                                let before = attr(ta, "AXFocused") as? Bool
                                let r = AXUIElementSetAttributeValue(ta, "AXFocused" as CFString, false as CFBoolean)
                                Thread.sleep(forTimeInterval: 0.2)
                                log(
                                    "quitar foco al campo: antes=\(String(describing: before)) AXError=\(r.rawValue) después=\(String(describing: attr(ta, "AXFocused") as? Bool))"
                                )
                            } else {
                                log("no hay campo para quitar foco")
                            }
                        }
                    }
                }
                if ms() - lastFocusLog > 5000 {
                    lastFocusLog = ms()
                    log("vivos: \(live.map { String($0.prefix(6)) }.sorted())")
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
            // limpiar: cerrar todo y devolver la ventana
            for w in dialogs() {
                for b in banners(w) {
                    if let close = rawActions(b).first(where: { $0.contains("Cerrar") || $0.lowercased().contains("close") }) {
                        _ = AXUIElementPerformAction(b, close as CFString)
                    }
                }
            }
            Thread.sleep(forTimeInterval: 1.5)
            if let w = lastWin, let p = originalPos { setPos(w, p) }
            log("fin (ventana restaurada)")
        }
    }

    /// `open -n NotchPing.app --args --ax-nc <archivo> <segundos>`
    /// Experimento: ¿se puede responder desde el panel del Centro de Notificaciones (la lista guardada)?
    /// Espera un banner, lo deja vencer solo (oculto), abre el panel con el reloj de la barra de menú, vuelca la
    /// notificación (acciones, botones, campo de texto), prueba "Responder" SIN enviar y cierra el panel.
    enum AXNC {
        static func run(outputPath: String, seconds: Double) {
            var out = ""
            func save() { try? out.write(toFile: outputPath, atomically: true, encoding: .utf8) }
            let t0 = Date()
            func log(_ s: String) { out += String(format: "[+%6.1fs] ", Date().timeIntervalSince(t0)) + s + "\n"; save() }
            guard AXIsProcessTrusted(),
                let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
            else {
                log("sin permiso / sin NC"); return
            }
            let app = AXUIElementCreateApplication(nc.processIdentifier)
            func attr(_ e: AXUIElement, _ n: String) -> CFTypeRef? {
                var v: CFTypeRef?
                return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
            }
            func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
            func rawActions(_ e: AXUIElement) -> [String] {
                var n: CFArray?
                return AXUIElementCopyActionNames(e, &n) == .success ? (n as? [String] ?? []) : []
            }
            func windows() -> [AXUIElement] { attr(app, "AXWindows") as? [AXUIElement] ?? [] }
            func notifs(_ e: AXUIElement, _ d: Int = 0) -> [AXUIElement] {
                if d > 14 { return [] }
                if let sr = attr(e, "AXSubrole") as? String, sr.hasPrefix("AXNotificationCenter") { return [e] }
                return kids(e).flatMap { notifs($0, d + 1) }
            }
            func describe(_ e: AXUIElement) -> String {
                let role = (attr(e, "AXRole") as? String) ?? "?"
                var parts = [role]
                if let s = attr(e, "AXSubrole") as? String { parts.append("subrole=\(s)") }
                if let s = attr(e, "AXIdentifier") as? String, !s.isEmpty { parts.append("id=\(s.prefix(40))") }
                let btn = ["AXButton", "AXMenuButton", "AXPopUpButton", "AXDisclosureTriangle"].contains(role)
                for key in ["AXTitle", "AXValue", "AXDescription"] {
                    if let s = attr(e, key) as? String, !s.isEmpty {
                        parts.append(btn && key != "AXValue" ? "\(key)=\"\(s)\"" : "\(key)=len\(s.count)")
                    }
                }
                let a = rawActions(e)
                if !a.isEmpty { parts.append("actions=\(a.map { $0.components(separatedBy: "\n")[0] })") }
                return parts.joined(separator: " ")
            }
            func dump(_ e: AXUIElement, _ d: Int, _ max: Int = 12) {
                guard d <= max else { return }
                out += String(repeating: "  ", count: d + 1) + describe(e) + "\n"
                for k in kids(e) { dump(k, d + 1, max) }
            }
            func setPos(_ w: AXUIElement, _ p: CGPoint) {
                var pt = p
                if let v = AXValueCreate(.cgPoint, &pt) { AXUIElementSetAttributeValue(w, "AXPosition" as CFString, v) }
            }
            func pos(_ w: AXUIElement) -> CGPoint? {
                guard let v = attr(w, "AXPosition") else { return nil }
                var p = CGPoint.zero; AXValueGetValue(v as! AXValue, .cgPoint, &p); return p
            }
            func clockItem() -> AXUIElement? {
                for bundle in ["com.apple.controlcenter", "com.apple.systemuiserver"] {
                    guard let r = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first else { continue }
                    let a = AXUIElementCreateApplication(r.processIdentifier)
                    func find(_ e: AXUIElement, _ d: Int) -> AXUIElement? {
                        if d > 6 { return nil }
                        if let id = attr(e, "AXIdentifier") as? String, id.lowercased().contains("clock") { return e }
                        for k in kids(e) { if let f = find(k, d + 1) { return f } }
                        return nil
                    }
                    for root in [attr(a, "AXExtrasMenuBar"), attr(a, "AXMenuBar")].compactMap({ $0 }) {
                        if let f = find(root as! AXUIElement, 0) { return f }
                    }
                    if let f = find(a, 0) { return f }
                }
                return nil
            }

            log(seconds < 0 ? "modo inmediato: uso lo que ya haya guardado en el panel" : "esperando un banner…")
            var win: AXUIElement?
            var orig: CGPoint?
            var seenID: String?
            while seconds >= 0, Date().timeIntervalSince(t0) < seconds {
                for w in windows() where (attr(w, "AXSubrole") as? String) == "AXSystemDialog" {
                    let n = notifs(w)
                    if let b = n.first {
                        if win == nil { win = w; orig = pos(w) }
                        if let p = pos(w), p.x < 5000 { setPos(w, CGPoint(x: 30000, y: -30000)) }
                        if seenID == nil {
                            seenID = attr(b, "AXIdentifier") as? String;
                            log("banner \(String(describing: seenID?.prefix(6))) visto; lo dejo vencer solo")
                        }
                    }
                }
                if let id = seenID {
                    // ¿sigue?
                    let alive = windows().contains { w in notifs(w).contains { (attr($0, "AXIdentifier") as? String) == id } }
                    if !alive { break }
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
            if seconds >= 0 {
                guard seenID != nil else { log("no llegó ningún banner"); return }
                log("el banner desapareció solo")
                Thread.sleep(forTimeInterval: 2.0)
            }
            if let w = win, let o = orig { setPos(w, o); log("ventana de banners restaurada") }

            guard let clock = clockItem() else {
                log("no encuentro el reloj en la barra de menú; vuelco las barras:")
                for bundle in ["com.apple.controlcenter", "com.apple.systemuiserver"] {
                    guard let r = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first else { continue }
                    let a = AXUIElementCreateApplication(r.processIdentifier)
                    out +=
                        "  [\(bundle)] atributos: \({ () -> [String] in var n: CFArray?; AXUIElementCopyAttributeNames(a, &n); return (n as? [String]) ?? [] }())\n"
                    for name in ["AXExtrasMenuBar", "AXMenuBar"] {
                        var v: CFTypeRef?
                        let err = AXUIElementCopyAttributeValue(a, name as CFString, &v)
                        out += "  \(name) → AXError \(err.rawValue)\n"
                        if err == .success, let v { dump(v as! AXUIElement, 1, 3) }
                    }
                    out += "  hijos directos: \(kids(a).count)\n"
                    for k in kids(a).prefix(8) { dump(k, 1, 2) }
                    for w in (attr(a, "AXWindows") as? [AXUIElement] ?? []).prefix(6) { dump(w, 1, 2) }
                }
                save(); return
            }
            log("reloj: \(describe(clock))")
            log("AXPress reloj → \(AXUIElementPerformAction(clock, "AXPress" as CFString).rawValue)")
            Thread.sleep(forTimeInterval: 1.5)

            out += "--- ventanas del Centro de Notificaciones con el panel abierto ---\n"
            for w in windows() { dump(w, 0, 9) }
            save()

            let all = windows().flatMap { notifs($0) }
            log("notificaciones/grupos encontrados en el panel: \(all.count)")
            if let n = all.first(where: {
                rawActions($0).contains { $0.lowercased().contains("respon") || $0.lowercased().contains("reply") }
            }) {
                let reply = rawActions(n).first { $0.lowercased().contains("respon") || $0.lowercased().contains("reply") }!
                log("pruebo «\(reply.components(separatedBy: "\n")[0])» → \(AXUIElementPerformAction(n, reply as CFString).rawValue)")
                Thread.sleep(forTimeInterval: 0.8)
                out += "--- tras Responder ---\n"
                for w in windows() { dump(w, 0, 10) }
            } else {
                log("ninguna notificación del panel expone Responder")
            }
            save()
            Thread.sleep(forTimeInterval: 1.0)
            log("AXPress reloj (cerrar) → \(AXUIElementPerformAction(clock, "AXPress" as CFString).rawValue)")
            Thread.sleep(forTimeInterval: 1.0)
            log("fin")
        }
    }
#endif
