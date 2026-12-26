import Foundation
import Testing

@testable import NotchPingCore

@Suite struct BannerVocabularyTests {
    @Test func parsesCustomActionNames() {
        #expect(BannerVocabulary.label(ofCustomAction: "Name:\u{200E}Responder\nTarget:0x0\nSelector:(null)") == "Responder")
        #expect(BannerVocabulary.label(ofCustomAction: "Name:Marcar como leído\nTarget:0x0") == "Marcar como leído")
        #expect(BannerVocabulary.label(ofCustomAction: "AXPress") == nil)
    }

    @Test func classifies() {
        #expect(BannerVocabulary.isReply("Responder"))
        #expect(BannerVocabulary.isReply("Reply"))
        #expect(BannerVocabulary.isSend("Enviar"))
        #expect(BannerVocabulary.isInteractive("Aceptar"))
        #expect(BannerVocabulary.isInteractive("Verificar"))
        #expect(!BannerVocabulary.isInteractive("Responder"))
    }

    @Test func extraButtonsDropChromeReplyAndDestructive() {
        let labels = ["Ocultar detalles", "Marcar como leído", "Responder", "Cerrar", "Bloquear", "Posponer"]
        #expect(BannerVocabulary.extraButtons(labels) == ["Marcar como leído", "Posponer"])
    }
}

@Suite struct BannerParserTests {
    @Test func appNameComesFromTheDescription() throws {
        let r = try #require(
            BannerParser.parse(
                title: "Marta", subtitle: "", body: "¿Vamos?",
                description: "WhatsApp, Marta, ¿Vamos?"))
        #expect(r.payload == NotificationPayload(title: "Marta", body: "¿Vamos?", app: "WhatsApp"))
    }

    @Test func subtitleAndBodyJoinInTheBody() throws {
        let r = try #require(BannerParser.parse(title: "Mail", subtitle: "Factura", body: "Adjunta", description: ""))
        #expect(r.payload.body == "Factura\nAdjunta")
        #expect(r.payload.app == nil)
    }

    @Test func firstTextIsTheTitleWhenTitleIsMissing() throws {
        let r = try #require(BannerParser.parse(title: "", subtitle: "", body: "Solo cuerpo", description: ""))
        #expect(r.payload.title == "Solo cuerpo")
        #expect(r.payload.body == nil)
    }

    @Test func emptyBannerIsNotReadyYet() {
        #expect(BannerParser.parse(title: "", subtitle: "", body: "", description: "App") == nil)
    }

    @Test func signatureChangesWithText() throws {
        let a = try #require(BannerParser.parse(title: "M", subtitle: "", body: "1", description: ""))
        let b = try #require(BannerParser.parse(title: "M", subtitle: "", body: "2", description: ""))
        #expect(a.signature != b.signature)
    }
}

@Suite struct DedupeTrackerTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    @Test func databaseCopyOfABannerIsConsumedOnce() {
        var d = DedupeTracker()
        d.noteBanner(title: "\u{200E}Marta", body: "Hola", at: t0)
        let first = d.consumeDatabase(title: "Marta", body: "Hola", at: t0 + 5)
        let second = d.consumeDatabase(title: "Marta", body: "Hola", at: t0 + 6)
        #expect(first)
        #expect(!second)
    }

    @Test func differentTextIsNotADuplicate() {
        var d = DedupeTracker()
        d.noteBanner(title: "Marta", body: "Hola", at: t0)
        let duplicate = d.consumeDatabase(title: "Marta", body: "Chau", at: t0 + 5)
        #expect(!duplicate)
    }

    @Test func oldBannersExpire() {
        var d = DedupeTracker(window: 90)
        d.noteBanner(title: "Marta", body: nil, at: t0)
        let duplicate = d.consumeDatabase(title: "Marta", body: nil, at: t0 + 91)
        #expect(!duplicate)
        #expect(d.count == 0)
    }
}

@Suite struct HoldTrackerTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    @Test func missingBannerIsGoneOnlyAfterTheGracePeriod() {
        var h = HoldTracker(maxHold: 20, goneAfter: 0.4)
        h.hold("A", signature: "s", canReply: true, buttons: [], at: t0)
        let firstMiss = h.reconcile(live: [], at: t0 + 1)  // starts counting
        let shortMiss = h.reconcile(live: [], at: t0 + 1.2)  // 0.2 s
        let longMiss = h.reconcile(live: [], at: t0 + 1.5)
        #expect(firstMiss.gone.isEmpty)
        #expect(shortMiss.gone.isEmpty)
        #expect(longMiss.gone.map(\.id) == ["A"])
        #expect(h.isEmpty)
    }

    @Test func reappearingBannerResetsTheGracePeriod() {
        var h = HoldTracker(goneAfter: 0.4)
        h.hold("A", signature: "s", canReply: true, buttons: [], at: t0)
        _ = h.reconcile(live: [], at: t0 + 1)
        _ = h.reconcile(live: ["A"], at: t0 + 1.1)
        let out = h.reconcile(live: [], at: t0 + 1.6)
        #expect(out.gone.isEmpty)
    }

    @Test func expiresAfterMaxHoldUnlessPinned() {
        var h = HoldTracker(maxHold: 20)
        h.hold("A", signature: "s", canReply: true, buttons: [], at: t0)
        h.hold("B", signature: "s", canReply: true, buttons: [], at: t0)
        h.pinned = ["B"]
        let early = h.reconcile(live: ["A", "B"], at: t0 + 10)
        let late = h.reconcile(live: ["A", "B"], at: t0 + 21)
        #expect(early.expired.isEmpty)
        #expect(late.expired == ["A"])
        #expect(h["B"] != nil)
    }

    @Test func release() {
        var h = HoldTracker()
        h.hold("A", signature: "s", canReply: false, buttons: ["Posponer"], at: t0)
        let first = h.release("A")
        let second = h.release("A")
        #expect(first)
        #expect(!second)
    }
}
