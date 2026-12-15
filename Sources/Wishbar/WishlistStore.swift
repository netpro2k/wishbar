import Foundation

/// Steam only reports wishlist activity per day, so the outstanding total is the
/// sum of every day's net change since the app's first day of data. Past days
/// are cached on disk. Today is fetched on every poll; the last few closed days are
/// re-checked hourly, since Steam fills them in (roughly daily, per GMT date).
final class WishlistStore {
    private struct Cache: Codable {
        var appID: Int
        var days: [String: DaySummary] = [:]
        var minDate: String?
    }

    /// Days at the end of the range that are always re-fetched.
    private let refreshWindow = 3
    private let maxConcurrent = 6
    /// Recently closed days change rarely (Steam refreshes them about daily), so
    /// they're re-checked at most this often; today is fetched on every poll.
    private let recentRecheckInterval: TimeInterval = 60 * 60
    private var lastRecentCheck: Date?
    private let cacheURL: URL
    private var cache: Cache

    init(appID: Int) {
        cacheURL = AppPaths.supportDir.appendingPathComponent("wishlist-days.json")
        if let data = try? Data(contentsOf: cacheURL),
           let c = try? JSONDecoder().decode(Cache.self, from: data),
           c.appID == appID {
            cache = c
        } else {
            cache = Cache(appID: appID)
        }
    }

    var cachedTotal: Int? {
        cache.days.isEmpty ? nil : cache.days.values.reduce(0) { $0 + $1.net }
    }

    /// Per-day data keyed by yyyy-MM-dd (GMT).
    var days: [String: DaySummary] { cache.days }

    /// Fetches whatever is missing or recent and returns the outstanding total.
    func refresh(client: SteamClient, progress: @escaping @Sendable (Int, Int) -> Void) async throws -> Int {
        let today = Dates.string(Date())

        // Today's request also tells us the first date with data.
        let todayReport = try await client.fetch(date: today)
        guard let minDate = todayReport.appMinDate ?? cache.minDate else {
            // No data at all for this app yet.
            return 0
        }
        cache.minDate = minDate
        if let s = todayReport.summary { cache.days[today] = s }

        let recentCutoff = Dates.daysAgo(refreshWindow)
        let dates = Dates.range(from: minDate, through: Dates.daysAgo(1))
        let recheckRecent = lastRecentCheck.map { Date().timeIntervalSince($0) >= recentRecheckInterval } ?? true
        let toFetch = dates.filter { cache.days[$0] == nil || (recheckRecent && $0 >= recentCutoff) }

        var done = 0
        try await withThrowingTaskGroup(of: (String, DaySummary?).self) { group in
            var it = toFetch.makeIterator()
            func addNext() {
                guard let d = it.next() else { return }
                group.addTask { (d, try await client.fetch(date: d).summary) }
            }
            for _ in 0..<maxConcurrent { addNext() }
            while let (d, summary) = try await group.next() {
                // Store zeros for old empty days so we don't re-request them forever;
                // leave recent empty days unset so they're retried.
                if let summary { cache.days[d] = summary }
                else if d < recentCutoff { cache.days[d] = DaySummary() }
                done += 1
                if toFetch.count > refreshWindow + 1 { progress(done, toFetch.count) }
                addNext()
            }
        }

        if recheckRecent { lastRecentCheck = Date() }
        save()
        return cache.days.values.reduce(0) { $0 + $1.net }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(cache) else { return }
        try? data.write(to: cacheURL, options: .atomic)
    }
}

enum AppPaths {
    static let supportDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Wishbar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
}
