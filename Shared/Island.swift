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
        var goal: Double?
        var bar: String?
        var barColor: String?
        var text: Bool?
    }
    var id: String
    var name: String
    var pic: Data        // small, because everything together may be 4 KB
}

/// One channel at a time.
enum Island {
    private static let picture = "island-pic"

    static var current: Activity<CountActivity>? {
        Activity<CountActivity>.activities.first { $0.activityState == .active || $0.activityState == .stale }
    }

    static func image() -> UIImage? { Store.data(picture).flatMap(UIImage.init(data:)) }

    static func content(_ c: Channel, _ s: AppState) -> ActivityContent<CountActivity.ContentState> {
        ActivityContent(state: .init(subs: c.subs, fmt: s.fmt, label: Lang.t("subscribers"), color: s.look(c.id).col, time: Date(), goal: s.hides("goal") ? nil : s.goals?[c.id + "subs"]?.n, bar: s.theme?.bar, barColor: s.barColor(c.id), text: !s.hides("gtext")), staleDate: nil)
    }

    /// Returns false when iOS doesn't allow it.
    static func start(_ c: Channel, _ s: AppState) async -> Bool {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
        await stop()
        var tiny = Data()
        if let big = await YouTube.picture(c.pic) {
            Store.write(jpeg(big, 132, 0.8), picture)
            for q in [0.8, 0.6, 0.4, 0.2] {
                tiny = jpeg(big, 56, q)
                if tiny.count < 2000 { break }
            }
            if tiny.count > 2300 { tiny = Data() }
        } else {
            Store.write(Data(), picture)
        }
        return (try? Activity.request(attributes: CountActivity(id: c.id, name: c.name, pic: tiny), content: content(c, s), pushType: nil)) != nil
    }

    private static func jpeg(_ i: UIImage, _ side: CGFloat, _ quality: CGFloat) -> Data {
        let size = CGSize(width: side, height: side), f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: size, format: f).jpegData(withCompressionQuality: quality) { _ in i.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// Ends leftovers from an earlier start. Two at once would share the Dynamic Island and hide the count.
    static func tidy() async {
        guard let keep = current?.id else { return }
        for a in Activity<CountActivity>.activities where a.id != keep { await a.end(nil, dismissalPolicy: .immediate) }
    }

    static func stop() async {
        for a in Activity<CountActivity>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }

    /// Passes on new numbers, when they are for the channel that is showing.
    static func update(_ channels: [Channel], _ s: AppState, force: Bool = false) async {
        guard let a = current, let c = channels.first(where: { $0.id == a.attributes.id }) else { return }
        let new = content(c, s), old = a.content.state
        var same = new.state
        same.time = old.time
        if same == old && !force && Date().timeIntervalSince(old.time) < 60 { return }
        await a.update(new)
    }
}

/// Fetches everything the closed app can show: the Dynamic Island and the widgets.
enum Refresh {
    /// Inside the app its own copy is always there. The shared one depends on how the app was signed.
    static var saved: AppState? {
        UserDefaults.standard.string(forKey: "state").flatMap { AppState.parse(Data($0.utf8)) } ?? Store.read()
    }

    static func island(force: Bool = true) async {
        guard let id = Island.current?.attributes.id, let s = saved, let c = await YouTube.channel(id, key: s.key) else { return }
        Store.log(c)
        await Island.update([c], s, force: force)
    }
}

/// The refresh button. iOS runs it inside the app, without opening it.
struct RefreshIsland: LiveActivityIntent {
    static let title: LocalizedStringResource = "Refresh count"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await Refresh.island()
        return .result()
    }
}
