import Testing

@testable import NotchPingCore

@Suite struct ConversationTests {
    private func chat(_ title: String, app: String = "WhatsApp", bundleID: String = "net.whatsapp.WhatsApp") -> Conversation {
        Conversation(title: title, app: app, bundleID: bundleID)
    }

    @Test func sameAppAndTitleIsTheSameChat() {
        #expect(chat("Marta").matches(chat("\u{200E}Marta")))
    }

    @Test func privateChatAndGroupStayApart() {
        #expect(!chat("Marta").matches(chat("Team")))
    }

    @Test func appsStayApart() {
        #expect(!chat("Marta").matches(chat("Marta", app: "Telegram", bundleID: "ru.keepcoder.Telegram")))
    }

    @Test func aBannerWithoutBundleIDMatchesByAppName() {
        #expect(chat("Marta", app: "\u{200E}WhatsApp", bundleID: "").matches(chat("Marta")))
        #expect(!chat("Marta", app: "Telegram", bundleID: "").matches(chat("Marta")))
    }

    @Test func onlyMessagingAppsHaveChats() {
        let mail = chat("Marta", app: "Mail", bundleID: "com.apple.mail")
        #expect(!mail.matches(mail))
        let banner = chat("Marta", app: "Mail", bundleID: "")
        #expect(!banner.matches(banner))
    }

    @Test func nothingToIdentifyTheChatMatchesNothing() {
        #expect(!chat("").matches(chat("")))
        #expect(!chat("Done", app: "", bundleID: "").matches(chat("Done", app: "", bundleID: "")))
    }
}
