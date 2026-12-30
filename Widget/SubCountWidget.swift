import WidgetKit
import SwiftUI
import AppIntents
import CryptoKit

// MARK: Choosing a channel

struct ChannelEntity: AppEntity {
    let id: String
    let name: String
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Channel"
    static let defaultQuery = ChannelQuery()
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ChannelQuery: EntityQuery {
    private var all: [ChannelEntity] { (Store.read()?.mine ?? []).map { ChannelEntity(id: $0.id, name: $0.name) } }
    func entities(for ids: [String]) async throws -> [ChannelEntity] { all.filter { ids.contains($0.id) } }
    func suggestedEntities() async throws -> [ChannelEntity] { all }
    func defaultResult() async -> ChannelEntity? { all.first }
}

struct PickChannel: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a channel"
    static let description = IntentDescription("Pick one of your saved channels.")
    @Parameter(title: "Channel") var channel: ChannelEntity?
}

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
        guard let s = Store.read() else { return CountEntry(date: Date(), message: "Open SubCount once to connect this widget") }
        guard var c = s.mine.first(where: { $0.id == config.channel?.id }) ?? s.mine.first else {
            return CountEntry(date: Date(), message: "Add a channel in SubCount")
        }
        if let live = await YouTube.stats(c.id, key: s.key) { c.subs = live.subs; c.views = live.views }
        let avatar = await YouTube.picture(c.pic)
        return CountEntry(date: Date(), model: CountModel(channel: c, fmt: s.fmt, avatar: avatar, background: avatar.flatMap(Blur.backdrop)))
    }
}

enum YouTube {
    private struct Reply: Decodable {
        struct Item: Decodable { let statistics: Stats }
        struct Stats: Decodable { let subscriberCount: String?; let viewCount: String?; let hiddenSubscriberCount: Bool? }
        let items: [Item]?
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        return URLSession(configuration: c)
    }()

    static func stats(_ id: String, key: String) async -> (subs: Double?, views: Double)? {
        guard !key.isEmpty, var u = URLComponents(string: "https://www.googleapis.com/youtube/v3/channels") else { return nil }
        u.queryItems = [.init(name: "part", value: "statistics"), .init(name: "id", value: id), .init(name: "key", value: key)]
        guard let url = u.url, let (d, r) = try? await session.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200,
              let s = (try? JSONDecoder().decode(Reply.self, from: d))?.items?.first?.statistics,
              let views = s.viewCount.flatMap(Double.init) else { return nil }
        return (s.hiddenSubscriberCount == true ? nil : s.subscriberCount.flatMap(Double.init), views)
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
                if family == .systemSmall { SmallCount(m: m) } else { LongCount(m: m) }
            } else {
                Text(entry.message).font(.system(size: 15, weight: .medium)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .containerBackground(for: .widget) { Backdrop(image: entry.model?.background) }
        .widgetURL(entry.model.flatMap { URL(string: "subcount://channel/\($0.channel.id)") })
    }
}

@main
struct SubCountWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "SubCountWidget", intent: PickChannel.self, provider: Provider()) { WidgetBody(entry: $0) }
            .configurationDisplayName("Subscribers")
            .description("Subscriber count for one of your channels.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
