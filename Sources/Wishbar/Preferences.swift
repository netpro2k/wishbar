import AppKit
import Foundation
import Observation

/// User settings, persisted in UserDefaults. (The API key lives in the Keychain.)
@MainActor @Observable
final class Preferences {
    @ObservationIgnored private let defaults: UserDefaults

    /// Steam app ID to track. nil until the user sets it up.
    var appID: Int? { didSet { defaults.set(appID, forKey: "appID") } }
    var pollMinutes: Int { didSet { defaults.set(pollMinutes, forKey: "pollMinutes") } }
    var soundEnabled: Bool { didSet { defaults.set(soundEnabled, forKey: "soundEnabled") } }
    var volume: Double { didSet { defaults.set(volume, forKey: "volume") } }
    /// Batches smaller than this update the count quietly (no sound or roll-up).
    var payoutMinimum: Int { didSet { defaults.set(payoutMinimum, forKey: "payoutMinimum") } }
    /// Batch size that ends in a jackpot; 0 = never.
    var jackpotAt: Int { didSet { defaults.set(jackpotAt, forKey: "jackpotAt") } }
    var milestoneMode: MilestoneRule.Mode { didSet { defaults.set(milestoneMode.rawValue, forKey: "milestoneMode") } }
    var milestoneStart: Int { didSet { defaults.set(milestoneStart, forKey: "milestoneStart") } }
    var confettiEnabled: Bool { didSet { defaults.set(confettiEnabled, forKey: "confettiEnabled") } }
    /// Hold celebrations while the user is away and play them when they return.
    var holdWhileAway: Bool { didSet { defaults.set(holdWhileAway, forKey: "holdWhileAway") } }

    static let pollChoices = [5, 10, 15, 30, 60]
    static let payoutChoices = [1, 2, 3, 5, 10, 25, 50, 100]
    static let jackpotChoices = [5, 10, 25, 50, 100, 250, 500, 0]

    var milestoneRule: MilestoneRule { MilestoneRule(mode: milestoneMode, start: milestoneStart) }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            "pollMinutes": 15,
            "soundEnabled": true,
            "volume": 0.8,
            "payoutMinimum": 1,
            "jackpotAt": 10,
            "milestoneMode": MilestoneRule.Mode.all.rawValue,
            "milestoneStart": 100,
            "confettiEnabled": true,
            "holdWhileAway": true,
        ])
        appID = defaults.object(forKey: "appID") as? Int
        pollMinutes = defaults.integer(forKey: "pollMinutes")
        soundEnabled = defaults.bool(forKey: "soundEnabled")
        volume = defaults.double(forKey: "volume")
        payoutMinimum = max(1, defaults.integer(forKey: "payoutMinimum"))
        jackpotAt = defaults.integer(forKey: "jackpotAt")
        milestoneMode = MilestoneRule.Mode(rawValue: defaults.string(forKey: "milestoneMode") ?? "") ?? .all
        milestoneStart = defaults.integer(forKey: "milestoneStart")
        confettiEnabled = defaults.bool(forKey: "confettiEnabled")
        holdWhileAway = defaults.bool(forKey: "holdWhileAway")
    }

    // Celebration bookkeeping (not user-facing settings).

    /// Last total that was celebrated, so a relaunch still celebrates what came in meanwhile.
    var lastSeenTotal: Int? {
        get { defaults.object(forKey: "lastSeenTotal") as? Int }
        set { defaults.set(newValue, forKey: "lastSeenTotal") }
    }

    /// Highest milestone already celebrated, so dips and recoveries don't repeat it.
    var lastMilestone: Int {
        get { defaults.object(forKey: "lastMilestone") as? Int ?? Milestone.highest(atOrBelow: lastSeenTotal ?? 0) }
        set { defaults.set(newValue, forKey: "lastMilestone") }
    }

    func resetProgress() {
        defaults.removeObject(forKey: "lastSeenTotal")
        defaults.removeObject(forKey: "lastMilestone")
    }
}

enum Links {
    static func wishlistReport(_ appID: Int) -> URL { URL(string: "https://partner.steampowered.com/app/wishlist/\(appID)/")! }
    static func storePage(_ appID: Int) -> URL { URL(string: "https://store.steampowered.com/app/\(appID)/")! }
    static let financialKeyHelp = URL(string: "https://partner.steamgames.com/doc/webapi/IPartnerFinancialsService")!
    /// UTM-tagged so Steamworks UTM Analytics can attribute visits and wishlists from Wishbar.
    /// Opened in the browser: steam:// links carry no UTM.
    static let looseEnds = URL(string: "https://store.steampowered.com/app/5691830/Loose_Ends_A_Space_Station_Wiring_Game/?utm_source=wishbar&utm_medium=app&utm_campaign=about")!
    static let repo = URL(string: "https://github.com/netpro2k/wishbar")!

    /// Opens a store page in the Steam client when it's installed, otherwise in the browser.
    static func openInSteam(_ appID: Int) {
        let steam = URL(string: "steam://store/\(appID)")!
        if NSWorkspace.shared.urlForApplication(toOpen: steam) != nil {
            NSWorkspace.shared.open(steam)
        } else {
            NSWorkspace.shared.open(storePage(appID))
        }
    }
}
