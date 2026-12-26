import AppKit
import NotchPingCore

/// Menu bar icon: monochrome (template) version of the "Ping" icon.
/// Top: the filled notch (no unread mark: the real notch already shows that).
/// Bottom: the mode: waves (normal), crossed bar (no popup), slashed eye (private) or pause (paused).
/// Drawn with vector strokes: crisp on any screen, and macOS tints it light or dark to match the menu bar.
@MainActor
enum MenuBarIcon {
    private static var cache: [String: NSImage] = [:]

    static func image(mode: NotchMode) -> NSImage {
        let key = mode.rawValue
        if let img = cache[key] { return img }
        let img = draw(mode: mode)
        cache[key] = img
        return img
    }

    private static func draw(mode: NotchMode) -> NSImage {
        let size = NSSize(width: 18, height: 20)
        let cx: CGFloat = 9  // center of the notch and of what goes below it
        // Optical compensation: the drawing's box sits slightly below center because the solid notch
        // puts the weight on top (measured on a real capture: with the box centered it looked high).
        let oy: CGFloat = 4.2
        let img = NSImage(size: size, flipped: true) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()

            // --- solid notch on top
            notchPath(x: cx - 6.5, y: oy, width: 13, height: 7, bottomRadius: 3, earRadius: 0.9).fill()

            // --- mode state, below the notch
            switch mode {
            case .normal:
                // waves going down from the notch
                for (r, width, alpha) in [(4.6, 1.8, 1.0), (7.6, 1.6, 0.8)] as [(CGFloat, CGFloat, CGFloat)] {
                    let arc = NSBezierPath()
                    arc.appendArc(withCenter: NSPoint(x: cx, y: oy + 5.8), radius: r, startAngle: 45, endAngle: 135, clockwise: false)
                    arc.lineWidth = width
                    arc.lineCapStyle = .round
                    NSColor.black.withAlphaComponent(alpha).setStroke()
                    arc.stroke()
                }
            case .silent:
                let bar = NSBezierPath()
                bar.move(to: NSPoint(x: cx - 4, y: oy + 12))
                bar.line(to: NSPoint(x: cx + 4, y: oy + 12))
                bar.lineWidth = 1.7
                bar.lineCapStyle = .round
                bar.stroke()
            case .privacy, .paused:
                let name = mode == .privacy ? "eye.slash" : "pause.fill"
                let config = NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold)
                if let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
                    let sz = sym.size
                    sym.draw(in: NSRect(x: cx - sz.width / 2, y: oy + 12 - sz.height / 2, width: sz.width, height: sz.height))
                }
            }
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "NotchPing"
        return img
    }

    /// Notch shape: rectangle with rounded bottom corners and, on top, small outward curves
    /// (the "ears" that join the notch to the screen edge).
    private static func notchPath(
        x: CGFloat, y: CGFloat, width w: CGFloat, height h: CGFloat,
        bottomRadius br: CGFloat, earRadius er: CGFloat
    ) -> NSBezierPath {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: x - er, y: y))
        p.line(to: NSPoint(x: x + w + er, y: y))
        // right ear
        p.curve(to: NSPoint(x: x + w, y: y + er), controlPoint1: NSPoint(x: x + w, y: y), controlPoint2: NSPoint(x: x + w, y: y))
        p.line(to: NSPoint(x: x + w, y: y + h - br))
        p.appendArc(withCenter: NSPoint(x: x + w - br, y: y + h - br), radius: br, startAngle: 0, endAngle: 90, clockwise: false)
        p.line(to: NSPoint(x: x + br, y: y + h))
        p.appendArc(withCenter: NSPoint(x: x + br, y: y + h - br), radius: br, startAngle: 90, endAngle: 180, clockwise: false)
        p.line(to: NSPoint(x: x, y: y + er))
        // left ear
        p.curve(to: NSPoint(x: x - er, y: y), controlPoint1: NSPoint(x: x, y: y), controlPoint2: NSPoint(x: x, y: y))
        p.close()
        return p
    }
}
