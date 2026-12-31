import WidgetKit
import SwiftUI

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
        guard let state = Store.read() else { return note(Lang.t("Open SubCount once to connect this widget")) }
        // A removed channel, or none chosen yet, falls back to the first one.
        guard let saved = state.mine.first(where: { $0.id == config.channel?.id }) ?? state.mine.first else {
            return note(Lang.t("Add a channel in SubCount"))
        }
        let live = await YouTube.channel(saved.id, key: state.key)
        if let live { Store.log(live) }
        let c = live ?? saved
        let avatar = await YouTube.picture(c.pic)
        return CountEntry(date: Date(), model: CountModel(channel: c, fmt: state.fmt, avatar: avatar, background: avatar.flatMap(Blur.backdrop)))
    }

    private func note(_ s: String) -> CountEntry { CountEntry(date: Date(), message: s) }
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
                case .accessoryInline: Text(formatCount(m.channel.subs, m.fmt) + " " + Lang.t("subscribers"))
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

struct SubCountWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "SubCountWidget", intent: PickChannel.self, provider: Provider()) { WidgetBody(entry: $0) }
            .configurationDisplayName("Subscribers")
            .description("Subscriber count for one of your channels.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: Versus widget

struct VersusEntry: TimelineEntry {
    let date: Date
    var a: CountModel?
    var b: CountModel?
    var message = ""
}

struct VersusProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> VersusEntry { sample }

    func snapshot(for config: PickTwo, in context: Context) async -> VersusEntry {
        let e = await entry(config)
        return e.a == nil && context.isPreview ? sample : e
    }

    func timeline(for config: PickTwo, in context: Context) async -> Timeline<VersusEntry> {
        Timeline(entries: [await entry(config)], policy: .after(Date().addingTimeInterval(15 * 60)))
    }

    private var sample: VersusEntry {
        func m(_ n: String, _ s: Double) -> CountModel { CountModel(channel: Channel(id: "", name: n, pic: "", subs: s, views: 0), fmt: "exact") }
        return VersusEntry(date: Date(), a: m("You", 2010), b: m("Your friend", 1890))
    }

    private func entry(_ config: PickTwo) async -> VersusEntry {
        guard let state = Store.read() else { return VersusEntry(date: Date(), message: Lang.t("Open SubCount once to connect this widget")) }
        let first = state.mine.first { $0.id == config.first?.id } ?? state.mine.first { $0.id != config.second?.id }
        let second = state.mine.first { $0.id == config.second?.id && $0.id != first?.id } ?? state.mine.first { $0.id != first?.id }
        guard let first, let second else { return VersusEntry(date: Date(), message: Lang.t("Add two channels in SubCount")) }
        let live = await YouTube.channels([first.id, second.id], key: state.key)
        live.forEach(Store.log)
        return VersusEntry(date: Date(),
                           a: await model(live.first { $0.id == first.id } ?? first, state.fmt),
                           b: await model(live.first { $0.id == second.id } ?? second, state.fmt))
    }

    private func model(_ c: Channel, _ fmt: String) async -> CountModel {
        let avatar = await YouTube.picture(c.pic)
        return CountModel(channel: c, fmt: fmt, avatar: avatar, background: avatar.flatMap(Blur.backdrop))
    }
}

struct VersusWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "VersusWidget", intent: PickTwo.self, provider: VersusProvider()) { e in
            Group {
                if let a = e.a, let b = e.b {
                    VersusCount(a: a, b: b)
                        .widgetURL(URL(string: "subcount://versus/\(a.channel.id)/\(b.channel.id)"))
                } else {
                    Text(e.message).font(.system(size: 15, weight: .medium)).foregroundStyle(.white)
                }
            }
            .containerBackground(for: .widget) {
                HStack(spacing: 0) {
                    Backdrop(image: e.a?.background)
                    Backdrop(image: e.b?.background)
                }
            }
        }
        .configurationDisplayName("Versus")
        .description("Two channels and the gap between them.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

// MARK: Grid widget

struct GridEntry: TimelineEntry {
    let date: Date
    var models: [CountModel] = []
    var message = ""
}

struct GridProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> GridEntry { sample }

    func snapshot(for config: PickFour, in context: Context) async -> GridEntry {
        let e = await entry(config)
        return e.models.isEmpty && context.isPreview ? sample : e
    }

    func timeline(for config: PickFour, in context: Context) async -> Timeline<GridEntry> {
        Timeline(entries: [await entry(config)], policy: .after(Date().addingTimeInterval(15 * 60)))
    }

    private var sample: GridEntry {
        let subs: [Double] = [2010, 1890, 15_600, 432_000]
        return GridEntry(date: Date(), models: subs.enumerated().map { i, n in
            CountModel(channel: Channel(id: "\(i)", name: "Channel \(i + 1)", pic: "", subs: n, views: 0), fmt: "exact")
        })
    }

    private func entry(_ config: PickFour) async -> GridEntry {
        guard let state = Store.read() else { return GridEntry(date: Date(), message: Lang.t("Open SubCount once to connect this widget")) }
        var picked: [Channel] = []
        for e in [config.first, config.second, config.third, config.fourth] {
            if let c = state.mine.first(where: { $0.id == e?.id }), !picked.contains(where: { $0.id == c.id }) { picked.append(c) }
        }
        if picked.isEmpty { picked = Array(state.mine.prefix(4)) }
        guard !picked.isEmpty else { return GridEntry(date: Date(), message: Lang.t("Add a channel in SubCount")) }
        let live = await YouTube.channels(picked.map(\.id), key: state.key)
        live.forEach(Store.log)
        var models: [CountModel] = []
        for old in picked {
            let c = live.first(where: { $0.id == old.id }) ?? old
            let avatar = await YouTube.picture(c.pic)
            models.append(CountModel(channel: c, fmt: state.fmt, avatar: avatar, background: avatar.flatMap(Blur.backdrop)))
        }
        return GridEntry(date: Date(), models: models)
    }
}

struct GridBody: View {
    @Environment(\.widgetFamily) private var family
    let entry: GridEntry
    var body: some View {
        let tall = family == .systemLarge
        Group {
            if entry.models.isEmpty {
                Text(entry.message).font(.system(size: 15, weight: .medium)).foregroundStyle(.white).padding()
            } else {
                GridCount(models: entry.models, tall: tall)
            }
        }
        .containerBackground(for: .widget) {
            let rows = GridCount.rows(entry.models, tall: tall)
            VStack(spacing: 0) {
                if rows.isEmpty { Backdrop(image: nil) }
                ForEach(rows.indices, id: \.self) { y in
                    HStack(spacing: 0) {
                        ForEach(rows[y].indices, id: \.self) { x in Backdrop(image: rows[y][x].background) }
                    }
                }
            }
        }
        .widgetURL(link)
    }
    private var link: URL? {
        let ids = entry.models.map(\.channel.id)
        if ids.count == 1 { return URL(string: "subcount://channel/\(ids[0])") }
        return URL(string: "subcount://grid/" + ids.joined(separator: "/"))
    }
}

struct GridWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "GridWidget", intent: PickFour.self, provider: GridProvider()) { GridBody(entry: $0) }
            .configurationDisplayName("Grid")
            .description("Up to four channels at once.")
            .supportedFamilies([.systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}

// MARK: Control Center button

@available(iOS 18.0, *)
struct LiveControlProvider: AppIntentControlValueProvider {
    struct Value {
        var id: String
        var name: String
    }
    func previewValue(configuration: PickForControl) -> Value { Value(id: "", name: configuration.channel?.name ?? "SubCount") }
    func currentValue(configuration: PickForControl) async throws -> Value {
        let c = configuration.channel
        let first = Store.read()?.mine.first
        return Value(id: c?.id ?? first?.id ?? "", name: c?.name ?? first?.name ?? "SubCount")
    }
}

@available(iOS 18.0, *)
struct LiveControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "LiveControl", provider: LiveControlProvider()) { value in
            ControlWidgetButton(action: OpenLive(id: value.id)) {
                Label(value.name, systemImage: "person.2.fill")
            }
        }
        .displayName("Live count")
        .description("Opens a channel's live count.")
    }
}

@main
struct SubCountWidgets: WidgetBundle {
    var body: some Widget {
        SubCountWidget()
        VersusWidget()
        GridWidget()
        if #available(iOS 18.0, *) { LiveControl() }
    }
}
