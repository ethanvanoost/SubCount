import SwiftUI
import UIKit

struct ShareAsk: Decodable {
    let c: Channel
    let m: String
    let f: String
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
        let r = ImageRenderer(content: ShareCard(ask: ask, model: model))
        r.scale = 3
        return r.uiImage
    }
}
