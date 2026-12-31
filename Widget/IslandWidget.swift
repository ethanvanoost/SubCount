import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// iOS shows a gray shape instead of a picture that is larger than its place, so this one is cut to size.
struct IslandPicture: View {
    let data: Data
    let size: CGFloat
    var body: some View {
        if let i = picture {
            Image(uiImage: i).resizable().frame(width: size, height: size).clipShape(Circle())
        } else {
            Image(systemName: "person.crop.circle.fill").resizable().frame(width: size, height: size).foregroundStyle(.white.opacity(0.7))
        }
    }
    private var picture: UIImage? {
        // The shared copy is sharper. The one inside the activity always arrives.
        guard let from = (size > 30 ? Island.image() : nil) ?? UIImage(data: data) else { return nil }
        let f = UIGraphicsImageRendererFormat()
        f.scale = 2
        let box = CGSize(width: size, height: size)
        return UIGraphicsImageRenderer(size: box, format: f).image { _ in from.draw(in: CGRect(origin: .zero, size: box)) }
    }
}

struct IslandWidget: Widget {
    /// Reading the state once sets the language.
    init() { _ = Store.read() }

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CountActivity.self) { a in
            HStack(spacing: 14) {
                IslandPicture(data: a.attributes.pic, size: 56)
                VStack(alignment: .leading, spacing: 0) {
                    Text(a.attributes.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    count(a.state, 32)
                    note(a.state)
                    goal(a.state).padding(.top, 6)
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
                DynamicIslandExpandedRegion(.leading) { IslandPicture(data: a.attributes.pic, size: 48).padding(.leading, 4) }
                DynamicIslandExpandedRegion(.trailing) { refresh.padding(.trailing, 4) }
                DynamicIslandExpandedRegion(.center) {
                    Text(a.attributes.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 0) {
                        count(a.state, 40)
                        note(a.state)
                        goal(a.state).padding(.top, 8)
                    }
                }
            } compactLeading: {
                IslandPicture(data: a.attributes.pic, size: 24)
            } compactTrailing: {
                Text(formatCount(a.state.subs, "short")).font(.system(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(color(a.state))
            } minimal: {
                IslandPicture(data: a.attributes.pic, size: 24)
            }
            .widgetURL(link(a.attributes.id))
        }
    }

    private func color(_ s: CountActivity.ContentState) -> AnyShapeStyle { countStyle(s.color) }

    private func count(_ s: CountActivity.ContentState, _ size: CGFloat) -> some View {
        Text(formatCount(s.subs, s.fmt)).font(.system(size: size, weight: .bold, design: .rounded)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(color(s)).contentTransition(.numericText())
    }

    private func note(_ s: CountActivity.ContentState) -> some View {
        (Text(s.label + " · ") + Text(s.time, style: .time)).font(.system(size: 13, weight: .medium)).opacity(0.75)
    }

    @ViewBuilder private func goal(_ s: CountActivity.ContentState) -> some View {
        if let goal = s.goal, goal > 0, let subs = s.subs {
            VStack(spacing: 4) {
                ProgressView(value: min(1, max(0, subs / goal))).tint(color(s))
                HStack {
                    Text(subs >= goal ? Lang.t("Goal reached!") : formatCount(goal - subs, s.fmt) + Lang.t(" to go"))
                    Spacer()
                    Text(Lang.t("Goal ") + formatCount(goal, s.fmt))
                }
                .font(.system(size: 12, weight: .medium)).monospacedDigit().opacity(0.8)
            }
        }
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
