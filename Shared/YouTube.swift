import CryptoKit
import Foundation
import UIKit
import UserNotifications

enum YouTube {
    private struct Reply: Decodable {
        struct Item: Decodable { let id: String; let snippet: Snippet; let statistics: Stats }
        struct Snippet: Decodable { let title: String; let thumbnails: [String: Thumb]? }
        struct Thumb: Decodable { let url: String }
        struct Stats: Decodable { let subscriberCount: String?; let viewCount: String?; let hiddenSubscriberCount: Bool? }
        let items: [Item]?
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        return URLSession(configuration: c)
    }()

    static func channel(_ id: String, key: String) async -> Channel? { await channels([id], key: key).first }

    /// Up to 50 channels in one request.
    static func channels(_ ids: [String], key: String) async -> [Channel] {
        guard !key.isEmpty, !ids.isEmpty, var u = URLComponents(string: "https://www.googleapis.com/youtube/v3/channels") else { return [] }
        u.queryItems = [.init(name: "part", value: "snippet,statistics"), .init(name: "maxResults", value: "50"),
                        .init(name: "id", value: ids.prefix(50).joined(separator: ",")), .init(name: "key", value: key)]
        guard let url = u.url, let (d, r) = try? await session.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200,
              let items = (try? JSONDecoder().decode(Reply.self, from: d))?.items else { return [] }
        return items.map { item in
            let s = item.statistics
            let pics = item.snippet.thumbnails
            return Channel(id: item.id, name: item.snippet.title, pic: (pics?["medium"] ?? pics?["default"])?.url ?? "",
                           subs: s.hiddenSubscriberCount == true ? nil : s.subscriberCount.flatMap(Double.init),
                           views: s.viewCount.flatMap(Double.init) ?? 0)
        }
    }

    /// Profile picture, kept on disk so the widget still looks right offline.
    static func picture(_ address: String) async -> UIImage? {
        guard let url = URL(string: address), let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let name = SHA256.hash(data: Data(address.utf8)).map { String(format: "%02x", $0) }.joined()
        let file = dir.appendingPathComponent(name)
        if let d = try? Data(contentsOf: file), let i = UIImage(data: d) { return i }
        guard let (d, _) = try? await session.data(from: url), let i = UIImage(data: d) else { return nil }
        try? d.write(to: file)
        return i
    }
}

/// Tells the user once when a saved channel reaches its goal.
enum Alerts {
    static func check(_ c: Channel, _ s: AppState) async {
        guard s.alerts == true else { return }
        for (metric, value, unit) in [("subs", c.subs, "subscribers"), ("views", Optional(c.views), "views")] {
            guard let value, let goal = s.goals?[c.id + metric], goal.done != true, value >= goal.n else { continue }
            let mark = "\(c.id)\(metric):\(Int(goal.n))"
            var told = Store.data("told").flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
            guard !told.contains(mark) else { continue }
            let n = UNMutableNotificationContent()
            n.title = "Goal reached!"
            n.body = "\(c.name) has \(formatCount(value, s.fmt)) \(unit)."
            n.sound = .default
            guard (try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: mark, content: n, trigger: nil))) != nil else { continue }
            told.append(mark)
            if let d = try? JSONEncoder().encode(Array(told.suffix(100))) { Store.write(d, "told") }
        }
    }
}
