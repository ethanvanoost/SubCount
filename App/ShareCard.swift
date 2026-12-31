import SwiftUI
import UIKit

struct ShareAsk: Decodable {
    let c: Channel
    let m: String
    let f: String
    var g: Double?   // a reached goal makes it a milestone card
}

/// The picture people post: 1080 by 1350 pixels.
struct ShareCard: View {
    let ask: ShareAsk
    let model: CountModel
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Avatar(image: model.avatar, size: 116)
            Text(ask.c.name).font(.system(size: 24, weight: .semibold)).lineLimit(2).multilineTextAlignment(.center).padding(.top, 16)
            Text(formatCount(ask.m == "subs" ? ask.c.subs : ask.c.views, ask.f))
                .font(model.numberFont(84)).foregroundStyle(model.numberColor).shadow(color: model.glow, radius: 12).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.3).padding(.top, 18)
            Text(Lang.t(ask.m == "subs" ? "subscribers" : "views")).font(.system(size: 22, weight: .medium)).opacity(0.85)
            Spacer()
            Text("SubCount").font(.system(size: 15, weight: .semibold)).opacity(0.7)
        }
        .foregroundStyle(.white)
        .padding(26)
        .frame(width: 360, height: 450)
        .background(Backdrop(image: model.background))
    }

    @MainActor static func image(_ ask: ShareAsk) async -> UIImage? {
        let state = Store.read() ?? AppState(key: "", fmt: ask.f, mine: [])
        let model = await CountModel.load(ask.c, state)
        if let goal = ask.g { return render(MilestoneCard(ask: ask, goal: goal, model: model)) }
        return render(ShareCard(ask: ask, model: model))
    }

    @MainActor private static func render(_ v: some View) -> UIImage? {
        let r = ImageRenderer(content: v)
        r.scale = 3
        return r.uiImage
    }
}

/// For a reached goal: the goal itself is the big number, with confetti around it.
struct MilestoneCard: View {
    let ask: ShareAsk
    let goal: Double
    let model: CountModel
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Text(Lang.t("Goal reached").uppercased()).font(.system(size: 17, weight: .bold, design: .rounded)).tracking(3)
                .padding(.horizontal, 18).padding(.vertical, 9).background(Capsule().fill(.white.opacity(0.2)))
            Text(formatCount(goal, ask.f)).font(model.numberFont(92)).foregroundStyle(model.numberColor).shadow(color: model.glow, radius: 12)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.3).padding(.top, 22)
            Text(Lang.t(ask.m == "subs" ? "subscribers" : "views")).font(.system(size: 23, weight: .semibold)).opacity(0.9)
            HStack(spacing: 12) {
                Avatar(image: model.avatar, size: 52)
                VStack(alignment: .leading, spacing: 1) {
                    Text(ask.c.name).font(.system(size: 19, weight: .semibold)).lineLimit(1)
                    Text(Date(), style: .date).font(.system(size: 14, weight: .medium)).opacity(0.75)
                }
            }
            .padding(.top, 34)
            Spacer()
            Text("SubCount").font(.system(size: 15, weight: .semibold)).opacity(0.7)
        }
        .foregroundStyle(.white)
        .padding(26)
        .frame(width: 360, height: 450)
        .background { confetti }
        .background(Backdrop(image: model.background))
        .environment(\.locale, Locale(identifier: Lang.dutch ? "nl" : "en"))
    }

    /// The same pieces every time. They stay out of the middle, where the text is.
    private var confetti: some View {
        Canvas { c, size in
            var seed: UInt64 = 7
            func next() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(seed >> 40) / CGFloat(1 << 24)
            }
            let colors: [Color] = [.white, .yellow, .cyan, .pink, .mint, .orange]
            for i in 0..<90 {
                let p = CGPoint(x: next() * size.width, y: next() * size.height)
                let turn = next() * .pi, long = 7 + next() * 8
                if abs(p.x - size.width / 2) < 150 && abs(p.y - size.height * 0.5) < 135 { continue }
                var piece = c
                piece.translateBy(x: p.x, y: p.y)
                piece.rotate(by: .radians(turn))
                piece.fill(Path(roundedRect: CGRect(x: -long / 2, y: -2.5, width: long, height: 5), cornerRadius: 1.5), with: .color(colors[i % colors.count]))
            }
        }
    }
}
