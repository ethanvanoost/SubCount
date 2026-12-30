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

    static func parse(_ data: Data) -> AppState? { try? JSONDecoder().decode(AppState.self, from: data) }
}

/// Moves the app's state to the widget.
/// Sideloading tools rename app groups, so the real group name is read from the signing profile.
/// A shared keychain item is the fallback when no group is available.
enum Store {
    private static let file = "state.json"

    /// Returns whether the data went somewhere the widget can read.
    @discardableResult static func write(_ data: Data) -> Bool {
        var ok = false
        if let u = groupURL { ok = (try? data.write(to: u.appendingPathComponent(file), options: .atomic)) != nil }
        return keychainWrite(data) || ok
    }

    static func read() -> AppState? {
        if let u = groupURL, let d = try? Data(contentsOf: u.appendingPathComponent(file)), let s = AppState.parse(d) { return s }
        return keychainRead().flatMap(AppState.parse)
    }

    static let groupURL: URL? = {
        var names = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        names += entitlements["com.apple.security.application-groups"] as? [String] ?? []
        names.append("group.com.subcount.viewer")
        let ours = names.filter { $0.contains("subcount") } + names.filter { !$0.contains("subcount") }
        for n in ours {
            if let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: n) { return u }
        }
        return nil
    }()

    /// Entitlements listed in the provisioning profile that the sideloading tool embeds.
    private static let entitlements: [String: Any] = {
        guard let u = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let d = try? Data(contentsOf: u),
              let a = d.range(of: Data("<?xml".utf8)),
              let b = d.range(of: Data("</plist>".utf8), in: a.lowerBound..<d.endIndex),
              let p = try? PropertyListSerialization.propertyList(from: d.subdata(in: a.lowerBound..<b.upperBound), format: nil),
              let e = (p as? [String: Any])?["Entitlements"] as? [String: Any] else { return [:] }
        return e
    }()

    private static var keychainQuery: [CFString: Any]? {
        guard let team = entitlements["com.apple.developer.team-identifier"] as? String else { return nil }
        return [kSecClass: kSecClassGenericPassword,
                kSecAttrService: "subcount.state",
                kSecAttrAccount: "state",
                kSecAttrAccessGroup: team + ".com.subcount.shared"]
    }

    private static func keychainWrite(_ data: Data) -> Bool {
        guard var q = keychainQuery else { return false }
        let updated = SecItemUpdate(q as CFDictionary, [kSecValueData: data] as CFDictionary)
        if updated == errSecItemNotFound {
            q[kSecValueData] = data
            q[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
            return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
        }
        return updated == errSecSuccess
    }

    private static func keychainRead() -> Data? {
        guard var q = keychainQuery else { return nil }
        q[kSecReturnData] = true
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }
}

/// Same number styles as the app: 1.560 or 1.56K.
func formatCount(_ value: Double?, _ fmt: String) -> String {
    guard let value else { return "Hidden" }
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
