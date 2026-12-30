import UIKit
import WebKit
import WidgetKit
import SwiftUI

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { true }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: scene)
        let web = WebController()
        w.rootViewController = web
        #if DEBUG
        if CommandLine.arguments.contains("-widgets") { w.rootViewController = UIHostingController(rootView: WidgetGallery()) }
        #endif
        w.makeKeyAndVisible()
        window = w
        web.open(options.urlContexts.first?.url)
    }

    func scene(_ scene: UIScene, openURLContexts c: Set<UIOpenURLContext>) {
        (window?.rootViewController as? WebController)?.open(c.first?.url)
    }

    func sceneWillEnterForeground(_ scene: UIScene) { (window?.rootViewController as? WebController)?.mergeLog() }

    func sceneDidEnterBackground(_ scene: UIScene) { WidgetCenter.shared.reloadAllTimelines() }
}

final class WebController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate {
    private var web: WKWebView!
    private var clean = false
    private var loaded = false
    private var pending: String?
    private var shown: String?
    private var link: Bool?

    override func viewDidLoad() {
        super.viewDidLoad()
        let ink = UIColor(red: 0.031, green: 0.031, blue: 0.039, alpha: 1)
        view.backgroundColor = ink
        let c = WKWebViewConfiguration()
        let saved = UserDefaults.standard.string(forKey: "state")
        let start = ["__saved": saved,
                     "__hist": UserDefaults.standard.string(forKey: "hist"),
                     "__log": Store.data("log").flatMap { String(data: $0, encoding: .utf8) }]
        for (name, value) in start {
            guard let value, let js = quoted(value) else { continue }
            c.userContentController.addUserScript(WKUserScript(source: "window.\(name)=\(js);", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        if let saved { share(saved) }
        c.userContentController.add(self, name: "app")
        web = WKWebView(frame: view.bounds, configuration: c)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.isOpaque = false
        web.backgroundColor = ink
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.scrollView.isScrollEnabled = false
        web.navigationDelegate = self
        view.addSubview(web)
        load()
    }

    /// A safe JavaScript string literal.
    private func quoted(_ s: String) -> String? {
        (try? JSONEncoder().encode([s])).flatMap { String(data: $0, encoding: .utf8) }.map { "(\($0)[0])" }
    }

    /// Picks up what the widget recorded while the app was in the background.
    func mergeLog() {
        guard loaded, let s = Store.data("log").flatMap({ String(data: $0, encoding: .utf8) }), let js = quoted(s) else { return }
        web.evaluateJavaScript("mergeLog(JSON.parse(\(js)))")
    }

    private func load() {
        guard let u = Bundle.main.url(forResource: "index", withExtension: "html"), let html = try? String(contentsOf: u, encoding: .utf8) else { return }
        loaded = false
        // An https base URL gives the page a normal origin for calls to YouTube's API.
        web.loadHTMLString(html, baseURL: URL(string: "https://subcount.invalid/"))
    }

    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { load() }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        loaded = true
        if let link { web.evaluateJavaScript("setLinked(\(link))") }
        openPending()
    }

    /// subcount://channel/<id>, sent by a tapped widget.
    func open(_ url: URL?) {
        guard let url, url.scheme == "subcount", url.host == "channel" else { return }
        let id = url.lastPathComponent
        guard id.range(of: "^UC[A-Za-z0-9_-]{22}$", options: .regularExpression) != nil else { return }
        pending = id
        openPending()
    }
    private func openPending() {
        guard loaded, let id = pending else { return }
        pending = nil
        web.evaluateJavaScript("openFromWidget('\(id)')")
    }

    /// Hands the state to the widget and refreshes it when something it shows has changed.
    private func share(_ json: String) {
        let data = Data(json.utf8)
        guard let s = AppState.parse(data) else { return }
        let sign = "\(s.key)|\(s.fmt)|\(s.mine)"
        guard sign != shown else { return }
        shown = sign
        let linked = Store.write(data)
        if loaded { web.evaluateJavaScript("setLinked(\(linked))") } else { link = linked }
        WidgetCenter.shared.reloadAllTimelines()
    }

    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let b = m.body as? [String: Any], let a = b["a"] as? String, let v = b["v"] as? String else { return }
        switch a {
        case "save":
            UserDefaults.standard.set(v, forKey: "state")
            share(v)
        case "hist": UserDefaults.standard.set(v, forKey: "hist")
        case "awake": UIApplication.shared.isIdleTimerDisabled = v == "1"
        case "clean":
            clean = v == "1"
            setNeedsStatusBarAppearanceUpdate()
            setNeedsUpdateOfHomeIndicatorAutoHidden()
        case "tap": UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case "win": UINotificationFeedbackGenerator().notificationOccurred(.success)
        case "open":
            if let u = URL(string: "https://console.cloud.google.com/apis/library/youtube.googleapis.com") { UIApplication.shared.open(u) }
        default: break
        }
    }

    override var prefersStatusBarHidden: Bool { clean }
    override var prefersHomeIndicatorAutoHidden: Bool { clean }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }
}

#if DEBUG
/// Shows both widget layouts at their real sizes, for build screenshots.
struct WidgetGallery: View {
    private func model(_ name: String, _ subs: Double, _ views: Double, _ fmt: String, _ a: UIColor, _ b: UIColor) -> CountModel {
        let r = CGRect(x: 0, y: 0, width: 240, height: 240)
        let i = UIGraphicsImageRenderer(size: r.size).image { c in
            a.setFill(); c.fill(r); b.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 80, y: 20, width: 140, height: 140))
        }
        return CountModel(channel: Channel(id: "", name: name, pic: "", subs: subs, views: views), fmt: fmt, avatar: i, background: Blur.backdrop(i))
    }
    var body: some View {
        let one = model("Harbor Kitchen", 1560, 248_310, "exact", .systemTeal, .systemYellow)
        let two = model("The Extremely Long Channel Name Of Everything", 432_000_000, 98_412_388_201, "exact", .systemIndigo, .systemPink)
        let three = model("Night Trains", 1568, 1_780_000, "short", .systemGreen, .systemOrange)
        VStack(spacing: 14) {
            HStack(spacing: 14) { small(one); small(two) }
            long(one); long(two); long(three)
        }
    }
    private func small(_ m: CountModel) -> some View { card(SmallCount(m: m), m, 158) }
    private func long(_ m: CountModel) -> some View { card(LongCount(m: m), m, 338) }
    private func card(_ v: some View, _ m: CountModel, _ w: CGFloat) -> some View {
        v.padding(16).frame(width: w, height: 158).background(Backdrop(image: m.background)).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
#endif
