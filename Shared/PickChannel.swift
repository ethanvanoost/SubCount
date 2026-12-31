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

struct ChannelQuery: EntityStringQuery {
    private var all: [ChannelEntity] { (Store.read()?.mine ?? []).map { ChannelEntity(id: $0.id, name: $0.name) } }
    func entities(for ids: [String]) async throws -> [ChannelEntity] { all.filter { ids.contains($0.id) } }
    /// Finds a saved channel by a spoken or typed name: "ethan van oost" matches "Ethan van Oost".
    func entities(matching text: String) async throws -> [ChannelEntity] {
        func plain(_ s: String) -> String {
            s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter { $0.isLetter || $0.isNumber }
        }
        let wanted = plain(text)
        guard !wanted.isEmpty else { return all }
        return all.filter { plain($0.name).contains(wanted) || wanted.contains(plain($0.name)) && !plain($0.name).isEmpty }
    }
    func suggestedEntities() async throws -> [ChannelEntity] {
        // An empty list just closes the menu, so say what to do instead.
        all.isEmpty ? [ChannelEntity(id: "none", name: "Open SubCount and add a channel first")] : all
    }
}

/// What a widget counts.
enum WhatCount: String, AppEnum {
    case subs, views
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Count"
    static let caseDisplayRepresentations: [WhatCount: DisplayRepresentation] = [.subs: "Subscribers", .views: "Total views"]
}

struct PickChannel: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a channel"
    static let description = IntentDescription("Pick one of your saved channels.")
    @Parameter(title: "Channel") var channel: ChannelEntity?
    @Parameter(title: "Show", default: .subs) var show: WhatCount
}

struct PickTwo: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose two channels"
    static let description = IntentDescription("Pick two of your saved channels.")
    @Parameter(title: "First channel") var first: ChannelEntity?
    @Parameter(title: "Second channel") var second: ChannelEntity?
    @Parameter(title: "Show", default: .subs) var show: WhatCount
}

struct PickFour: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose your channels"
    static let description = IntentDescription("Pick up to four of your saved channels.")
    @Parameter(title: "First channel") var first: ChannelEntity?
    @Parameter(title: "Second channel") var second: ChannelEntity?
    @Parameter(title: "Third channel") var third: ChannelEntity?
    @Parameter(title: "Fourth channel") var fourth: ChannelEntity?
    @Parameter(title: "Show", default: .subs) var show: WhatCount
}

@available(iOS 18.0, *)
struct PickForControl: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a channel"
    static let description = IntentDescription("Pick one of your saved channels.")
    @Parameter(title: "Channel") var channel: ChannelEntity?
}

/// What the Control Center button does. It runs inside the app, which picks the request up.
struct OpenLive: AppIntent {
    static let title: LocalizedStringResource = "Open live count"
    static let openAppWhenRun = true
    static let isDiscoverable = false
    @Parameter(title: "Channel") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor func perform() async throws -> some IntentResult {
        LiveRequest.id = id
        NotificationCenter.default.post(name: LiveRequest.name, object: nil)
        return .result()
    }
}

enum LiveRequest {
    static var id: String?
    static let name = Notification.Name("SubCountOpenLive")
}
