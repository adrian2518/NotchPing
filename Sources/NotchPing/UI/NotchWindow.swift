import AppKit
import Combine
import NotchPingCore
import SwiftUI

/// Borderless panel floating above the menu bar; it doesn't steal focus and lets
/// clicks outside the black shape pass through.
final class NotchPanel: NSPanel {
    /// Only while typing a reply: a "non-activating" panel can receive keyboard input without taking
    /// the foreground away from the app you are using.
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }

    // Without this macOS pushes the window down so it doesn't cover the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// The panel is large and transparent; this makes it "exist" only where the shape is.
final class NotchHostingView<Content: View>: NSHostingView<Content> {
    weak var model: NotchModel?

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let window, let model else { return nil }
        let inWindow = superview?.convert(point, to: nil) ?? point
        let onScreen = window.convertPoint(toScreen: inWindow)
        let captures = MainActor.assumeIsolated { model.capturesClicks(at: onScreen) }
        return captures ? super.hitTest(point) : nil
    }
}

@MainActor
final class NotchWindowController {
    private let model: NotchModel
    private let panel: NotchPanel
    private var hoverTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private var replyObserver: AnyCancellable?
    private var keyboardObserver: AnyCancellable?
    /// The app that was active before a reply made NotchPing active; it gets the keyboard back afterwards.
    private var appBeforeReply: NSRunningApplication?

    private static let windowSize = CGSize(width: 640, height: 380)

    init(model: NotchModel) {
        self.model = model

        panel = NotchPanel(
            contentRect: CGRect(origin: .zero, size: Self.windowSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let hosting = NotchHostingView(rootView: NotchRootView(model: model))
        hosting.model = model
        hosting.sizingOptions = []  // keeps SwiftUI from resizing the window
        panel.contentView = hosting

        // opening the reply field lets the panel receive keyboard input; closing it gives it back
        replyObserver = model.$replyingID.removeDuplicates().sink { [weak self] id in
            DispatchQueue.main.async {
                guard let self else { return }
                if id != nil {
                    self.panel.allowsKey = true
                    self.panel.makeKey()
                } else if self.panel.allowsKey {
                    self.panel.allowsKey = false
                    self.panel.resignKey()
                    self.appBeforeReply?.activate()
                    self.appBeforeReply = nil
                }
            }
        }
        keyboardObserver = model.$keyboardRequest.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.takeKeyboardFromNativeField() }
        }
    }

    var contentView: NSView? { panel.contentView }

    /// The native reply field takes the keyboard when it opens, and a non-activating panel calling `makeKey()`
    /// does not get it back (measured on macOS 27.3, ADR 0010). Activating NotchPing does; the app that was
    /// active is activated again when the reply ends.
    private func takeKeyboardFromNativeField() {
        guard model.replyingID != nil else { return }
        if let front = NSWorkspace.shared.frontmostApplication, front != .current { appBeforeReply = front }
        NSApp.activate()
        panel.allowsKey = true
        panel.makeKey()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            let pid = AXElement.focusedApplicationPID()
            self?.model.eventLog.note("reply keyboard → \(pid == getpid() ? "notch" : pid.map(String.init) ?? "?")")
        }
    }

    func show() {
        reposition()
        panel.orderFrontRegardless()

        // Hover is resolved by polling the mouse: works even if the app is not active
        // and needs no special permissions.
        setHoverRate(fast: false)

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.model.metrics = NotchMetrics.detect()
                self?.reposition()
            }
        }
    }

    private func reposition() {
        let f = model.metrics.screenFrame
        let size = Self.windowSize
        panel.setFrame(
            CGRect(x: f.midX - size.width / 2, y: f.maxY - size.height, width: size.width, height: size.height),
            display: true
        )
    }

    /// Hover rate: 30 Hz with the mouse near the notch (inside the panel area), 5 Hz far away.
    /// So it doesn't wake up 30 times per second while you use the Mac elsewhere on screen.
    private var hoverFast: Bool?

    private func setHoverRate(fast: Bool) {
        guard hoverFast != fast else { return }
        hoverFast = fast
        hoverTimer?.invalidate()
        let interval = fast ? 1.0 / 30.0 : 1.0 / 5.0
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickHover() }
        }
        t.tolerance = interval * 0.3
        RunLoop.main.add(t, forMode: .common)
        hoverTimer = t
    }

    private func tickHover() {
        let mouse = NSEvent.mouseLocation
        // near = inside the panel (slightly enlarged), or with the notch open / showing a notification
        let near = panel.frame.insetBy(dx: -40, dy: -40).contains(mouse) || model.state != .idle
        // no need to compute the notch shape when far: the mouse is surely not over it
        let inside = near && model.screenRect(inflated: true).contains(mouse)
        model.updateHover(inside: inside)
        setHoverRate(fast: near)
    }
}
