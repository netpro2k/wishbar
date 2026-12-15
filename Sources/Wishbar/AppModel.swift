import AppKit
import Observation

/// One day's point for the history chart.
struct DayPoint: Identifiable {
    let date: Date
    let net: Int
    var id: Date { date }
}

/// App state, polling, and celebration orchestration. UI observes it.
@MainActor @Observable
final class AppModel {
    // What the menu bar shows (rolls up during a celebration, so it can lag `total`).
    var displayed: Int?
    var total: Int?
    var days: [String: DaySummary] = [:]
    var appName: String?
    var lastUpdated: Date?
    var lastError: String?
    var progress: String?
    var refreshing = false
    /// Set when Steam rejects the key; automatic polling stops until the key is
    /// re-saved or the user refreshes by hand.
    private var keyRejected = false
    var celebrating = false
    /// "+N" shown next to the count after a celebration.
    var flash: Int?
    /// Milestone shown as "🎉 N!" after crossing it.
    var milestoneBanner: Int?
    var hasAPIKey = Keychain.readAPIKey() != nil

    @ObservationIgnored let prefs: Preferences
    @ObservationIgnored private let sound = SoundPlayer()
    @ObservationIgnored private let idle = IdleMonitor()
    @ObservationIgnored private var store: WishlistStore?
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var flashReset: Task<Void, Never>?
    /// Newest total not yet celebrated (held while the user is away or a celebration is running).
    @ObservationIgnored private var pendingTotal: Int?
    /// Called when a milestone celebration should burst confetti (major?).
    @ObservationIgnored var onConfetti: (Bool) -> Void = { _ in }

    init(prefs: Preferences) {
        self.prefs = prefs
    }

    var isConfigured: Bool { prefs.appID != nil && hasAPIKey }

    // MARK: - Lifecycle

    func start() {
        if let appID = prefs.appID { load(appID: appID) }
        schedulePolling()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(10)) // let the network come back
                self?.refresh(automatic: true)
            }
        }
        refresh()
    }

    func schedulePolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(prefs.pollMinutes * 60), repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh(automatic: true) }
        }
        pollTimer?.tolerance = 30
    }

    /// Switches to a (possibly new) app ID after the user saves settings.
    func configure(appID: Int) {
        hasAPIKey = Keychain.readAPIKey() != nil
        if appID != prefs.appID {
            prefs.appID = appID
            prefs.resetProgress()
            displayed = nil
            total = nil
            days = [:]
            pendingTotal = nil
        }
        load(appID: appID)
        lastError = nil
        refresh()
    }

    private func load(appID: Int) {
        let store = WishlistStore(appID: appID)
        self.store = store
        days = store.days
        if displayed == nil { displayed = prefs.lastSeenTotal ?? store.cachedTotal }
        appName = nil
        Task { appName = await SteamClient.storeName(appID: appID) }
    }

    // MARK: - Polling

    func refresh(automatic: Bool = false) {
        if automatic && keyRejected { return }
        keyRejected = false
        guard !refreshing, let appID = prefs.appID, let store else { return }
        guard let key = Keychain.readAPIKey() else {
            lastError = SteamError.missingKey.localizedDescription
            return
        }
        refreshing = true
        let client = SteamClient(apiKey: key, appID: appID)
        Task {
            defer { refreshing = false }
            do {
                let total = try await store.refresh(client: client) { done, count in
                    Task { @MainActor in
                        self.progress = done < count ? "Loading history… \(done)/\(count) days" : nil
                    }
                }
                guard appID == prefs.appID else { return } // switched apps mid-refresh
                progress = nil
                lastError = nil
                lastUpdated = Date()
                days = store.days
                self.total = total
                if let prev = prefs.lastSeenTotal, total > prev {
                    pendingTotal = total
                    deliverPending()
                } else if pendingTotal == nil && !celebrating {
                    displayed = total
                    prefs.lastSeenTotal = total
                }
            } catch {
                progress = nil
                lastError = error.localizedDescription
                if (error as? SteamError)?.isAuthFailure == true { keyRejected = true }
                NSLog("Wishbar refresh failed: \(error)")
            }
        }
    }

    // MARK: - Derived stats

    func net(lastDays n: Int) -> Int {
        let cutoff = Dates.daysAgo(n - 1)
        return days.filter { $0.key >= cutoff }.values.reduce(0) { $0 + $1.net }
    }

    func history(days n: Int) -> [DayPoint] {
        (0..<n).reversed().compactMap { ago in
            let key = Dates.daysAgo(ago)
            // Steam days are UTC; plot at noon UTC so bars land on the same day in any time zone.
            guard let date = Dates.formatter.date(from: key)?.addingTimeInterval(12 * 3600) else { return nil }
            return DayPoint(date: date, net: days[key]?.net ?? 0)
        }
    }

    // MARK: - Celebration

    /// Celebrates `pendingTotal` now if the user is here; otherwise holds it
    /// (count stays put) until they come back to the computer.
    private func deliverPending() {
        guard let target = pendingTotal, !celebrating else { return }
        if let from = prefs.lastSeenTotal, isQuiet(from: from, to: target) {
            updateQuietly(to: target)
            return
        }
        if prefs.holdWhileAway && idle.isAway {
            idle.whenUserReturns { [weak self] in
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.2)) // give them a beat to look up
                    self?.deliverPending()
                }
            }
            return
        }
        pendingTotal = nil
        // Celebrate from the last recorded total, not `displayed` (a preview may have changed it).
        let from = prefs.lastSeenTotal ?? displayed ?? target
        if target > from {
            celebrate(from: from, to: target, persist: true)
        } else {
            displayed = target
            prefs.lastSeenTotal = target
        }
    }

    /// Small batches (below the user's payout minimum) that don't cross a milestone just
    /// update the count with a quiet "+N" — no sound, no waiting for the user to return.
    private func isQuiet(from: Int, to: Int) -> Bool {
        to - from < prefs.payoutMinimum
            && Milestone.crossed(from: from, to: to, alreadyCelebrated: prefs.lastMilestone, rule: prefs.milestoneRule) == nil
    }

    private func updateQuietly(to target: Int) {
        let delta = target - (prefs.lastSeenTotal ?? target)
        pendingTotal = nil
        displayed = target
        prefs.lastSeenTotal = target
        guard delta > 0 else { return }
        flashReset?.cancel()
        flash = delta
        flashReset = Task {
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            flash = nil
        }
    }

    /// Plays a sample celebration without recording anything (Settings → Preview).
    func preview(milestone: Bool) {
        let base = displayed ?? 0
        if milestone, let m = Milestone.next(after: base, rule: prefs.milestoneRule) {
            celebrate(from: m.value - 4, to: m.value, persist: false)
        } else {
            celebrate(from: base, to: base + 25, persist: false)
        }
    }

    private func celebrate(from start: Int, to end: Int, persist: Bool) {
        let delta = end - start
        guard delta > 0 else { return }
        let milestone = Milestone.crossed(from: start, to: end, alreadyCelebrated: persist ? prefs.lastMilestone : 0,
                                          rule: prefs.milestoneRule)
        if persist {
            prefs.lastSeenTotal = end
            if let milestone { prefs.lastMilestone = milestone.value }
        }
        flashReset?.cancel()
        flash = nil
        milestoneBanner = nil
        celebrating = true
        sound.masterVolume = Float(prefs.volume)

        let plan = CelebrationPlan(count: delta, jackpotAt: prefs.jackpotAt > 0 ? prefs.jackpotAt : nil)
        let finale: (sound: Sound, volume: Float)? = milestone.map {
            $0.isMajor ? (.milestoneMajor, 1.0) : (.milestone, 0.9)
        }

        Task {
            await sound.celebrate(
                plan,
                silent: !prefs.soundEnabled,
                finale: finale,
                onTick: { i in
                    // Roll the counter up in step with the ticks.
                    self.displayed = start + Int((Double(delta) * Double(i) / Double(plan.ticks)).rounded())
                    self.flash = delta
                }
            )
            celebrating = false
            displayed = end
            flash = delta
            if let milestone {
                milestoneBanner = milestone.value
                if prefs.confettiEnabled { onConfetti(milestone.isMajor) }
            }
            flashReset = Task {
                try? await Task.sleep(for: .seconds(milestone == nil ? 8 : 20))
                guard !Task.isCancelled else { return }
                flash = nil
                milestoneBanner = nil
                if !persist { displayed = prefs.lastSeenTotal ?? total }
            }
            deliverPending() // anything that arrived mid-celebration
        }
    }
}
