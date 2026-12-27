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
        manualCall: Bool = false, detected: Bool = false,
        sharing: NotchMode = .privacy, autoSharing: Bool = true, sharingDetected: Bool = false
    ) -> ModePolicy {
        ModePolicy(
            manualMode: manual, callMode: call, autoDetectCalls: auto, manualInCall: manualCall, detectedCall: detected,
            sharingMode: sharing, autoDetectSharing: autoSharing, detectedSharing: sharingDetected)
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

    @Test func sharingUsesTheMoreRestrictiveMode() {
        #expect(policy(sharingDetected: true).effectiveMode == .privacy)
        #expect(policy(manual: .paused, sharingDetected: true).effectiveMode == .paused)
        // sharing is stricter than the call mode, whatever order they are applied in
        #expect(policy(call: .silent, detected: true, sharing: .privacy, sharingDetected: true).effectiveMode == .privacy)
        #expect(policy(call: .paused, detected: true, sharing: .silent, sharingDetected: true).effectiveMode == .paused)
    }

    @Test func sharingIsIndependentOfCalls() {
        #expect(policy(sharingDetected: true).sharingScreen)
        #expect(!policy(sharingDetected: true).inCall)
        #expect(!policy(sharingDetected: true).drops(.muteInCalls))
        #expect(!policy(detected: true).sharingScreen)
    }

    @Test func detectedSharingIgnoredWhenAutoDetectIsOff() {
        #expect(!policy(autoSharing: false, sharingDetected: true).sharingScreen)
        #expect(policy(autoSharing: false, sharingDetected: true).effectiveMode == .normal)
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
