import UIKit
import UniformTypeIdentifiers

/// "SubCount" in the share menu. It passes a YouTube link on to the app.
final class ShareController: UIViewController {
    private let label = UILabel()
    private var started = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        label.font = .preferredFont(forTextStyle: .headline)
        label.textAlignment = .center
        label.numberOfLines = 0
        let done = UIButton(configuration: .filled(), primaryAction: UIAction(title: "OK") { [weak self] _ in self?.finish() })
        let all = UIStackView(arrangedSubviews: [label, done])
        all.axis = .vertical
        all.spacing = 20
        all.alignment = .center
        all.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(all)
        NSLayoutConstraint.activate([
            all.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            all.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            all.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true
        _ = Store.read()   // sets the language
        Task {
            guard let link = await findLink() else {
                label.text = Lang.dutch ? "Dit is geen link van YouTube." : "This isn’t a YouTube link."
                return
            }
            Store.write(Data(link.utf8), "shared")
            var u = URLComponents(string: "subcount://find")
            u?.queryItems = [URLQueryItem(name: "u", value: link)]
            label.text = Lang.dutch ? "Klaar. Open SubCount om het te bekijken." : "Done. Open SubCount to see it."
            if let url = u?.url { openApp(url) }
        }
    }

    private func finish() { extensionContext?.completeRequest(returningItems: nil) }

    private func findLink() async -> String? {
        let items = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        for i in items {
            for type in [UTType.url.identifier, UTType.plainText.identifier] where i.hasItemConformingToTypeIdentifier(type) {
                let v = try? await i.loadItem(forTypeIdentifier: type)
                let text = (v as? URL)?.absoluteString ?? v as? String ?? (v as? Data).flatMap { String(data: $0, encoding: .utf8) } ?? ""
                if let r = text.range(of: "(https?://)?([a-z]+\\.)?(youtube\\.com|youtu\\.be)/\\S+", options: [.regularExpression, .caseInsensitive]) { return String(text[r]) }
            }
        }
        return nil
    }

    /// Share menus have no official way to open their app, so this asks the app object behind the screen.
    /// When iOS says no, the text stays and the app finds the link itself later.
    private func openApp(_ url: URL) {
        typealias Open = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, @escaping @convention(block) (Bool) -> Void) -> Void
        let name = NSSelectorFromString("openURL:options:completionHandler:")
        var r: UIResponder? = self
        while let now = r {
            if now is UIApplication, now.responds(to: name), let code = now.method(for: name) {
                unsafeBitCast(code, to: Open.self)(now, name, url as NSURL, [:]) { ok in
                    DispatchQueue.main.async { if ok { self.finish() } }
                }
                return
            }
            r = now.next
        }
    }
}
