import SwiftUI

/// The goal bar in the style chosen for the live screen: "bar", "thick" or "dots". "ring" is GoalRing.
struct GoalBar: View {
    let style: String
    let part: Double
    let color: AnyShapeStyle
    let height: CGFloat   // of the thin bar

    private var dots: Bool { style == "dots" }
    private var tall: CGFloat { style == "thick" ? height * 2.4 : dots ? height * 2 : height }

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(.white.opacity(0.25))
            GeometryReader { g in
                let w = g.size.width * min(1, max(0, part))
                if dots { Rectangle().fill(color).frame(width: w) } else { Capsule().fill(color).frame(width: max(w, tall)) }
            }
        }
        .frame(height: tall)
        .mask {
            if dots {
                HStack(spacing: 0) { ForEach(0..<10, id: \.self) { _ in Circle().frame(maxWidth: .infinity) } }
            } else {
                Capsule()
            }
        }
    }
}

/// The goal as a ring around the profile picture.
struct GoalRing<Picture: View>: View {
    let part: Double
    let color: AnyShapeStyle
    let size: CGFloat     // with the ring
    let line: CGFloat
    @ViewBuilder let picture: (CGFloat) -> Picture

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.25), lineWidth: line).padding(line / 2)
            Circle().trim(from: 0, to: min(1, max(0, part))).stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(line / 2)
            picture((size - line * 3.4).rounded())
        }
        .frame(width: size, height: size)
    }
}
