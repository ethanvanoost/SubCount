import UIKit
import WebKit
import AppIntents
import WidgetKit
import SwiftUI
import AVFoundation
import BackgroundTasks
import ActivityKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        SiriShortcuts.updateAppShortcutParameters()
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Background.id, using: nil) { task in
            Background.schedule()
            let work = Task {
                await Background.run()
                task.setTaskCompleted(success: !Task.isCancelled)
            }
            task.expirationHandler = { work.cancel() }
        }
        return true
    }
}

/// Now and then iOS lets the app check its channels while it is closed, to keep the daily numbers complete.
enum Background {
    static let id = "com.subcount.refresh"

    static func schedule() {
        let r = BGAppRefreshTaskRequest(identifier: id)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }

    static func run() async {
        guard let d = UserDefaults.standard.string(forKey: "state")?.data(using: .utf8), let s = AppState.parse(d) else { return }
        let now = await YouTube.channels(s.mine.map(\.id), key: s.key)
        now.forEach(Store.log)
        await Island.update(now, s)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: scene)
        let web = WebController()
        w.rootViewController = web
        #if DEBUG
        if CommandLine.arguments.contains("-tv") || CommandLine.arguments.contains("-card") { w.rootViewController = TestScreen(web) }
        if CommandLine.arguments.contains("-widgets") { w.rootViewController = UIHostingController(rootView: WidgetGallery()) }
        #endif
        w.makeKeyAndVisible()
        window = w
        web.open(options.urlContexts.first?.url)
        if let s = options.shortcutItem { web.open(URL(string: s.type)) }
    }

    /// A channel chosen after holding the app icon.
    func windowScene(_ scene: UIWindowScene, performActionFor item: UIApplicationShortcutItem, completionHandler done: @escaping (Bool) -> Void) {
        (window?.rootViewController as? WebController)?.open(URL(string: item.type))
        done(true)
    }

    func sceneDidBecomeActive(_ scene: UIScene) { (window?.rootViewController as? WebController)?.checkShared() }

    func scene(_ scene: UIScene, openURLContexts c: Set<UIOpenURLContext>) {
        (window?.rootViewController as? WebController)?.open(c.first?.url)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        (window?.rootViewController as? WebController)?.close()
        window = nil
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        (window?.rootViewController as? WebController)?.mergeLog()
        (window?.rootViewController as? WebController)?.tellIsland()
        Task { await Island.tidy() }
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        WidgetCenter.shared.reloadAllTimelines()
        Background.schedule()
        lastRounds()
    }

    /// iOS lets the app go on for a short moment after you leave it, so the Dynamic Island stays fresh a bit longer.
    private func lastRounds() {
        guard Island.current != nil else { return }
        let app = UIApplication.shared
        var id = UIBackgroundTaskIdentifier.invalid
        let work = Task { @MainActor in
            for _ in 0..<2 {
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled, app.applicationState == .background else { break }
                await Refresh.island(force: false)
            }
            app.endBackgroundTask(id)
            id = .invalid
        }
        id = app.beginBackgroundTask { work.cancel() }
    }
}

/// The app's data is kept twice: in the app, and in the store that the widgets read.
enum Saves {
    private struct Mark: Decodable {
        struct Item: Decodable {}
        let rev: Double?
        let key: String?
        let mine: [Item]?
    }

    /// The save number first. Without one, the copy that holds the most.
    private static func rank(_ s: String) -> (Double, Int)? {
        guard let m = try? JSONDecoder().decode(Mark.self, from: Data(s.utf8)) else { return nil }
        return (m.rev ?? 0, (m.mine?.count ?? 0) + (m.key?.isEmpty == false ? 1 : 0))
    }

    static func best() -> String? {
        [UserDefaults.standard.string(forKey: "state"), Store.data("state").flatMap { String(data: $0, encoding: .utf8) }]
            .compactMap { s in s.flatMap { v in rank(v).map { (v, $0) } } }
            .max { $0.1 < $1.1 }?.0
    }

    /// Whether this is a later version than what is saved now.
    static func newer(_ s: String) -> Bool {
        guard let new = rank(s) else { return false }
        guard let old = best().flatMap(rank) else { return true }
        return new.0 > old.0
    }
}

/// Background pictures people choose, one file per channel.
enum Photos {
    private static let folder: URL? = {
        guard let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("photos") else { return nil }
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    static func valid(_ id: String) -> Bool { id.range(of: "^UC[A-Za-z0-9_-]{22}$", options: .regularExpression) != nil }

    static func save(_ id: String, _ picture: String) {
        guard let f = folder?.appendingPathComponent(id) else { return }
        if picture.isEmpty { try? FileManager.default.removeItem(at: f) } else { try? Data(picture.utf8).write(to: f, options: .atomic) }
    }

    /// Gives the widgets a small copy. An empty one means the photo was removed.
    static func share(_ id: String, _ picture: String) {
        var small = Data()
        if let comma = picture.firstIndex(of: ","), let d = Data(base64Encoded: String(picture[picture.index(after: comma)...])), let i = UIImage(data: d) {
            let k = min(1, 520 / max(i.size.width, i.size.height, 1))
            let size = CGSize(width: i.size.width * k, height: i.size.height * k)
            let f = UIGraphicsImageRendererFormat()
            f.scale = 1
            small = UIGraphicsImageRenderer(size: size, format: f).jpegData(withCompressionQuality: 0.7) { _ in i.draw(in: CGRect(origin: .zero, size: size)) }
        }
        Store.write(small, "photo-" + id)
    }

    static func all() -> [(String, String)] {
        guard let folder, let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        return names.filter(valid).compactMap { n in
            (try? String(contentsOf: folder.appendingPathComponent(n), encoding: .utf8)).map { (n, $0) }
        }
    }
}

private extension ActivityAuthorizationInfo {
    /// iPads have no Dynamic Island.
    @MainActor static var supported: Bool { UIDevice.current.userInterfaceIdiom == .phone }
}

final class WebController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate {
    private var web: WKWebView!
    private var closed = false
    private var refused = Date.distantPast
    private var clean = false
    private var light = false
    private var loaded = false
    private var sideways = false
    private var pending: String?
    private var shown: String?
    private var link: Bool?
    private var glass: GlassBars?
    private var ding: AVAudioPlayer?
    #if DEBUG
    private var edited = false
    #endif

    override func viewDidLoad() {
        super.viewDidLoad()
        let ink = UIColor(red: 0.031, green: 0.031, blue: 0.039, alpha: 1)
        view.backgroundColor = ink
        let c = WKWebViewConfiguration()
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
        glass = GlassBars(host: view) { [weak self] id in self?.web.evaluateJavaScript("gtap(\(id))") }
        start()
        NotificationCenter.default.addObserver(self, selector: #selector(openRequested), name: LiveRequest.name, object: nil)
        openRequested()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        glass?.layout(in: view)
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        glass?.layout(in: view)
    }

    /// Lets the page know which channel is in the Dynamic Island.
    func tellIsland(failed: Bool = false) {
        guard loaded else { return }
        web.evaluateJavaScript("setIsland('\(Island.current?.attributes.id ?? "")',\(failed))")
    }

    private func island(_ id: String) async {
        guard let d = UserDefaults.standard.string(forKey: "state")?.data(using: .utf8), let s = AppState.parse(d) else { return }
        guard let c = s.mine.first(where: { $0.id == id }) else {
            await Island.stop()
            return tellIsland()
        }
        tellIsland(failed: !(await Island.start(c, s)))
    }

    /// The Control Center button asked for a channel.
    @objc private func openRequested() {
        guard let id = LiveRequest.id else { return }
        LiveRequest.id = nil
        let known = id.range(of: "^UC[A-Za-z0-9_-]{22}$", options: .regularExpression) != nil
        pending = "openFromWidget('\(known ? id : "")')"
        openPending()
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

    /// While the iPhone is locked, saved data can't always be read, and the app would look empty.
    private func start() {
        if UIApplication.shared.isProtectedDataAvailable { return load() }
        NotificationCenter.default.addObserver(self, selector: #selector(unlocked), name: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil)
    }

    @objc private func unlocked() {
        NotificationCenter.default.removeObserver(self, name: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil)
        load()
    }

    /// What the page knows from its first moment. Read again for every load: iOS often ends the page in the background,
    /// and the next one has to start with the newest data.
    private func prepare() {
        let u = web.configuration.userContentController
        u.removeAllUserScripts()
        let saved = Saves.best()
        setMode(saved)
        let start = ["__saved": saved,
                     "__hist": UserDefaults.standard.string(forKey: "hist"),
                     "__log": Store.data("log").flatMap { String(data: $0, encoding: .utf8) }]
        for (name, value) in start {
            guard let value, let js = quoted(value) else { continue }
            u.addUserScript(WKUserScript(source: "window.\(name)=\(js);", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        if let saved {
            UserDefaults.standard.set(saved, forKey: "state")
            share(saved)
        }
        if ActivityAuthorizationInfo.supported {
            u.addUserScript(WKUserScript(source: "window.__island=true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        if GlassBars.available {
            u.addUserScript(WKUserScript(source: "window.__glass=true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        for (id, picture) in Photos.all() {
            u.addUserScript(photoScript(id, picture))
            if Store.data("photo-" + id) == nil { Photos.share(id, picture) }
        }
    }

    /// For a window that iOS has thrown away. Its page must not go on saving.
    func close() {
        closed = true
        web.configuration.userContentController.removeAllScriptMessageHandlers()
        web.loadHTMLString("", baseURL: nil)
    }

    private func load() {
        guard !closed else { return }
        prepare()
        guard let u = Bundle.main.url(forResource: "index", withExtension: "html"), let html = try? String(contentsOf: u, encoding: .utf8) else { return }
        loaded = false
        // An https base URL gives the page a normal origin for calls to YouTube's API.
        web.loadHTMLString(html, baseURL: URL(string: "https://subcount.invalid/"))
    }

    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { load() }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        loaded = true
        tellIsland()
        if let link { web.evaluateJavaScript("setLinked(\(link))") }
        openPending()
        #if DEBUG
        if CommandLine.arguments.contains("-island"), let c = UserDefaults.standard.string(forKey: "state").flatMap({ AppState.parse(Data($0.utf8)) })?.mine.first {
            Task {
                await island(c.id)
                NSLog("SUBTEST island=%@ picture=%d", Island.current?.id ?? "none", Island.current?.attributes.pic.count ?? -1)
            }
        }
        Task {
            for _ in 0..<4 {
                try? await Task.sleep(for: .seconds(3))
                let r = try? await web.evaluateJavaScript("'key='+S.key+' mine='+S.mine.length+' rev='+S.rev+' '+stack.join()+' ng='+document.documentElement.className+' ok='+document.body.className+' err='+(window.__err||'none')")
                NSLog("SUBTEST page=%@", r as? String ?? "no answer")
            }
        }
        if CommandLine.arguments.contains("-edit"), !edited {
            edited = true
            web.evaluateJavaScript("S.key='typed';S.mine=S.mine.slice(0,2);save()")
        }
        if CommandLine.arguments.contains("-old"), !edited {
            edited = true
            web.evaluateJavaScript("native('save','{\"key\":\"\",\"mine\":[],\"rev\":1}')")
        }
        if CommandLine.arguments.contains("-live") { web.evaluateJavaScript("openFromWidget('')") }
        #endif
    }

    /// subcount://channel/<id> or subcount://versus/<id>/<id>, sent by a tapped widget.
    func open(_ url: URL?) {
        guard let url, url.scheme == "subcount" else { return }
        let ids = url.pathComponents.filter { $0.range(of: "^UC[A-Za-z0-9_-]{22}$", options: .regularExpression) != nil }
        if url.host == "channel", ids.count == 1 {
            pending = "openFromWidget('\(ids[0])')"
        } else if url.host == "versus", ids.count == 2 {
            pending = "openVersus('\(ids[0])','\(ids[1])')"
        } else if url.host == "grid", ids.count >= 2 {
            pending = "openGrid(['" + ids.prefix(4).joined(separator: "','") + "'])"
        } else if url.host == "find", let link = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "u" })?.value,
                  link.range(of: "youtube\\.com|youtu\\.be", options: .regularExpression) != nil, let js = quoted(link) {
            Store.write(Data(), "shared")
            pending = "openShared(\(js))"
        } else { return }
        openPending()
    }
    private func openPending() {
        guard loaded, let js = pending else { return }
        pending = nil
        web.evaluateJavaScript(js)
    }

    /// A link from YouTube's share menu, for when iOS did not let the menu open the app.
    func checkShared() {
        guard let d = Store.data("shared"), !d.isEmpty, let link = String(data: d, encoding: .utf8) else { return }
        Store.write(Data(), "shared")
        var u = URLComponents(string: "subcount://find")
        u?.queryItems = [URLQueryItem(name: "u", value: link)]
        open(u?.url)
    }

    private struct Saved: Decodable {
        struct Theme: Decodable { let mode: String? }
        let theme: Theme?
    }

    /// Light, dark, or whatever the iPhone uses.
    private func setMode(_ json: String?) {
        let mode = json.flatMap { try? JSONDecoder().decode(Saved.self, from: Data($0.utf8)) }?.theme?.mode
        view.overrideUserInterfaceStyle = mode == "auto" ? .unspecified : mode == "light" ? .light : .dark
    }

    /// The first four channels, shown when you hold the app icon.
    private func setQuick(_ s: AppState) {
        UIApplication.shared.shortcutItems = s.mine.prefix(4).map {
            UIApplicationShortcutItem(type: "subcount://channel/" + $0.id, localizedTitle: $0.name, localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "person.2.fill"))
        }
    }

    /// Hands the state to the widget and refreshes it when something it shows has changed.
    private func share(_ json: String) {
        let data = Data(json.utf8)
        guard let s = AppState.parse(data) else { return }
        let looks = s.mine.map { c in
            let l = s.look(c.id)
            return [l.tint, l.col, l.font, l.glow == true ? "glow" : nil].map { $0 ?? "" }.joined(separator: ",")
        }
        let sign = "\(s.key)|\(s.fmt)|\(s.mine)|\(s.lang ?? "en")|\(looks)"
        guard sign != shown else { return }
        shown = sign
        TVModel.shared.reload()
        setQuick(s)
        // Siri learns the channel names from this.
        SiriShortcuts.updateAppShortcutParameters()
        let linked = Store.write(data)
        if loaded { web.evaluateJavaScript("setLinked(\(linked))") } else { link = linked }
        WidgetCenter.shared.reloadAllTimelines()
    }

    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let b = m.body as? [String: Any], let a = b["a"] as? String, let v = b["v"] as? String else { return }
        switch a {
        case "save":
            guard Saves.newer(v) else {
                // An outdated page. Give it the newest data instead of letting it replace that.
                if Date().timeIntervalSince(refused) > 5 {
                    refused = Date()
                    load()
                }
                return
            }
            UserDefaults.standard.set(v, forKey: "state")
            share(v)
            if let s = AppState.parse(Data(v.utf8)) {
                TVModel.shared.update(s)
                Task { await Island.update(s.mine, s) }
            }
        case "hist": UserDefaults.standard.set(v, forKey: "hist")
        case "awake": UIApplication.shared.isIdleTimerDisabled = v == "1"
        case "clean":
            clean = v == "1"
            setNeedsStatusBarAppearanceUpdate()
            setNeedsUpdateOfHomeIndicatorAutoHidden()
        case "light":
            light = v == "1"
            setNeedsStatusBarAppearanceUpdate()
        case "mode": setMode(UserDefaults.standard.string(forKey: "state"))
        case "glass": glass?.show(v)
        case "ding": play(v)
        case "icon": UIApplication.shared.setAlternateIconName(["Midnight", "Ocean", "Gold", "Grape", "Forest", "Candy", "Snow", "Sunset", "Neon", "Pixel", "Plus"].contains(v) ? v : nil)
        case "island": Task { await island(v) }
        case "photo": savePhoto(v)
        case "land": turn(v == "1")
        case "share": Task { await shareCard(v) }
        case "tv": TVModel.shared.show(v)
        case "tap": UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case "win": UINotificationFeedbackGenerator().notificationOccurred(.success)
        case "open":
            if let u = URL(string: "https://console.cloud.google.com/apis/library/youtube.googleapis.com") { UIApplication.shared.open(u) }
        default: break
        }
    }

    /// "coin", or "coin|quiet" to let silent mode mute it. Music keeps playing either way.
    private func play(_ ask: String) {
        let parts = ask.split(separator: "|").map(String.init), name = parts.first ?? ""
        let file = ["pop", "coin", "drum", "horn", "win"].contains(name) ? name : "ding"
        guard let u = Bundle.main.url(forResource: file, withExtension: "wav") else { return }
        // A goal is often reached together with a new subscriber: the fanfare goes first.
        if file != "win", let d = ding, d.isPlaying, d.url?.lastPathComponent == "win.wav" { return }
        let audio = AVAudioSession.sharedInstance()
        if parts.contains("quiet") { try? audio.setCategory(.ambient) } else { try? audio.setCategory(.playback, options: .mixWithOthers) }
        try? audio.setActive(true)
        ding = try? AVAudioPlayer(contentsOf: u)
        ding?.play()
    }

    private func photoScript(_ id: String, _ picture: String) -> WKUserScript {
        WKUserScript(source: "(window.__photos=window.__photos||{})['\(id)']=\(quoted(picture) ?? "''");", injectionTime: .atDocumentStart, forMainFrameOnly: true)
    }

    private func savePhoto(_ json: String) {
        struct Ask: Decodable { let id: String; let data: String }
        guard let a = try? JSONDecoder().decode(Ask.self, from: Data(json.utf8)), Photos.valid(a.id) else { return }
        Photos.save(a.id, a.data)
        Photos.share(a.id, a.data)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// The desk clock lies on its side, even when the iPhone's rotation is locked.
    private func turn(_ on: Bool) {
        guard on != sideways else { return }
        sideways = on
        setNeedsUpdateOfSupportedInterfaceOrientations()
        view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: on ? .landscape : .portrait)) { _ in }
    }

    private func shareCard(_ json: String) async {
        guard let ask = try? JSONDecoder().decode(ShareAsk.self, from: Data(json.utf8)), let image = await ShareCard.image(ask) else { return }
        let sheet = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 60, width: 1, height: 1)
        present(sheet, animated: true)
    }

    override var prefersStatusBarHidden: Bool { clean }
    override var prefersHomeIndicatorAutoHidden: Bool { clean }
    override var preferredStatusBarStyle: UIStatusBarStyle { light ? .darkContent : .lightContent }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { sideways ? .landscape : .allButUpsideDown }
}

#if DEBUG
/// The TV picture and the milestone card, for build screenshots.
@MainActor private func TestScreen(_ web: UIViewController) -> UIViewController {
    let raw = UserDefaults.standard.string(forKey: "state") ?? ""
    guard let c = AppState.parse(Data(raw.utf8))?.mine.first else { return web }
    if CommandLine.arguments.contains("-tv") {
        struct Out: Encodable { let c: Channel; let m = "subs"; let f = "exact"; let both = true; let goal = 1_500_000.0; let bar = CommandLine.arguments.contains("-dots") ? "dots" : "ring"; let col = "#22e0ff>#ff3d9a" }
        TVModel.shared.connected = true
        TVModel.shared.show(String(data: (try? JSONEncoder().encode(Out(c: c))) ?? Data(), encoding: .utf8) ?? "")
        return UIHostingController(rootView: TVView().frame(width: 390, height: 219))
    }
    let v = UIViewController(), i = UIImageView(frame: CGRect(x: 15, y: 150, width: 360, height: 450))
    v.view.backgroundColor = .darkGray
    v.view.addSubview(i)
    Task { i.image = await ShareCard.image(ShareAsk(c: c, m: "subs", f: "exact", g: 1_000_000)) }
    return v
}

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
