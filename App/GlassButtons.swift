import UIKit

/// Apple's Liquid Glass buttons, drawn over the web page in the places it reports.
@MainActor final class GlassButtons {
    struct Item: Decodable, Equatable {
        let id: Int
        let x, y, w, h: Double
        let s: String      // SF Symbol name
        let t: String      // title
        let a: String      // accessibility label
        let main: Bool

        var frame: CGRect { CGRect(x: x, y: y, width: w, height: h) }
    }

    static var available: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    private weak var host: UIView?
    private let tap: (Int) -> Void
    private var shown: [Int: (item: Item, button: UIButton)] = [:]

    init(host: UIView, tap: @escaping (Int) -> Void) {
        self.host = host
        self.tap = tap
    }

    func show(_ json: String) {
        guard #available(iOS 26.0, *), let host, let items = try? JSONDecoder().decode([Item].self, from: Data(json.utf8)) else { return }
        for (id, old) in shown where !items.contains(where: { $0.id == id }) {
            shown[id] = nil
            old.button.isUserInteractionEnabled = false
            UIView.animate(withDuration: 0.2) { old.button.alpha = 0 } completion: { _ in old.button.removeFromSuperview() }
        }
        for item in items {
            if let old = shown[item.id] {
                if old.item.t != item.t || old.item.s != item.s { old.button.configuration = Self.style(item) }
                old.button.frame = item.frame
                shown[item.id] = (item, old.button)
                continue
            }
            let id = item.id
            let b = UIButton(configuration: Self.style(item), primaryAction: UIAction { [weak self] _ in self?.tap(id) })
            b.overrideUserInterfaceStyle = .dark
            b.accessibilityLabel = item.a.isEmpty ? item.t : item.a
            b.frame = item.frame
            b.alpha = 0
            host.addSubview(b)
            shown[id] = (item, b)
            UIView.animate(withDuration: 0.2) { b.alpha = 1 }
        }
    }

    @available(iOS 26.0, *) private static func style(_ i: Item) -> UIButton.Configuration {
        var c = i.main ? UIButton.Configuration.prominentGlass() : UIButton.Configuration.glass()
        c.cornerStyle = .capsule
        c.contentInsets = .zero
        c.baseForegroundColor = i.main ? .black : .white
        if i.main { c.baseBackgroundColor = .white }
        if !i.s.isEmpty {
            c.image = UIImage(systemName: i.s, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold))
        }
        if !i.t.isEmpty {
            c.attributedTitle = AttributedString(i.t, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 17, weight: .semibold)]))
            c.imagePadding = 8
            c.titleLineBreakMode = .byClipping
        }
        return c
    }
}
