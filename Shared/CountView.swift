import SwiftUI
import UIKit
import CoreImage
#if WIDGET
import WidgetKit
#endif

struct CountModel {
    var channel: Channel
    var fmt: String
    var avatar: UIImage?
    var background: UIImage?
}

struct SmallCount: View {
    let m: CountModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Avatar(image: m.avatar, size: 56)
            Spacer(minLength: 6)
            Text(formatCount(m.channel.subs, m.fmt))
                .font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.45)
            Text("subscribers").font(.system(size: 13, weight: .medium)).opacity(0.8)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct LongCount: View {
    let m: CountModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Avatar(image: m.avatar, size: 52)
                Text(m.channel.name).font(.system(size: 19, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            HStack(alignment: .bottom, spacing: 16) {
                stat(formatCount(m.channel.subs, m.fmt), "subscribers")
                stat(formatCount(m.channel.views, m.fmt), "views")
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
    private func stat(_ n: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(n).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(label).font(.system(size: 13, weight: .medium)).opacity(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Two channels next to each other, with the gap underneath.
struct VersusCount: View {
    let a: CountModel
    let b: CountModel
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) { side(a); side(b) }
            Text(gap).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 12).padding(.vertical, 4)
                .background(Capsule().fill(.black.opacity(0.3)))
        }
        .padding(.vertical, 12)
        .foregroundStyle(.white)
    }
    private func side(_ m: CountModel) -> some View {
        VStack(spacing: 2) {
            Avatar(image: m.avatar, size: 40)
            Text(m.channel.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
            Text(formatCount(m.channel.subs, m.fmt))
                .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
    }
    private var gap: String {
        guard let x = a.channel.subs, let y = b.channel.subs else { return "One channel hides its count" }
        if x == y { return "Tied" }
        // YouTube rounds counts from 1000 up, so the gap is rounded too.
        return (max(x, y) >= 1000 ? "About " : "") + formatCount(abs(x - y), a.fmt) + " apart"
    }
}

/// Lock Screen, round. Too small for a full number, so it is always compact.
struct LockCircle: View {
    let m: CountModel
    var body: some View {
        VStack(spacing: 0) {
            Text(formatCount(m.channel.subs, "short"))
                .font(.system(size: 18, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.5)
            Text("subs").font(.system(size: 11, weight: .medium))
        }
        .padding(5)
    }
}

/// Lock Screen, wide.
struct LockLong: View {
    let m: CountModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(m.channel.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Text(formatCount(m.channel.subs, m.fmt))
                .font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            Text("subscribers").font(.system(size: 12, weight: .medium)).opacity(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Avatar: View {
    let image: UIImage?
    let size: CGFloat
    var body: some View {
        Group {
            if let image { picture(image) } else { Circle().fill(.white.opacity(0.2)) }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
    @ViewBuilder private func picture(_ i: UIImage) -> some View {
        #if WIDGET
        if #available(iOS 18.0, *) {
            Image(uiImage: i).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
        } else {
            Image(uiImage: i).resizable().scaledToFill()
        }
        #else
        Image(uiImage: i).resizable().scaledToFill()
        #endif
    }
}

struct Backdrop: View {
    let image: UIImage?
    var body: some View {
        ZStack {
            Color(red: 0.1, green: 0.1, blue: 0.12)
            if let image {
                // An overlay keeps the filled image from changing the layout size.
                Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
            }
        }
    }
}

enum Blur {
    /// The profile picture, blurred and darkened like the app's live view.
    static func backdrop(_ image: UIImage) -> UIImage? {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        let side = CGSize(width: 200, height: 200)
        let small = UIGraphicsImageRenderer(size: side, format: f).image { _ in image.draw(in: CGRect(origin: .zero, size: side)) }
        guard let input = CIImage(image: small) else { return nil }
        let out = input.clampedToExtent()
            .applyingGaussianBlur(sigma: 26)
            .applyingFilter("CIColorControls", parameters: ["inputSaturation": 1.6])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0.58, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0.58, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0.58, w: 0)])
            .cropped(to: input.extent)
        guard let cg = CIContext().createCGImage(out, from: input.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
