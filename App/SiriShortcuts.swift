import AppIntents

/// "How many subscribers do I have in SubCount?"
struct SubscriberCount: AppIntent {
    static let title: LocalizedStringResource = "Get subscriber count"
    static let description = IntentDescription("Tells you how many subscribers a saved channel has.")
    @Parameter(title: "Channel") var channel: ChannelEntity?

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await Answer.subscribers(channel?.id)
        return .result(value: text, dialog: "\(text)")
    }
}

/// "How many subscribers does Ethan have in SubCount?" Looks through the saved channels.
struct ChannelSubscribers: AppIntent {
    static let title: LocalizedStringResource = "Get subscribers of a channel"
    static let description = IntentDescription("Asks for one of your saved channels and tells you its subscribers.")
    @Parameter(title: "Channel", requestValueDialog: "Which channel?") var channel: ChannelEntity

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = await Answer.subscribers(channel.id)
        return .result(value: text, dialog: "\(text)")
    }
}

/// For automations in the Shortcuts app, such as "when I open YouTube".
struct RefreshCounts: AppIntent {
    static let title: LocalizedStringResource = "Refresh counts"
    static let description = IntentDescription("Updates the widgets and the Dynamic Island without opening SubCount.")

    func perform() async throws -> some IntentResult {
        await Background.run()
        return .result()
    }
}

enum Answer {
    /// Siri speaks the iPhone's language, so this follows that and not the switch in the app.
    static func subscribers(_ id: String?) async -> String {
        let nl = Bundle.main.preferredLocalizations.first == "nl"
        guard let state = Store.read(), let saved = state.mine.first(where: { $0.id == id }) ?? state.mine.first else {
            return nl ? "Voeg eerst een kanaal toe in SubCount." : "Add a channel in SubCount first."
        }
        let c = await YouTube.channel(saved.id, key: state.key) ?? saved
        guard let subs = c.subs else {
            return nl ? "\(c.name) verbergt het aantal abonnees." : "\(c.name) hides its subscriber count."
        }
        let n = Int(subs).formatted()
        if nl { return "\(c.name) heeft \(subs >= 1000 ? "ongeveer " : "")\(n) abonnees." }
        return "\(c.name) has \(subs >= 1000 ? "about " : "")\(n) subscribers."
    }
}

struct SiriShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SubscriberCount(),
                    phrases: ["How many subscribers do I have in \(.applicationName)",
                              "How many subs do I have in \(.applicationName)",
                              "How much subscribers do I have in \(.applicationName)",
                              "How much subs do I have in \(.applicationName)",
                              "Check my subscribers in \(.applicationName)",
                              "Check my subs in \(.applicationName)",
                              "\(.applicationName) subscribers",
                              "Ask \(.applicationName) how many subscribers I have"],
                    shortTitle: "Subscribers",
                    systemImageName: "person.2.fill")
        AppShortcut(intent: ChannelSubscribers(),
                    phrases: ["How many subscribers does \(\.$channel) have in \(.applicationName)",
                              "How many subs does \(\.$channel) have in \(.applicationName)",
                              "How much subscribers does \(\.$channel) have in \(.applicationName)",
                              "How much subs does \(\.$channel) have in \(.applicationName)"],
                    shortTitle: "Subscribers of a channel",
                    systemImageName: "person.crop.circle.badge.questionmark")
    }
}
