import SwiftUI
import UIKit

/// What a TV shows, connected with AirPlay or a cable. The iPhone keeps the app itself.
@MainActor final class TVModel: ObservableObject {
    static let shared = TVModel()
    struct Ask: Decodable, Equatable {
        var c: Channel
        let m: String
        let f: String
        let both: Bool
        let goal: Double?
        var bar: String?
        var col: String?
        var text: Bool?
    }
    @Published private(set) var ask: Ask?
    @Published private(set) var model: CountModel?
    var connected = false {
        didSet { if connected { load() } }
    }

    func show(_ json: String) {
        guard let a = try? JSONDecoder().decode(Ask.self, from: Data(json.utf8)), a != ask else { return }
        withAnimation(.snappy(duration: 0.8)) { ask = a }
        load()
    }

    /// New numbers, also when the iPhone is on another screen.
    func update(_ s: AppState) {
        guard var a = ask, let c = s.mine.first(where: { $0.id == a.c.id }), c != a.c else { return }
        a.c = c
        withAnimation(.snappy(duration: 0.8)) { ask = a }
    }

    func reload() { load() }

    private func load() {
        guard connected, let a = ask else { return }
        Task {
            let s = Refresh.saved ?? AppState(key: "", fmt: a.f, mine: [])
            let m = await CountModel.load(a.c, s)
            if ask?.c.id == a.c.id { model = m }
        }
    }
}

struct TVView: View {
    @ObservedObject var tv = TVModel.shared
    var body: some View {
        GeometryReader { g in
            let u = min(g.size.height, g.size.width * 0.5625) / 100
            ZStack {
                Backdrop(image: tv.model?.background)
                if let a = tv.ask, let m = tv.model { count(a, m, u) } else {
                    Text(Lang.t("Open a live count on your iPhone")).font(.system(size: 5 * u, weight: .semibold))
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .foregroundStyle(.white)
        .ignoresSafeArea()
    }

    private func count(_ a: TVModel.Ask, _ m: CountModel, _ u: CGFloat) -> some View {
        let subs = a.m == "subs", main = subs ? a.c.subs : a.c.views, other = subs ? a.c.views : a.c.subs
        return VStack(spacing: 0) {
            HStack(spacing: 2.4 * u) {
                if a.bar == "ring", let goal = a.goal, goal > 0, let main {
                    GoalRing(part: main / goal, color: countStyle(a.col), size: 19 * u, line: 1.3 * u) { Avatar(image: m.avatar, size: $0) }
                } else {
                    Avatar(image: m.avatar, size: 13 * u)
                }
                Text(a.c.name).font(.system(size: 6 * u, weight: .semibold)).lineLimit(1)
            }
            Text(formatCount(main, a.f)).font(m.numberFont(34 * u)).foregroundStyle(m.numberColor).shadow(color: m.glow, radius: 2 * u)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.2).contentTransition(.numericText(value: main ?? 0))
            Text(Lang.t(subs ? "subscribers" : "views")).font(.system(size: 4.6 * u, weight: .medium)).opacity(0.85)
            if a.both {
                Text(formatCount(other, a.f) + " " + Lang.t(subs ? "views" : "subscribers")).font(.system(size: 5 * u, weight: .semibold)).monospacedDigit().padding(.top, 2.5 * u)
            }
            if let goal = a.goal, goal > 0, let main {
                VStack(spacing: 1.4 * u) {
                    if a.bar != "ring" { GoalBar(style: a.bar ?? "bar", part: main / goal, color: countStyle(a.col), height: 2.4 * u).frame(width: 90 * u) }
                    if a.text != false { HStack {
                        Text(main >= goal ? Lang.t("Goal reached!") : formatCount(goal - main, a.f) + Lang.t(" to go"))
                        Spacer()
                        Text(Lang.t("Goal ") + formatCount(goal, a.f))
                    }
                    .font(.system(size: 3.2 * u, weight: .medium)).monospacedDigit().frame(width: 90 * u) }
                }
                .padding(.top, 5 * u)
            }
        }
        .padding(.horizontal, 5 * u)
    }
}

final class TVSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: scene)
        w.rootViewController = UIHostingController(rootView: TVView())
        w.isHidden = false
        window = w
        TVModel.shared.connected = true
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        window = nil
        TVModel.shared.connected = false
    }
}
