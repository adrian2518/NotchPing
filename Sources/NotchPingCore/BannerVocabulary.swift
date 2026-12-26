import Foundation

/// Words used to classify the actions of a macOS notification banner.
///
/// Notification Center exposes the banner's buttons as accessibility "custom actions" named in the
/// system language, so classification is by keyword. Add your language here.
public enum BannerVocabulary {
    /// Opens the inline reply field.
    public static let reply = ["reply", "responder", "respond", "répondre", "antworten", "rispondi", "responde"]
    /// Sends the text in the reply field.
    public static let send = ["enviar", "send", "envoyer", "senden", "invia"]
    /// Closes the banner.
    public static let close = ["close", "cerrar", "fermer", "schließen", "schliessen", "chiudi", "fechar", "dismiss", "sluiten"]
    /// System chrome, never shown as buttons.
    public static let generic = [
        "mostrar", "ocultar", "show", "hide", "cerrar", "close", "dismiss", "details", "detalles",
        "más acciones", "more", "fermer", "schließen", "afficher", "enviar", "send", "envoyer", "senden",
    ]
    /// Actions that are never offered from the notch.
    public static let destructive = [
        "bloquear", "block", "eliminar", "delete", "borrar", "remove", "report", "denunciar",
        "spam", "unsubscribe", "darse de baja", "cancelar suscripción", "silenciar", "mute",
    ]
    /// Calls, meetings, permissions and verifications: these banners stay native.
    public static let interactive = [
        "accept", "decline", "answer", "reject", "join", "aceptar", "rechazar", "contestar",
        "atender", "colgar", "unirse", "unirme", "accepter", "refuser", "annehmen", "ablehnen",
        "permitir", "allow", "deny", "approve", "aprobar", "declinar", "autorizar", "authorize", "verif", "confirm",
    ]

    public static func matches(_ label: String, _ words: [String]) -> Bool {
        let l = label.lowercased()
        return words.contains { l.contains($0) }
    }

    public static func isReply(_ label: String) -> Bool { matches(label, reply) }
    public static func isSend(_ label: String) -> Bool { matches(label, send) }
    public static func isGeneric(_ label: String) -> Bool { matches(label, generic) }
    public static func isDestructive(_ label: String) -> Bool { matches(label, destructive) }
    public static func isInteractive(_ label: String) -> Bool { matches(label, interactive) }

    /// Buttons worth showing in the notch: not chrome, not reply, not destructive.
    public static func extraButtons(_ labels: [String]) -> [String] {
        labels.filter { !isGeneric($0) && !isReply($0) && !isDestructive($0) }
    }

    /// `"Name:‎Responder\nTarget:0x0\nSelector:(null)"` → `"Responder"` (without bidi marks).
    /// Returns nil for standard actions such as `AXPress`.
    public static func label(ofCustomAction raw: String) -> String? {
        guard raw.hasPrefix("Name:") else { return nil }
        let line = raw.dropFirst(5).prefix { $0 != "\n" }
        return String(line).cleanedInvisibles
    }
}
