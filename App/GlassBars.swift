import UIKit

/// Apple's own navigation bar and toolbar, laid over the web page.
/// The page only says which buttons belong on the screen, never where, so scrolling can't move them.
@MainActor final class GlassBars {
    struct Item: Decodable, Equatable {
        let id: Int
        let s: String      // SF Symbol name
        let t: String      // title
        let a: String      // accessibility label
        let main: Bool
    }
    struct Page: Decodable, Equatable {
        var l: [Item] = []
        var r: [Item] = []
        var b: [Item] = []
        var lt = false     // light mode
        var acc = ""       // accent color, empty for black or white
        var ink = ""       // text on the accent color
        var side = false   // iPhone on its side: the lower buttons move to the right
    }

    static var available: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    private let top = UINavigationBar()
    private let bottom = UIToolbar()
    private let page = UINavigationItem()
    private let tap: (Int) -> Void
    private var shown = Page()
    private var made: [Int: (item: Item, button: UIBarButtonItem)] = [:]

    init(host: UIView, tap: @escaping (Int) -> Void) {
        self.tap = tap
        guard Self.available else { return }
        let clear = UINavigationBarAppearance()
        clear.configureWithTransparentBackground()
        top.standardAppearance = clear
        top.compactAppearance = clear
        top.scrollEdgeAppearance = clear
        let flat = UIToolbarAppearance()
        flat.configureWithTransparentBackground()
        bottom.standardAppearance = flat
        bottom.compactAppearance = flat
        bottom.scrollEdgeAppearance = flat
        top.setItems([page], animated: false)
        for bar in [top, bottom] as [UIView] {
            bar.overrideUserInterfaceStyle = .dark
            bar.tintColor = .label
            bar.isUserInteractionEnabled = false
            host.addSubview(bar)
        }
    }

    func layout(in host: UIView) {
        let i = host.safeAreaInsets, w = host.bounds.width - i.left - i.right
        top.frame = CGRect(x: i.left, y: max(i.top, 14) + 8, width: w, height: 46)
        bottom.frame = CGRect(x: i.left, y: host.bounds.height - max(i.bottom, 16) - 50, width: w, height: 50)
    }

    func show(_ json: String) {
        guard #available(iOS 26.0, *), let p = try? JSONDecoder().decode(Page.self, from: Data(json.utf8)), p != shown else { return }
        if p.lt != shown.lt || p.acc != shown.acc {
            for bar in [top, bottom] as [UIView] { bar.overrideUserInterfaceStyle = p.lt ? .light : .dark }
            for (_, m) in made where m.item.main { paint(m.button, p) }
        }
        if p.l != shown.l { page.setLeftBarButtonItems(p.l.map { button($0, p) }, animated: true) }
        // Bars list their right side from the edge inwards.
        if p.r != shown.r { page.setRightBarButtonItems(p.r.reversed().map { button($0, p) }, animated: true) }
        if p.b != shown.b || p.side != shown.side {
            var row: [UIBarButtonItem] = p.b.isEmpty ? [] : [.flexibleSpace()]
            for (n, i) in p.b.enumerated() {
                if n > 0 { row.append(.fixedSpace(10)) }
                row.append(button(i, p))
            }
            if !p.b.isEmpty && !p.side { row.append(.flexibleSpace()) }
            bottom.setItems(row, animated: true)
        }
        // An empty bar lets touches through to the page.
        top.isUserInteractionEnabled = !(p.l.isEmpty && p.r.isEmpty)
        bottom.isUserInteractionEnabled = !p.b.isEmpty
        shown = p
    }

    private func paint(_ b: UIBarButtonItem, _ p: Page) {
        b.tintColor = UIColor(hex: p.acc) ?? (p.lt ? .black : .white)
        let ink: UIColor = p.ink == "#fff" ? .white : .black
        for s in [UIControl.State.normal, .highlighted] { b.setTitleTextAttributes([.foregroundColor: ink], for: s) }
    }

    @available(iOS 26.0, *) private func button(_ i: Item, _ p: Page) -> UIBarButtonItem {
        if let old = made[i.id], old.item == i { return old.button }
        let id = i.id
        let act = UIAction { [weak self] _ in self?.tap(id) }
        // A bar button shows its symbol or its title, not both.
        let b = i.t.isEmpty
            ? UIBarButtonItem(image: UIImage(systemName: i.s), primaryAction: act)
            : UIBarButtonItem(title: i.t, primaryAction: act)
        b.accessibilityLabel = i.a.isEmpty ? i.t : i.a
        if i.main {
            b.style = .prominent
            paint(b, p)
        }
        made[i.id] = (i, b)
        return b
    }
}

private extension UIBarButtonItem {
    convenience init(image: UIImage?, primaryAction: UIAction) {
        self.init(primaryAction: primaryAction)
        self.image = image
    }
    convenience init(title: String, primaryAction: UIAction) {
        self.init(primaryAction: primaryAction)
        self.title = title
    }
}
