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
    func suggestedEntities() async throws -> [ChannelEntity] {
        // An empty list just closes the menu, so say what to do instead.
        all.isEmpty ? [ChannelEntity(id: "none", name: "Open SubCount and add a channel first")] : all
    }
}

struct PickChannel: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a channel"
    static let description = IntentDescription("Pick one of your saved channels.")
    @Parameter(title: "Channel") var channel: ChannelEntity?
}

struct PickTwo: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose two channels"
    static let description = IntentDescription("Pick two of your saved channels.")
    @Parameter(title: "First channel") var first: ChannelEntity?
    @Parameter(title: "Second channel") var second: ChannelEntity?
}
