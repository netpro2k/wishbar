import Foundation

/// One GMT day of wishlist activity, as reported by Steam.
struct DaySummary: Codable, Equatable {
    var adds = 0
    var deletes = 0
    var purchases = 0
    var gifts = 0

    /// Net change to outstanding wishlists for the day.
    var net: Int { adds - deletes - purchases - gifts }
}

struct DayReport {
    var summary: DaySummary?   // nil when Steam has no data for that date (yet)
    var appMinDate: String?    // earliest date with data, normalized to yyyy-MM-dd
}

enum SteamError: LocalizedError {
    case missingKey
    case http(Int, String)
    case badResponse

    /// Steam rejected the key. Retrying won't help, and repeated 403s get the IP rate-limited.
    var isAuthFailure: Bool {
        if case .http(let code, _) = self { return code == 401 || code == 403 }
        return false
    }

    var errorDescription: String? {
        switch self {
        case .missingKey: return "No Steam API key set"
        case .http(let code, _) where code == 401 || code == 403:
            return "Steam rejected the key (HTTP \(code)). It must be a Financial API Group key with access to this app."
        case .http(let code, let body): return "Steam HTTP \(code): \(body.prefix(120))"
        case .badResponse: return "Unexpected response from Steam"
        }
    }
}

/// Thin wrapper around IPartnerFinancialsService/GetAppWishlistReporting.
/// https://partner.steamgames.com/doc/webapi/IPartnerFinancialsService
struct SteamClient {
    let apiKey: String
    let appID: Int

    func fetch(date: String) async throws -> DayReport {
        var comps = URLComponents(string: "https://partner.steam-api.com/IPartnerFinancialsService/GetAppWishlistReporting/v001/")!
        comps.queryItems = [
            .init(name: "key", value: apiKey),
            .init(name: "appid", value: String(appID)),
            .init(name: "date", value: date),
        ]
        var req = URLRequest(url: comps.url!)
        req.timeoutInterval = 30
        req.cachePolicy = .reloadIgnoringLocalCacheData

        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            throw SteamError.http(code, String(data: data, encoding: .utf8) ?? "")
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SteamError.badResponse
        }
        let r = (root["response"] as? [String: Any]) ?? root

        var report = DayReport()
        if let min = r["app_min_date"] as? String { report.appMinDate = Dates.normalize(min) }
        if let s = r["wishlist_summary"] as? [String: Any] {
            report.summary = DaySummary(
                adds: int(s["wishlist_adds"]),
                deletes: int(s["wishlist_deletes"]),
                purchases: int(s["wishlist_purchases"]),
                gifts: int(s["wishlist_gifts"])
            )
        }
        return report
    }

    /// The app's public store name (no key needed). Best effort.
    static func storeName(appID: Int) async -> String? {
        guard let url = URL(string: "https://store.steampowered.com/api/appdetails?appids=\(appID)&filters=basic&l=english"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entry = root[String(appID)] as? [String: Any],
              let info = entry["data"] as? [String: Any]
        else { return nil }
        return info["name"] as? String
    }

    /// Steam's protobuf-JSON sometimes encodes integers as strings.
    private func int(_ v: Any?) -> Int {
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) ?? 0 }
        return 0
    }
}

enum Dates {
    static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static var utcCalendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    static func string(_ d: Date) -> String { formatter.string(from: d) }

    /// Accepts YYYY-MM-DD, YYYY/MM/DD or YYYYMMDD.
    static func normalize(_ s: String) -> String? {
        let digits = s.filter(\.isNumber)
        guard digits.count >= 8 else { return nil }
        let d = Array(digits.prefix(8))
        return "\(String(d[0..<4]))-\(String(d[4..<6]))-\(String(d[6..<8]))"
    }

    /// Inclusive list of yyyy-MM-dd strings from `start` through `end`.
    static func range(from start: String, through end: String) -> [String] {
        guard let s = formatter.date(from: start), let e = formatter.date(from: end), s <= e else { return [] }
        var out: [String] = []
        var cur = s
        while cur <= e {
            out.append(string(cur))
            cur = utcCalendar.date(byAdding: .day, value: 1, to: cur)!
        }
        return out
    }

    static func daysAgo(_ n: Int, from d: Date = Date()) -> String {
        string(utcCalendar.date(byAdding: .day, value: -n, to: d)!)
    }
}
