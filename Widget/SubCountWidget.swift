import WidgetKit
import SwiftUI
import CryptoKit

// MARK: Data

struct CountEntry: TimelineEntry {
    let date: Date
    var model: CountModel?
    var message = ""
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CountEntry { sample }

    func snapshot(for config: PickChannel, in context: Context) async -> CountEntry {
        let e = await entry(config)
        return e.model == nil && context.isPreview ? sample : e
    }

    func timeline(for config: PickChannel, in context: Context) async -> Timeline<CountEntry> {
        Timeline(entries: [await entry(config)], policy: .after(Date().addingTimeInterval(15 * 60)))
    }

    private var sample: CountEntry {
        CountEntry(date: Date(), model: CountModel(channel: Channel(id: "", name: "Your channel", pic: "", subs: 1560, views: 248_310), fmt: "exact"))
    }

    private func entry(_ config: PickChannel) async -> CountEntry {
        guard let state = Store.read() else { return note("Open SubCount once to connect this widget") }
        // A removed channel, or none chosen yet, falls back to the first one.
        guard let saved = state.mine.first(where: { $0.id == config.channel?.id }) ?? state.mine.first else {
            return note("Add a channel in SubCount")
        }
        let live = await YouTube.channel(saved.id, key: state.key)
        if let live { Store.log(live) }
        let c = live ?? saved
        let avatar = await YouTube.picture(c.pic)
        return CountEntry(date: Date(), model: CountModel(channel: c, fmt: state.fmt, avatar: avatar, background: avatar.flatMap(Blur.backdrop)))
    }

    private func note(_ s: String) -> CountEntry { CountEntry(date: Date(), message: s) }
}

enum YouTube {
    private struct Reply: Decodable {
        struct Item: Decodable { let snippet: Snippet; let statistics: Stats }
        struct Snippet: Decodable { let title: String; let thumbnails: [String: Thumb]? }
        struct Thumb: Decodable { let url: String }
        struct Stats: Decodable { let subscriberCount: String?; let viewCount: String?; let hiddenSubscriberCount: Bool? }
        let items: [Item]?
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        return URLSession(configuration: c)
    }()

    static func channel(_ id: String, key: String) async -> Channel? {
        guard !key.isEmpty, var u = URLComponents(string: "https://www.googleapis.com/youtube/v3/channels") else { return nil }
        u.queryItems = [.init(name: "part", value: "snippet,statistics"), .init(name: "id", value: id), .init(name: "key", value: key)]
        guard let url = u.url, let (d, r) = try? await session.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200,
              let item = (try? JSONDecoder().decode(Reply.self, from: d))?.items?.first else { return nil }
        let s = item.statistics
        let pics = item.snippet.thumbnails
        return Channel(id: id, name: item.snippet.title, pic: (pics?["medium"] ?? pics?["default"])?.url ?? "",
                       subs: s.hiddenSubscriberCount == true ? nil : s.subscriberCount.flatMap(Double.init),
                       views: s.viewCount.flatMap(Double.init) ?? 0)
    }

    /// Profile picture, kept on disk so the widget still looks right offline.
    static func picture(_ address: String) async -> UIImage? {
        guard let url = URL(string: address), let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let name = SHA256.hash(data: Data(address.utf8)).map { String(format: "%02x", $0) }.joined()
        let file = dir.appendingPathComponent(name)
        if let d = try? Data(contentsOf: file), let i = UIImage(data: d) { return i }
        guard let (d, _) = try? await session.data(from: url), let i = UIImage(data: d) else { return nil }
        try? d.write(to: file)
        return i
    }
}

// MARK: Widget

struct WidgetBody: View {
    @Environment(\.widgetFamily) private var family
    let entry: CountEntry
    var body: some View {
        Group {
            if let m = entry.model {
                switch family {
                case .systemSmall: SmallCount(m: m)
                case .accessoryCircular: LockCircle(m: m)
                case .accessoryRectangular: LockLong(m: m)
                case .accessoryInline: Text(formatCount(m.channel.subs, m.fmt) + " subscribers")
                default: LongCount(m: m)
                }
            } else {
                Text(entry.message).font(.system(size: 14, weight: .medium)).minimumScaleFactor(0.7).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .containerBackground(for: .widget) {
            switch family {
            case .systemSmall, .systemMedium: Backdrop(image: entry.model?.background)
            case .accessoryCircular: AccessoryWidgetBackground()
            default: Color.clear
            }
        }
        .widgetURL(entry.model.flatMap { URL(string: "subcount://channel/\($0.channel.id)") })
    }
}

@main
struct SubCountWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "SubCountWidget", intent: PickChannel.self, provider: Provider()) { WidgetBody(entry: $0) }
            .configurationDisplayName("Subscribers")
            .description("Subscriber count for one of your channels.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
