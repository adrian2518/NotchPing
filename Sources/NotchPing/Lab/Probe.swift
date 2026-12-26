#if DEBUG
    import Foundation
    import SQLite3
    import UserNotifications

    /// `open -a NotchPing.app --args --probe <archivo>`
    /// Diagnóstico de la base de datos de Notification Center. NO vuelca contenido de mensajes:
    /// solo rutas, esquema, conteos y la *forma* (claves y tipos) del último registro.
    enum Probe {
        static func run(outputPath: String) {
            var out = ""
            func log(_ s: String = "") { out += s + "\n" }

            let home = NSHomeDirectory()
            let darwinUser = darwinUserDir()
            let candidates = [
                "\(home)/Library/Group Containers/group.com.apple.usernoted/db2/db",
                "\(darwinUser)com.apple.notificationcenter/db2/db",
                "\(home)/Library/Group Containers/group.com.apple.usernoted/db/db",
            ]

            log("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
            log("DARWIN_USER_DIR = \(darwinUser)")
            log()

            // 1) ¿Qué hay dentro del group container? (nombres de archivos solamente)
            let gc = "\(home)/Library/Group Containers/group.com.apple.usernoted"
            log("== listado de \(gc)")
            if let e = FileManager.default.enumerator(atPath: gc) {
                var n = 0
                for case let p as String in e where n < 60 { log("  \(p)"); n += 1 }
            } else {
                log("  (no se puede listar: \(errnoText()))")
            }
            log()

            // 2) Probar cada ruta candidata
            var opened = false
            for path in candidates {
                let exists = FileManager.default.fileExists(atPath: path)
                let readable = FileManager.default.isReadableFile(atPath: path)
                log("== \(path)\n   existe=\(exists) legible=\(readable)")
                guard exists, !opened else { continue }

                var db: OpaquePointer?
                let rc = sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil)
                guard rc == SQLITE_OK, let db else {
                    log("   sqlite open falló rc=\(rc) \(db.map { String(cString: sqlite3_errmsg($0)) } ?? "")")
                    continue
                }
                opened = true
                defer { sqlite3_close(db) }

                log("   --- esquema")
                query(db, "SELECT name, sql FROM sqlite_master WHERE type='table'") { row in
                    log("   \(row[0] ?? "?")\n      \((row[1] ?? "").replacingOccurrences(of: "\n", with: " "))")
                }
                for table in ["record", "app"] {
                    query(db, "SELECT COUNT(*) FROM \(table)") { log("   filas en \(table): \($0[0] ?? "?")") }
                }
                log("   --- forma del último registro (solo claves/tipos)")
                var blob: Data?
                var sel: OpaquePointer?
                if sqlite3_prepare_v2(db, "SELECT data FROM record ORDER BY rowid DESC LIMIT 1", -1, &sel, nil) == SQLITE_OK,
                    sqlite3_step(sel) == SQLITE_ROW, let bytes = sqlite3_column_blob(sel, 0)
                {
                    blob = Data(bytes: bytes, count: Int(sqlite3_column_bytes(sel, 0)))
                }
                sqlite3_finalize(sel)
                if let blob,
                    let plist = try? PropertyListSerialization.propertyList(from: blob, options: [], format: nil)
                {
                    log(shape(plist, indent: 6))
                } else {
                    log("   (no pude decodificar el blob como plist)")
                }
            }
            if !opened { log("\n>> No pude abrir ninguna base. ¿Falta Full Disk Access? errno: \(errnoText())") }

            try? out.write(toFile: outputPath, atomically: true, encoding: .utf8)
        }

        // MARK: helpers

        private static func query(_ db: OpaquePointer, _ sql: String, _ row: ([String?]) -> Void) {
            var st: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return }
            defer { sqlite3_finalize(st) }
            while sqlite3_step(st) == SQLITE_ROW {
                row(
                    (0..<sqlite3_column_count(st)).map { i in
                        sqlite3_column_text(st, i).map { String(cString: $0) }
                    })
            }
        }

        /// Describe la estructura sin mostrar valores de texto.
        private static func shape(_ v: Any, indent: Int) -> String {
            let pad = String(repeating: " ", count: indent)
            switch v {
            case let d as [String: Any]:
                return d.keys.sorted().map { k in
                    let child = d[k]!
                    if child is [String: Any] || child is [Any] { return "\(pad)\(k):\n\(shape(child, indent: indent + 3))" }
                    return "\(pad)\(k): \(typeDesc(child))"
                }.joined(separator: "\n")
            case let a as [Any]:
                return "\(pad)[\(a.count) elementos]" + (a.first.map { "\n" + shape($0, indent: indent + 3) } ?? "")
            default:
                return "\(pad)\(typeDesc(v))"
            }
        }

        private static func typeDesc(_ v: Any) -> String {
            switch v {
            case let s as String: return "String(\(s.count) chars)"
            case let d as Data: return "Data(\(d.count) bytes)"
            case is Date: return "Date"
            case is NSNumber: return "Number"
            default: return String(describing: type(of: v))
            }
        }

        private static func errnoText() -> String { String(cString: strerror(errno)) }

        private static func darwinUserDir() -> String {
            var buf = [CChar](repeating: 0, count: 1024)
            let n = confstr(_CS_DARWIN_USER_DIR, &buf, buf.count)
            return n > 0 ? String(decoding: buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self) : ""
        }
    }

    /// `open -n NotchPing.app --args --watch <archivo> <segundos>`
    /// Mide *cuándo* aparecen registros nuevos en la base y cuándo cambia el WAL. Solo tiempos y conteos.
    enum Watch {
        static func run(outputPath: String, seconds: Double) {
            let base = NSHomeDirectory() + "/Library/Group Containers/group.com.apple.usernoted/db2/"
            var out = "t0 epoch = \(Date().timeIntervalSince1970)\n"
            let start = Date()
            var last = ""

            func mtime(_ name: String) -> String {
                guard let a = try? FileManager.default.attributesOfItem(atPath: base + name),
                    let d = a[.modificationDate] as? Date, let s = a[.size] as? Int
                else { return "-" }
                return String(format: "%.2f/%d", d.timeIntervalSince1970, s)
            }

            while Date().timeIntervalSince(start) < seconds {
                var db: OpaquePointer?
                var rows = "?"
                if sqlite3_open_v2(base + "db", &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db {
                    var st: OpaquePointer?
                    if sqlite3_prepare_v2(
                        db, "SELECT COUNT(*), IFNULL(MAX(rec_id),0), IFNULL(MAX(delivered_date),0) FROM record", -1, &st, nil) == SQLITE_OK,
                        sqlite3_step(st) == SQLITE_ROW
                    {
                        rows =
                            "n=\(sqlite3_column_int(st, 0)) max=\(sqlite3_column_int64(st, 1)) deliv=\(String(format: "%.2f", sqlite3_column_double(st, 2) + 978307200))"
                    }
                    sqlite3_finalize(st)
                }
                sqlite3_close(db)
                let line = "rows[\(rows)] wal[\(mtime("db-wal"))] db[\(mtime("db"))]"
                if line != last {
                    out += String(format: "+%.2fs  now=%.2f  ", Date().timeIntervalSince(start), Date().timeIntervalSince1970) + line + "\n"
                    last = line
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
            try? out.write(toFile: outputPath, atomically: true, encoding: .utf8)
        }
    }

    /// `open -n NotchPing.app --args --probe-actions <archivo>`
    /// Lista, por app, las categorías de notificación y sus botones/acciones declarados
    /// (tabla `categories` de Notification Center). Solo definiciones estáticas, nunca mensajes.
    enum ProbeActions {
        static func run(outputPath: String) {
            var out = ""
            let path = NSHomeDirectory() + "/Library/Group Containers/group.com.apple.usernoted/db2/db"
            var db: OpaquePointer?
            guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
                try? "no pude abrir la base\n".write(toFile: outputPath, atomically: true, encoding: .utf8); return
            }
            defer { sqlite3_close(db) }

            var st: OpaquePointer?
            let sql = "SELECT a.identifier, c.categories FROM categories c JOIN app a ON a.app_id = c.app_id ORDER BY a.identifier"
            guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else {
                try? "consulta falló\n".write(toFile: outputPath, atomically: true, encoding: .utf8); return
            }
            defer { sqlite3_finalize(st) }

            var apps = 0, withActions = 0
            while sqlite3_step(st) == SQLITE_ROW {
                apps += 1
                let id = sqlite3_column_text(st, 0).map { String(cString: $0) } ?? "?"
                guard let b = sqlite3_column_blob(st, 1) else { continue }
                let blob = Data(bytes: b, count: Int(sqlite3_column_bytes(st, 1)))
                let lines = describe(blob)
                if !lines.isEmpty {
                    withActions += 1
                    out += "== \(id)\n" + lines.map { "   " + $0 }.joined(separator: "\n") + "\n"
                }
            }
            out = "apps con categorías: \(apps) | con acciones decodificadas: \(withActions)\n\n" + out
            try? out.write(toFile: outputPath, atomically: true, encoding: .utf8)
        }

        private static func describe(_ blob: Data) -> [String] {
            // 1) intento directo como lista de UNNotificationCategory
            let classes: [AnyClass] = [
                NSArray.self, NSSet.self, NSDictionary.self, NSString.self, NSNumber.self, NSData.self,
                UNNotificationCategory.self, UNNotificationAction.self, UNTextInputNotificationAction.self,
            ]
            if let obj = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: classes, from: blob) {
                let cats: [UNNotificationCategory] = {
                    if let a = obj as? [UNNotificationCategory] { return a }
                    if let s = obj as? Set<UNNotificationCategory> { return Array(s) }
                    if let d = obj as? [String: UNNotificationCategory] { return Array(d.values) }
                    return []
                }()
                return cats.sorted { $0.identifier < $1.identifier }.flatMap { c -> [String] in
                    guard !c.actions.isEmpty else { return [] }
                    let acts = c.actions.map { a -> String in
                        let kind = a is UNTextInputNotificationAction ? "texto" : "botón"
                        var flags: [String] = []
                        if a.options.contains(.destructive) { flags.append("destructiva") }
                        if a.options.contains(.foreground) { flags.append("abre la app") }
                        if a.options.contains(.authenticationRequired) { flags.append("pide desbloqueo") }
                        return
                            "\(a.title.isEmpty ? a.identifier : a.title) [\(kind)\(flags.isEmpty ? "" : ", " + flags.joined(separator: ", "))]"
                    }
                    return ["\(c.identifier): " + acts.joined(separator: " · ")]
                }
            }
            // 2) si no es un archivo de objetos conocido: sacamos las cadenas cortas del plist (ids y títulos de acciones)
            if let plist = try? PropertyListSerialization.propertyList(from: blob, options: [], format: nil) {
                var strings: [String] = []
                func collect(_ v: Any) {
                    switch v {
                    case let s as String: if s.count < 60, !s.hasPrefix("$"), s != "NS.objects" { strings.append(s) }
                    case let a as [Any]: a.forEach(collect)
                    case let d as [String: Any]:
                        d.keys.sorted().forEach { k in
                            if !k.hasPrefix("$") && !k.hasPrefix("NS.") { strings.append("«\(k)»") }; collect(d[k]!)
                        }
                    default: break
                    }
                }
                collect(plist)
                var seen = Set<String>()
                let unique = strings.filter { seen.insert($0).inserted }
                return unique.isEmpty ? [] : ["(sin decodificar) " + unique.prefix(30).joined(separator: " | ")]
            }
            return []
        }
    }
#endif
