import ActivityKit
import AppIntents
import UIKit

/// The count in the Dynamic Island and on the Lock Screen.
struct CountActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var subs: Double?
        var fmt: String
        var label: String
        var color: String?
        var time: Date
    }
    var id: String
    var name: String
}

/// One channel at a time.
enum Island {
    private static let picture = "island-pic"

    static var current: Activity<CountActivity>? {
        Activity<CountActivity>.activities.first { $0.activityState == .active || $0.activityState == .stale }
    }

    static func image() -> UIImage? { Store.data(picture).flatMap(UIImage.init(data:)) }

    static func content(_ c: Channel, _ s: AppState) -> ActivityContent<CountActivity.ContentState> {
        ActivityContent(state: .init(subs: c.subs, fmt: s.fmt, label: Lang.t("subscribers"), color: s.look(c.id).col, time: Date()), staleDate: nil)
    }

    /// Returns false when iOS doesn't allow it.
    static func start(_ c: Channel, _ s: AppState) async -> Bool {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
        await stop()
        if let big = await YouTube.picture(c.pic) {
            let size = CGSize(width: 132, height: 132), f = UIGraphicsImageRendererFormat()
            f.scale = 1
            let small = UIGraphicsImageRenderer(size: size, format: f).jpegData(withCompressionQuality: 0.8) { _ in big.draw(in: CGRect(origin: .zero, size: size)) }
            Store.write(small, picture)
        } else {
            Store.write(Data(), picture)
        }
        return (try? Activity.request(attributes: CountActivity(id: c.id, name: c.name), content: content(c, s), pushType: nil)) != nil
    }

    static func stop() async {
        for a in Activity<CountActivity>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }

    /// Passes on new numbers, when they are for the channel that is showing.
    static func update(_ channels: [Channel], _ s: AppState, force: Bool = false) async {
        guard let a = current, let c = channels.first(where: { $0.id == a.attributes.id }) else { return }
        let new = content(c, s), old = a.content.state
        let same = old.subs == new.state.subs && old.fmt == new.state.fmt && old.color == new.state.color && old.label == new.state.label
        if same && !force && Date().timeIntervalSince(old.time) < 60 { return }
        await a.update(new)
    }
}

/// The refresh button. iOS runs it inside the app, without opening it.
struct RefreshIsland: LiveActivityIntent {
    static let title: LocalizedStringResource = "Refresh count"
    static let isDiscoverable = false

    /// Inside the app its own copy is always there. The shared one depends on how the app was signed.
    private var saved: AppState? {
        UserDefaults.standard.string(forKey: "state").flatMap { AppState.parse(Data($0.utf8)) } ?? Store.read()
    }

    func perform() async throws -> some IntentResult {
        if let id = Island.current?.attributes.id, let s = saved, let c = await YouTube.channel(id, key: s.key) {
            Store.log(c)
            await Island.update([c], s, force: true)
        }
        return .result()
    }
}
