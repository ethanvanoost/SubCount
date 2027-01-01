import Foundation
import Security

struct Channel: Codable, Hashable {
    var id: String
    var name: String
    var pic: String
    var subs: Double?   // nil when the channel hides its count
    var views: Double
}

/// The part of the app's saved state that the widget needs.
struct AppState: Codable {
    var key: String
    var fmt: String
    var mine: [Channel]
    var lang: String?
    var theme: Look?             // what a channel without its own look gets
    var looks: [String: Look]?   // by channel id

    /// The parts of a channel's look that widgets and share cards copy.
    struct Look: Codable {
        var tint: String?
        var col: String?
        var font: String?
        var glow: Bool?
        // Only in the theme: how every goal bar looks.
        var bar: String?
        var barCol: String?
        var hide: [String]?
    }

    func hides(_ part: String) -> Bool { theme?.hide?.contains(part) == true }

    /// nil is white, and "count" follows the count.
    func barColor(_ id: String) -> String? { theme?.barCol == "count" ? look(id).col : theme?.barCol }

    struct Goal: Codable { var n: Double }
    var goals: [String: Goal]?   // by channel id followed by "subs" or "views"

    func look(_ id: String) -> Look {
        let own = looks?[id]
        return Look(tint: own?.tint, col: own?.col ?? theme?.col, font: own?.font ?? theme?.font, glow: own?.glow)
    }

    static func parse(_ data: Data) -> AppState? {
        let s = try? JSONDecoder().decode(AppState.self, from: data)
        if let s { Lang.dutch = s.lang == "nl" }
        return s
    }
}

/// The language chosen in the app, for text in widgets and share cards.
enum Lang {
    static var dutch = false
    private static let words = [
        "subscribers": "abonnees", "views": "weergaven", "subs": "abo’s", "Hidden": "Verborgen",
        "Tied": "Gelijk", "Goal ": "Doel ", " to go": " te gaan", "Goal reached!": "Doel bereikt!", "Goal reached": "Doel bereikt", "Open a live count on your iPhone": "Open een live aantal op je iPhone", "About ": "Ongeveer ", " apart": " verschil",
        "One channel hides its count": "Eén kanaal verbergt het aantal",
        "Open SubCount once to connect this widget": "Open SubCount één keer om deze widget te verbinden",
        "Add a channel in SubCount": "Voeg een kanaal toe in SubCount",
        "Add two channels in SubCount": "Voeg twee kanalen toe in SubCount",
    ]
    static func t(_ english: String) -> String { dutch ? words[english] ?? english : english }
}

/// Moves the app's state to the widget, by whichever route the install allows.
/// - AltStore, SideStore and Xcode provide an app group, often renamed, so its real name is read from the signature.
/// - Sideloadly with a free Apple ID provides none. It signs the app and widget with one keychain group,
///   literally named "TEAMID.*", which both can use.
enum Store {
    /// Returns whether the data went somewhere the widget can read.
    @discardableResult static func write(_ data: Data, _ name: String = "state") -> Bool {
        var ok = false
        if let u = groupURL { ok = (try? data.write(to: u.appendingPathComponent(name + ".json"), options: .atomic)) != nil }
        return Keychain.write(data, name) || ok
    }

    static func read() -> AppState? {
        data("state").flatMap(AppState.parse)
    }

    static func data(_ name: String) -> Data? {
        if let u = groupURL, let d = try? Data(contentsOf: u.appendingPathComponent(name + ".json")) { return d }
        return Keychain.read(name)
    }

    /// Notes the widget's reading for today, so growth has no gaps on days the app stays closed.
    /// Format: {channel id: [[local day, subs, views, seconds], ...]}, the same as the app's history.
    static func log(_ c: Channel) {
        var all = data("log").flatMap { try? JSONDecoder().decode([String: [[Double?]]].self, from: $0) } ?? [:]
        let now = Date()
        let day = ((now.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: now))) / 86400).rounded(.down)
        var days = (all[c.id] ?? []).filter { $0.first != .some(day) }
        days.append([day, c.subs, c.views, now.timeIntervalSince1970.rounded(.down)])
        all[c.id] = Array(days.suffix(60))
        if let d = try? JSONEncoder().encode(all) { write(d, "log") }
    }

    static let groupURL: URL? = {
        var names = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        names += Signature.list("com.apple.security.application-groups")
        names.append("group.com.subcount.viewer")
        let ours = names.filter { $0.contains("subcount") } + names.filter { !$0.contains("subcount") }
        for n in ours {
            if let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: n) { return u }
        }
        return nil
    }()

}

/// What the installed app is really allowed to use, after the sideloading tool re-signed it.
enum Signature {
    static func list(_ key: String) -> [String] {
        var out: [String] = []
        for source in [signed, profile] {
            for v in source[key] as? [String] ?? [] where !out.contains(v) { out.append(v) }
        }
        return out
    }

    /// Entitlements inside this program's own code signature.
    private static let signed: [String: Any] = {
        guard let u = Bundle.main.executableURL, let d = try? Data(contentsOf: u, options: .mappedIfSafe) else { return [:] }
        let magic = Data([0xFA, 0xDE, 0x71, 0x71])
        var from = d.startIndex
        while let m = d.range(of: magic, in: from..<d.endIndex) {
            from = m.upperBound
            guard m.upperBound + 4 <= d.endIndex else { break }
            let size = d[m.upperBound..<m.upperBound + 4].reduce(0) { $0 << 8 | Int($1) }
            guard size > 8, m.lowerBound + size <= d.endIndex else { continue }
            if let e = plist(d.subdata(in: m.upperBound + 4..<m.lowerBound + size)) { return e }
        }
        return [:]
    }()

    /// Entitlements listed in the provisioning profile.
    private static let profile: [String: Any] = {
        guard let u = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let d = try? Data(contentsOf: u),
              let a = d.range(of: Data("<?xml".utf8)),
              let b = d.range(of: Data("</plist>".utf8), in: a.lowerBound..<d.endIndex) else { return [:] }
        return plist(d.subdata(in: a.lowerBound..<b.upperBound))?["Entitlements"] as? [String: Any] ?? [:]
    }()

    private static func plist(_ d: Data) -> [String: Any]? {
        (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any]
    }
}

enum Keychain {
    private static func item(_ name: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "subcount.state", kSecAttrAccount: name]
    }

    /// Stores the data in every keychain group this app may use.
    /// Returns true when one of them is more than the app's private group.
    static func write(_ data: Data, _ name: String) -> Bool {
        // Without a group, an update reaches every copy.
        SecItemUpdate(item(name) as CFDictionary, [kSecValueData: data] as CFDictionary)
        let groups: [String?] = [nil] + Signature.list("keychain-access-groups")
        for g in groups {
            var q = item(name)
            q[kSecValueData] = data
            q[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
            if let g { q[kSecAttrAccessGroup] = g }
            SecItemAdd(q as CFDictionary, nil)   // fails harmlessly when it exists or the group is not allowed
        }
        let own = Bundle.main.bundleIdentifier ?? ""
        return copies(name).contains { ($0[kSecAttrAccessGroup as String] as? String).map { !$0.hasSuffix(own) } ?? false }
    }

    static func read(_ name: String) -> Data? {
        func date(_ i: [String: Any]) -> Date { i[kSecAttrModificationDate as String] as? Date ?? .distantPast }
        return copies(name).max { date($0) < date($1) }?[kSecValueData as String] as? Data
    }

    private static func copies(_ name: String) -> [[String: Any]] {
        var q = item(name)
        q[kSecMatchLimit] = kSecMatchLimitAll
        q[kSecReturnAttributes] = true
        q[kSecReturnData] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return [] }
        return out as? [[String: Any]] ?? []
    }
}

/// Same number styles as the app: 1.560 or 1.56K.
func formatCount(_ value: Double?, _ fmt: String) -> String {
    guard let value else { return Lang.t("Hidden") }
    let n = Int(value)
    if fmt == "short" {
        for (unit, suffix) in [(1_000_000_000, "B"), (1_000_000, "M"), (1_000, "K")] where n >= unit {
            let h = Int((value * 100 / Double(unit)).rounded(.down))
            var s = "\(h / 100)"
            let r = h % 100
            if r > 0 { s += r % 10 == 0 ? ".\(r / 10)" : (r < 10 ? ".0\(r)" : ".\(r)") }
            return s + suffix
        }
        return "\(n)"
    }
    var out = ""
    for (i, ch) in String(n).reversed().enumerated() {
        if i > 0 && i % 3 == 0 { out.append(".") }
        out.append(ch)
    }
    return String(out.reversed())
}
