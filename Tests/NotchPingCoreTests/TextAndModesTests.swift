import Testing

@testable import NotchPingCore

@Suite struct CleanedInvisiblesTests {
    @Test func removesBidiMarksAndTrims() {
        #expect("\u{200E}Marta\u{200F} ".cleanedInvisibles == "Marta")
        #expect("a\u{200B}b".cleanedInvisibles == "ab")
    }

    @Test func keepsVisibleText() {
        #expect("¿Vamos a comer? 😀".cleanedInvisibles == "¿Vamos a comer? 😀")
    }
}

@Suite struct ModePolicyTests {
    func policy(
        manual: NotchMode = .normal, call: NotchMode = .silent, auto: Bool = true,
        manualCall: Bool = false, detected: Bool = false
    ) -> ModePolicy {
        ModePolicy(manualMode: manual, callMode: call, autoDetectCalls: auto, manualInCall: manualCall, detectedCall: detected)
    }

    @Test func noCallUsesManualMode() {
        #expect(policy(manual: .privacy).effectiveMode == .privacy)
        #expect(!policy().inCall)
    }

    @Test func callUsesTheMoreRestrictiveMode() {
        #expect(policy(manual: .normal, call: .silent, detected: true).effectiveMode == .silent)
        #expect(policy(manual: .paused, call: .silent, detected: true).effectiveMode == .paused)
    }

    @Test func detectedCallIgnoredWhenAutoDetectIsOff() {
        #expect(!policy(auto: false, detected: true).inCall)
        #expect(policy(auto: false, manualCall: true).inCall)
    }

    @Test func rules() {
        #expect(!policy().drops(.normal))
        #expect(!policy().drops(.muteInCalls))
        #expect(policy(detected: true).drops(.muteInCalls))
        #expect(policy().drops(.muteAlways))
    }
}

@Suite struct AppRuleBookTests {
    @Test func bundleIDWinsOverName() {
        var book = AppRuleBook()
        book.set(.muteAlways, for: "com.tinyspeck.slackmacgap")
        book.set(.muteInCalls, for: "slack")
        #expect(book.rule(bundleID: "com.tinyspeck.slackmacgap", app: "Slack") == .muteAlways)
        #expect(book.rule(bundleID: "", app: "Slack") == .muteInCalls)
        #expect(book.rule(bundleID: "other", app: "Other") == .normal)
    }

    @Test func settingNormalRemovesTheRule() {
        var book = AppRuleBook.defaults
        book.set(.normal, for: "com.microsoft.teams2")
        #expect(book.rules["com.microsoft.teams2"] == nil)
    }

    @Test func key() {
        #expect(AppRuleBook.key(bundleID: "", app: "Mail") == "mail")
        #expect(AppRuleBook.key(bundleID: "com.apple.mail", app: "Mail") == "com.apple.mail")
    }
}

@Suite struct PayloadTests {
    @Test func clampsSizes() {
        let p = NotificationPayload(title: String(repeating: "t", count: 1000), body: String(repeating: "b", count: 10000), duration: 999)
            .clamped
        #expect(p.title.count == NotificationPayload.maxTitleLength)
        #expect(p.body?.count == NotificationPayload.maxBodyLength)
        #expect(p.duration == 60)
    }
}
