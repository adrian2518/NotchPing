#if DEBUG
    import NotchPingCore
    import AppKit
    import SwiftUI

    // MARK: - Variantes del contador

    enum BadgeStyle: String, CaseIterable {
        case dot  // A: punto de color + número suelto (minimal, estilo Dynamic Island)
        case tinted  // B: cápsula teñida suave, número del mismo color (estilo iOS "tinted")
        case ring  // C: anillo de color con el número adentro
        case glow  // D: número con un punto que late (sin fondo)

        var title: String {
            switch self {
            case .dot: return "A · Punto + número"
            case .tinted: return "B · Teñido suave"
            case .ring: return "C · Anillo"
            case .glow: return "D · Solo número"
            }
        }
    }

    struct BadgeVariant: View {
        let style: BadgeStyle
        let count: Int
        var tint: Color = Color(red: 0.25, green: 0.78, blue: 1.0)

        var body: some View {
            let text = count > 9 ? "9+" : "\(count)"
            switch style {
            case .dot:
                HStack(spacing: 4) {
                    Circle().fill(tint).frame(width: 6, height: 6)
                        .shadow(color: tint.opacity(0.8), radius: 3)
                    Text(text)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                        .monospacedDigit()
                }
            case .tinted:
                Text(text)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                    .frame(minWidth: 18, minHeight: 18)
                    .padding(.horizontal, 3)
                    .background(Capsule(style: .continuous).fill(tint.opacity(0.22)))
                    .overlay(Capsule(style: .continuous).strokeBorder(tint.opacity(0.35), lineWidth: 0.6))
            case .ring:
                Text(text)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .frame(width: 19, height: 19)
                    .overlay(
                        Circle().strokeBorder(
                            AngularGradient(colors: [tint, tint.opacity(0.35), tint], center: .center), lineWidth: 2))
            case .glow:
                Text(text)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(LinearGradient(colors: [.white, tint], startPoint: .top, endPoint: .bottom))
                    .monospacedDigit()
                    .overlay(alignment: .topTrailing) {
                        Circle().fill(tint).frame(width: 4, height: 4).offset(x: 4, y: -1)
                    }
            }
        }
    }

    // MARK: - Conceptos de ícono (originales)

    enum IconConcept: String, CaseIterable {
        case peeker  // 1: personaje original que se asoma desde el notch
        case ping  // 2: notch con una "isla" que cae y ondas
        case bell  // 3: campana cuyo borde superior es un notch

        var title: String {
            switch self {
            case .peeker: return "1 · Pingo, el que se asoma"
            case .ping: return "2 · Ping"
            case .bell: return "3 · Campana-notch"
            }
        }
    }

    /// Dibuja un ícono a 1024×1024 (se escala con `size`).
    struct AppIconArt: View {
        let concept: IconConcept
        var size: CGFloat = 1024

        var body: some View {
            let s = size / 1024
            ZStack {
                // base: squircle oscuro con un degradé sutil (todas las variantes)
                RoundedRectangle(cornerRadius: 230 * s, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: concept == .ping
                                ? [Color(red: 0.09, green: 0.13, blue: 0.24), Color(red: 0.02, green: 0.03, blue: 0.07)]
                                : [Color(red: 0.13, green: 0.14, blue: 0.20), Color(red: 0.04, green: 0.04, blue: 0.07)],
                            startPoint: .top, endPoint: .bottom))
                RoundedRectangle(cornerRadius: 230 * s, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 6 * s)
                switch concept {
                case .peeker: peeker(s)
                case .ping: ping(s)
                case .bell: bell(s)
                }
            }
            .frame(width: size, height: size)
        }

        private var accent: Color { Color(red: 0.25, green: 0.78, blue: 1.0) }
        private var warm: Color { Color(red: 1.0, green: 0.62, blue: 0.2) }

        /// El "notch" negro de arriba, compartido por los conceptos 1 y 2.
        private func notch(_ s: CGFloat, width: CGFloat = 420, height: CGFloat = 150) -> some View {
            NotchShape(topR: 34 * s, botR: 70 * s)
                .fill(.black)
                .frame(width: width * s, height: height * s)
                .overlay(
                    NotchShape(topR: 34 * s, botR: 70 * s)
                        .stroke(.white.opacity(0.10), lineWidth: 3 * s)
                )
        }

        // 1) Un bichito redondo original que se asoma por debajo del notch: ojos grandes, manitos agarradas al borde.
        private func peeker(_ s: CGFloat) -> some View {
            ZStack(alignment: .top) {
                // cuerpo (detrás del notch: solo se ve la mitad de abajo)
                Circle()
                    .fill(LinearGradient(colors: [warm, Color(red: 1.0, green: 0.42, blue: 0.25)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 360 * s, height: 360 * s)
                    .offset(y: 40 * s)
                // ojos
                HStack(spacing: 70 * s) {
                    eye(s); eye(s)
                }
                .offset(y: 230 * s)
                // cachetes
                HStack(spacing: 190 * s) {
                    Capsule().fill(.pink.opacity(0.55)).frame(width: 46 * s, height: 22 * s)
                    Capsule().fill(.pink.opacity(0.55)).frame(width: 46 * s, height: 22 * s)
                }
                .offset(y: 318 * s)
                // boquita
                Capsule().fill(Color(red: 0.35, green: 0.12, blue: 0.08)).frame(width: 34 * s, height: 14 * s).offset(y: 330 * s)
                // notch encima (como un gorro / el borde de la pantalla)
                notch(s, width: 460, height: 190)
                // manitos agarradas al borde del notch
                HStack(spacing: 300 * s) {
                    hand(s); hand(s)
                }
                .offset(y: 168 * s)
                // una "isla" con el contador saliendo del notch
                Capsule().fill(accent)
                    .frame(width: 92 * s, height: 46 * s)
                    .shadow(color: accent.opacity(0.8), radius: 24 * s)
                    .overlay(Text("1").font(.system(size: 34 * s, weight: .heavy, design: .rounded)).foregroundStyle(.black.opacity(0.8)))
                    .offset(x: 300 * s, y: 70 * s)
            }
            .frame(width: 1024 * s, height: 1024 * s, alignment: .top)
            .clipShape(RoundedRectangle(cornerRadius: 230 * s, style: .continuous))
            .offset(y: 120 * s)
            .frame(width: 1024 * s, height: 1024 * s)
            .clipShape(RoundedRectangle(cornerRadius: 230 * s, style: .continuous))
        }

        private func eye(_ s: CGFloat) -> some View {
            ZStack {
                Ellipse().fill(.white).frame(width: 82 * s, height: 96 * s)
                Circle().fill(Color(red: 0.08, green: 0.08, blue: 0.12)).frame(width: 46 * s, height: 46 * s).offset(y: -12 * s)
                Circle().fill(.white).frame(width: 14 * s, height: 14 * s).offset(x: 9 * s, y: -22 * s)
            }
        }

        private func hand(_ s: CGFloat) -> some View {
            Capsule().fill(warm).frame(width: 70 * s, height: 46 * s)
                .overlay(Capsule().stroke(Color(red: 0.8, green: 0.35, blue: 0.15), lineWidth: 4 * s))
        }

        // 2) "Ping" refinado: el notch se expande hacia abajo con un aviso adentro (punto luminoso, como el contador,
        //    y dos líneas de texto); ondas que salen de él y un resplandor de fondo.
        private func ping(_ s: CGFloat) -> some View {
            let islandW: CGFloat = 560, islandH: CGFloat = 270
            let center = islandH * 0.55  // centro vertical de las ondas
            return ZStack(alignment: .top) {
                // resplandor detrás del notch
                RadialGradient(
                    colors: [accent.opacity(0.45), accent.opacity(0.10), .clear],
                    center: .center, startRadius: 10 * s, endRadius: 460 * s
                )
                .frame(width: 1024 * s, height: 900 * s)
                .offset(y: (center - 450) * s)
                // ondas: medias elipses que se abren hacia abajo, cada vez más tenues
                ForEach(0..<4) { i in
                    let w = (islandW + 140 + CGFloat(i) * 170) * s
                    let h = (islandH + 160 + CGFloat(i) * 230) * s
                    Ellipse()
                        .trim(from: 0.05, to: 0.45)
                        .stroke(
                            accent.opacity(0.80 - Double(i) * 0.19),
                            style: StrokeStyle(lineWidth: (17 - CGFloat(i) * 3.5) * s, lineCap: .round)
                        )
                        .frame(width: w, height: h)
                        .offset(y: center * s - h / 2)
                }
                // el notch expandido
                NotchShape(topR: 46 * s, botR: 110 * s)
                    .fill(LinearGradient(colors: [.black, Color(red: 0.03, green: 0.03, blue: 0.05)], startPoint: .top, endPoint: .bottom))
                    .frame(width: islandW * s, height: islandH * s)
                    .overlay(
                        NotchShape(topR: 46 * s, botR: 110 * s)
                            .stroke(
                                LinearGradient(colors: [.clear, .white.opacity(0.16)], startPoint: .top, endPoint: .bottom),
                                lineWidth: 4 * s)
                    )
                    .overlay(alignment: .bottom) {
                        // contenido del aviso
                        HStack(spacing: 34 * s) {
                            ZStack {
                                Circle().fill(accent.opacity(0.35)).frame(width: 120 * s, height: 120 * s).blur(radius: 18 * s)
                                Circle()
                                    .fill(
                                        RadialGradient(
                                            colors: [.white, accent], center: UnitPoint(x: 0.35, y: 0.3),
                                            startRadius: 2 * s, endRadius: 40 * s)
                                    )
                                    .frame(width: 74 * s, height: 74 * s)
                            }
                            .frame(width: 80 * s, height: 80 * s)
                            VStack(alignment: .leading, spacing: 20 * s) {
                                Capsule().fill(.white.opacity(0.92)).frame(width: 230 * s, height: 30 * s)
                                Capsule().fill(.white.opacity(0.40)).frame(width: 160 * s, height: 26 * s)
                            }
                        }
                        .padding(.bottom, 62 * s)
                    }
            }
            .frame(width: 1024 * s, height: 1024 * s, alignment: .top)
            .clipShape(RoundedRectangle(cornerRadius: 230 * s, style: .continuous))
        }

        // 3) Campana con el notch recortado arriba y el badajo como una "isla".
        private func bell(_ s: CGFloat) -> some View {
            ZStack {
                Image(systemName: "bell.fill")
                    .resizable().scaledToFit()
                    .frame(width: 560 * s)
                    .foregroundStyle(LinearGradient(colors: [.white, Color(white: 0.75)], startPoint: .top, endPoint: .bottom))
                    .offset(y: 30 * s)
                notch(s, width: 300, height: 110)
                    .offset(y: -300 * s)
                Capsule().fill(accent).frame(width: 150 * s, height: 50 * s)
                    .shadow(color: accent.opacity(0.8), radius: 20 * s)
                    .offset(y: 330 * s)
            }
        }
    }

    /// Ícono final con los márgenes de macOS: cuerpo de 824 pt centrado en 1024 y una sombra suave.
    struct MacAppIcon: View {
        var size: CGFloat = 1024
        var body: some View {
            let s = size / 1024
            AppIconArt(concept: .ping, size: 824 * s)
                .shadow(color: .black.opacity(0.35), radius: 14 * s, y: 8 * s)
                .frame(width: size, height: size)
        }
    }

    /// `NotchPing --make-icon <carpeta>`: genera <carpeta>/AppIcon.iconset con todos los tamaños (después: iconutil).
    @MainActor
    enum MakeIcon {
        static func run(dir: String) {
            let set = "\(dir)/AppIcon.iconset"
            try? FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
            for base in [16, 32, 128, 256, 512] {
                for scale in [1, 2] {
                    let px = base * scale
                    let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                    let r = ImageRenderer(content: MacAppIcon(size: CGFloat(px)))
                    r.scale = 1
                    guard let cg = r.cgImage else { continue }
                    let rep = NSBitmapImageRep(cgImage: cg)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(set)/\(name)"))
                }
            }
            print("ok \(set)")
        }
    }

    // MARK: - Hoja de diseño

    /// `NotchPing --design-sheet <carpeta>`: dibuja las variantes del contador (sobre un notch) y los conceptos de ícono.
    @MainActor
    enum DesignSheet {
        static func run(dir: String) {
            let badges = VStack(alignment: .leading, spacing: 22) {
                Text("Contador").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                ForEach(BadgeStyle.allCases, id: \.self) { style in
                    HStack(spacing: 24) {
                        Text(style.title).font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                            .frame(width: 170, alignment: .leading)
                        ForEach([3, 12], id: \.self) { n in
                            // pedazo de notch con la oreja derecha
                            ZStack(alignment: .trailing) {
                                NotchShape(topR: 6, botR: 10).fill(.black).frame(width: 200, height: 37)
                                BadgeVariant(style: style, count: n).frame(width: 46).padding(.trailing, 0)
                            }
                        }
                    }
                }
            }
            .padding(28)
            .background(Color(white: 0.32))

            let icons = VStack(alignment: .leading, spacing: 18) {
                Text("Ícono de la app").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                HStack(spacing: 34) {
                    ForEach(IconConcept.allCases, id: \.self) { c in
                        VStack(spacing: 12) {
                            AppIconArt(concept: c, size: 220)
                                .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
                            Text(c.title).font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                            // tamaño real en el Dock / Finder pequeño
                            AppIconArt(concept: c, size: 32)
                        }
                    }
                }
            }
            .padding(28)
            .background(Color(white: 0.32))

            let pingSheet = VStack(alignment: .leading, spacing: 18) {
                Text("Ícono · Ping (refinado)").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                HStack(alignment: .bottom, spacing: 30) {
                    MacAppIcon(size: 300)
                    ForEach([128, 64, 32, 16], id: \.self) { px in
                        VStack(spacing: 8) {
                            MacAppIcon(size: CGFloat(px))
                            Text("\(px) pt").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                }
            }
            .padding(28)
            .background(LinearGradient(colors: [Color(white: 0.45), Color(white: 0.28)], startPoint: .top, endPoint: .bottom))
            save(pingSheet, "\(dir)/design-ping.png")

            // ícono de la barra: cada modo, con y sin avisos sin leer, sobre barra clara y oscura (a 3×)
            let bar = VStack(alignment: .leading, spacing: 14) {
                Text("Barra de menú").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                ForEach([false, true], id: \.self) { dark in
                    HStack(spacing: 26) {
                        ForEach(NotchMode.allCases, id: \.self) { mode in
                            ForEach([true, false], id: \.self) { unread in
                                VStack(spacing: 6) {
                                    Image(nsImage: MenuBarIcon.image(mode: mode))
                                        .renderingMode(.template)
                                        .resizable()
                                        .interpolation(.high)
                                        .frame(width: 60, height: 54)
                                        .foregroundStyle(dark ? .white : .black)
                                    Text("\(mode.label)\(unread ? " · nuevos" : "")")
                                        .font(.system(size: 10)).foregroundStyle(dark ? .white.opacity(0.7) : .black.opacity(0.6))
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 10).fill(dark ? Color(white: 0.12) : Color(white: 0.93)))
                }
                // barra simulada (alto real de la barra en Macs con notch) junto a íconos del sistema, para ver la alineación
                HStack(spacing: 16) {
                    Image(systemName: "square.stack.3d.up.fill").font(.system(size: 15))
                    ForEach(NotchMode.allCases, id: \.self) { mode in
                        Image(nsImage: MenuBarIcon.image(mode: mode)).renderingMode(.template)
                    }
                    Image(systemName: "wifi").font(.system(size: 15))
                    Image(systemName: "battery.75percent").font(.system(size: 15))
                }
                .foregroundStyle(.white)
                .frame(height: 37)
                .padding(.horizontal, 12)
                .background(Color(red: 0.12, green: 0.16, blue: 0.26))
                .overlay(Rectangle().fill(.red.opacity(0.6)).frame(height: 0.5))  // línea del centro
                .scaleEffect(3, anchor: .topLeading)
                .frame(width: 900, height: 37 * 3, alignment: .topLeading)
            }
            .padding(28)
            .background(Color(white: 0.32))
            save(bar, "\(dir)/design-menubar.png")

            save(badges, "\(dir)/design-badges.png")
            save(icons, "\(dir)/design-icons.png")
        }

        static func save<V: View>(_ view: V, _ path: String) {
            let r = ImageRenderer(content: view)
            r.scale = 2
            guard let img = r.nsImage, let tiff = img.tiffRepresentation,
                let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
            else { return }
            try? png.write(to: URL(fileURLWithPath: path))
            print("ok \(path)")
        }
    }
#endif
