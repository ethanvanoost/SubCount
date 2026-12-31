import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct IslandWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CountActivity.self) { a in
            HStack(spacing: 14) {
                Avatar(image: Island.image(), size: 56)
                VStack(alignment: .leading, spacing: 0) {
                    Text(a.attributes.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    count(a.state, 32)
                    note(a.state)
                }
                Spacer(minLength: 0)
                refresh
            }
            .foregroundStyle(.white)
            .padding(16)
            .activityBackgroundTint(.black.opacity(0.55))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(link(a.attributes.id))
        } dynamicIsland: { a in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Avatar(image: Island.image(), size: 48).padding(.leading, 4) }
                DynamicIslandExpandedRegion(.trailing) { refresh.padding(.trailing, 4) }
                DynamicIslandExpandedRegion(.center) {
                    Text(a.attributes.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 0) {
                        count(a.state, 40)
                        note(a.state)
                    }
                }
            } compactLeading: {
                Avatar(image: Island.image(), size: 24)
            } compactTrailing: {
                Text(formatCount(a.state.subs, "short")).font(.system(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(color(a.state))
            } minimal: {
                Avatar(image: Island.image(), size: 24)
            }
            .widgetURL(link(a.attributes.id))
        }
    }

    private func color(_ s: CountActivity.ContentState) -> Color { UIColor(hex: s.color).map(Color.init(uiColor:)) ?? .white }

    private func count(_ s: CountActivity.ContentState, _ size: CGFloat) -> some View {
        Text(formatCount(s.subs, s.fmt)).font(.system(size: size, weight: .bold, design: .rounded)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(color(s)).contentTransition(.numericText())
    }

    private func note(_ s: CountActivity.ContentState) -> some View {
        (Text(s.label + " · ") + Text(s.time, style: .time)).font(.system(size: 13, weight: .medium)).opacity(0.75)
    }

    private var refresh: some View {
        Button(intent: RefreshIsland()) {
            Image(systemName: "arrow.clockwise").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
                .background(Circle().fill(.white.opacity(0.18)))
        }
        .buttonStyle(.plain)
    }

    private func link(_ id: String) -> URL? { URL(string: "subcount://channel/\(id)") }
}
