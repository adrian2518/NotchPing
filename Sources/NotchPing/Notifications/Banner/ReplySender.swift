import ApplicationServices
import Foundation
import NotchPingCore

/// One way to press "send" once the reply text is in the banner's field.
///
/// Apps expose the send control differently, so the sender tries a chain of strategies
/// (Chain of Responsibility). To support a new app, add a strategy.
protocol ReplySendStrategy: Sendable {
    var name: String { get }
    /// Tries to send. Returns nil if this strategy does not apply to the banner.
    func send(banner: AXElement, field: AXElement, text: String) -> AXError?
}

/// WhatsApp, Messages: the banner gets a "Send" custom action once the field is open.
struct BannerSendAction: ReplySendStrategy {
    let name = "banner send action"
    func send(banner: AXElement, field: AXElement, text: String) -> AXError? {
        banner.customActions.first { BannerVocabulary.isSend($0.label) }.map { banner.perform($0.raw) }
    }
}

/// A "Send" custom action on the text field itself.
struct FieldSendAction: ReplySendStrategy {
    let name = "field send action"
    func send(banner: AXElement, field: AXElement, text: String) -> AXError? {
        field.customActions.first { BannerVocabulary.isSend($0.label) }.map { field.perform($0.raw) }
    }
}

/// A real button labelled "Send" inside the banner.
struct SendButton: ReplySendStrategy {
    let name = "send button"
    func send(banner: AXElement, field: AXElement, text: String) -> AXError? {
        let button = banner.first { e in
            guard e.role == kAXButtonRole else { return false }
            let label = [e.title, e.axDescription, e.string(kAXHelpAttribute)].compactMap { $0 }.joined(separator: " ")
            return BannerVocabulary.isSend(label)
        }
        return button.map { $0.perform(kAXPressAction) }
    }
}

/// Telegram: with the field open the button is still called "Reply", and it is the one that sends.
struct ReplyActionSends: ReplySendStrategy {
    let name = "reply action as send"
    func send(banner: AXElement, field: AXElement, text: String) -> AXError? {
        banner.customActions.first { BannerVocabulary.isReply($0.label) }.map { banner.perform($0.raw) }
    }
}

/// Last resort: confirm the field (like pressing Return). Only counts if the field was emptied.
struct ConfirmField: ReplySendStrategy {
    let name = "confirm field"
    func send(banner: AXElement, field: AXElement, text: String) -> AXError? {
        guard field.actionNames.contains(kAXConfirmAction) else { return nil }
        let result = field.perform(kAXConfirmAction)
        Thread.sleep(forTimeInterval: 0.3)
        return result == .success && field.value != text ? .success : .failure
    }
}

/// Writes a reply into a native banner and sends it.
struct ReplySender: Sendable {
    var strategies: [any ReplySendStrategy] = [
        BannerSendAction(), FieldSendAction(), SendButton(), ReplyActionSends(), ConfirmField(),
    ]
    var log: DiagnosticsLog

    /// Presses Reply and waits for the text field. (Reply returns `cannotComplete` even when it works:
    /// what matters is that the field shows up.)
    static func openField(in banner: AXElement, timeout: TimeInterval = 1.2) -> AXElement? {
        if let field = textField(in: banner) { return field }
        guard let reply = banner.customActions.first(where: { BannerVocabulary.isReply($0.label) }) else { return nil }
        banner.perform(reply.raw)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let field = textField(in: banner) { return field }
            Thread.sleep(forTimeInterval: 0.03)
        }
        return nil
    }

    static func textField(in banner: AXElement) -> AXElement? {
        banner.first { $0.role == kAXTextAreaRole || $0.role == kAXTextFieldRole }
    }

    func send(_ text: String, banner: AXElement, bannerID: String) throws(ReplyError) {
        let tag = String(bannerID.prefix(6))
        guard let field = Self.openField(in: banner) else { throw .fieldUnavailable }
        guard field.set(kAXValueAttribute, text as CFString) == .success else { throw .couldNotType }
        Thread.sleep(forTimeInterval: 0.15)
        guard field.value == text else { throw .textRejected }

        // some apps add their Send action a moment after the text is in
        let deadline = Date().addingTimeInterval(0.3)
        while Date() < deadline, !banner.customActions.contains(where: { BannerVocabulary.isSend($0.label) }) {
            Thread.sleep(forTimeInterval: 0.05)
        }

        for strategy in strategies {
            guard let result = strategy.send(banner: banner, field: field, text: text) else { continue }
            log.note("\(tag) send via \(strategy.name) → \(result.rawValue)")
            if result.countsAsSuccess { return }
            throw .sendFailed(code: result.rawValue)
        }
        log.note("\(tag) no send control · actions \(banner.customActions.map(\.label))")
        throw .noSendControl
    }
}
