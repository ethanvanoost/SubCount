import AppIntents
import Foundation

// Compiled into both the app and the widget, so iOS can find the channel list in either one.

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
}

struct PickChannel: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a channel"
    static let description = IntentDescription("Pick a saved channel, or paste a widget code from SubCount.")
    @Parameter(title: "Channel") var channel: ChannelEntity?
    @Parameter(title: "Widget code") var code: String?
}

/// "SC1." plus base64 JSON, copied from a channel's page in the app.
/// Lets the widget work when the sideloading tool blocks shared data.
struct WidgetCode: Decodable {
    let id: String
    let key: String
    let fmt: String

    init?(_ text: String?) {
        guard let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), t.hasPrefix("SC1."),
              let d = Data(base64Encoded: String(t.dropFirst(4))),
              let c = try? JSONDecoder().decode(WidgetCode.self, from: d) else { return nil }
        self = c
    }
}
