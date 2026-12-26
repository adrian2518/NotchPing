@preconcurrency import ApplicationServices
import NotchPingCore

/// Thin, typed wrapper over `AXUIElement`.
///
/// AX elements are opaque references that the Accessibility API allows using from any thread,
/// hence `@unchecked Sendable`.
struct AXElement: @unchecked Sendable {
    let ref: AXUIElement

    init(_ ref: AXUIElement) { self.ref = ref }

    static func application(pid: pid_t, timeout: Float = 0.5) -> AXElement {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, timeout)
        return AXElement(app)
    }

    /// Pid of the app that receives the keyboard, as Accessibility reports it (for diagnostics).
    static func focusedApplicationPID() -> pid_t? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.2)
        guard let app = AXElement(system).attribute(kAXFocusedApplicationAttribute),
            CFGetTypeID(app) == AXUIElementGetTypeID()
        else { return nil }
        var pid: pid_t = 0
        // swiftlint:disable:next force_cast
        return AXUIElementGetPid(app as! AXUIElement, &pid) == .success ? pid : nil
    }

    // MARK: Attributes

    func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(ref, name as CFString, &value) == .success ? value : nil
    }

    func string(_ name: String) -> String? { attribute(name) as? String }

    var role: String? { string(kAXRoleAttribute) }
    var subrole: String? { string(kAXSubroleAttribute) }
    var identifier: String? { string(kAXIdentifierAttribute) }
    var title: String? { string(kAXTitleAttribute) }
    var axDescription: String? { string(kAXDescriptionAttribute) }
    var value: String? { string(kAXValueAttribute) }

    var children: [AXElement] {
        ((attribute(kAXChildrenAttribute) as? [AXUIElement]) ?? []).map(AXElement.init)
    }

    /// Windows of an application element, or the error if the call failed.
    func windows() -> (windows: [AXElement], error: AXError) {
        var raw: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(ref, kAXWindowsAttribute as CFString, &raw)
        guard err == .success, let list = raw as? [AXUIElement] else { return ([], err == .success ? .failure : err) }
        return (list.map(AXElement.init), .success)
    }

    var position: CGPoint? {
        get {
            guard let v = attribute(kAXPositionAttribute), CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
            var p = CGPoint.zero
            // swiftlint:disable:next force_cast
            return AXValueGetValue(v as! AXValue, .cgPoint, &p) ? p : nil
        }
        nonmutating set {
            guard var p = newValue, let v = AXValueCreate(.cgPoint, &p) else { return }
            AXUIElementSetAttributeValue(ref, kAXPositionAttribute as CFString, v)
        }
    }

    var size: CGSize? {
        guard let v = attribute(kAXSizeAttribute), CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        // swiftlint:disable:next force_cast
        return AXValueGetValue(v as! AXValue, .cgSize, &size) ? size : nil
    }

    @discardableResult
    func set(_ name: String, _ value: CFTypeRef) -> AXError {
        AXUIElementSetAttributeValue(ref, name as CFString, value)
    }

    // MARK: Actions

    /// A custom action: the raw name used to perform it and its clean, human label.
    struct Action: Sendable {
        let raw: String
        let label: String
    }

    var actionNames: [String] {
        var names: CFArray?
        guard AXUIElementCopyActionNames(ref, &names) == .success else { return [] }
        return (names as? [String]) ?? []
    }

    var customActions: [Action] {
        actionNames.compactMap { raw in BannerVocabulary.label(ofCustomAction: raw).map { Action(raw: raw, label: $0) } }
    }

    @discardableResult
    func perform(_ action: String) -> AXError { AXUIElementPerformAction(ref, action as CFString) }

    // MARK: Tree search

    /// Depth-first search for the first element (self included) matching `predicate`.
    func first(maxDepth: Int = 8, where predicate: (AXElement) -> Bool) -> AXElement? {
        if predicate(self) { return self }
        guard maxDepth > 0 else { return nil }
        for child in children {
            if let hit = child.first(maxDepth: maxDepth - 1, where: predicate) { return hit }
        }
        return nil
    }

    /// All elements matching `predicate`, without descending into matches.
    func all(maxDepth: Int = 8, where predicate: (AXElement) -> Bool) -> [AXElement] {
        if predicate(self) { return [self] }
        guard maxDepth > 0 else { return [] }
        return children.flatMap { $0.all(maxDepth: maxDepth - 1, where: predicate) }
    }
}

extension AXError {
    /// Notification Center returns "cannot complete" for actions that did work (e.g. Reply).
    var countsAsSuccess: Bool { self == .success || self == .cannotComplete }
}
