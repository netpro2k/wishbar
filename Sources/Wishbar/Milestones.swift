import Foundation

/// Milestones: 100, 150, 200, 250, 300, 400, 500, 750, then the same steps ×10, ×100, …
/// (1,000, 1,500, 2,000, 2,500, 3,000, 4,000, 5,000, 7,500, 10,000, …).
/// 1×, 2.5× and 5× of each power of ten are "major" (100, 250, 500, 1,000, 2,500, 5,000, …).
/// Which milestones the user wants celebrated.
struct MilestoneRule: Equatable {
    enum Mode: String, CaseIterable {
        case all, major, off
    }
    var mode: Mode = .all
    /// Smallest milestone to celebrate.
    var start = 100

    static let `default` = MilestoneRule()
    static let startChoices = [100, 250, 500, 1000, 2500, 5000, 10000]

    func allows(_ m: Milestone) -> Bool {
        mode != .off && m.value >= start && (mode == .all || m.isMajor)
    }
}

struct Milestone: Equatable {
    let value: Int
    let isMajor: Bool

    private static let steps: [(mult: Double, major: Bool)] = [
        (1, true), (1.5, false), (2, false), (2.5, true), (3, false), (4, false), (5, true), (7.5, false),
    ]

    /// All milestones in (lower, upper] that `rule` allows, ascending.
    static func between(_ lower: Int, _ upper: Int, rule: MilestoneRule = .default) -> [Milestone] {
        guard upper > lower else { return [] }
        var out: [Milestone] = []
        var scale = 100.0
        while Int(scale) <= upper {
            for s in steps {
                let v = Int(s.mult * scale)
                let m = Milestone(value: v, isMajor: s.major)
                if v > lower && v <= upper && rule.allows(m) { out.append(m) }
            }
            scale *= 10
        }
        return out
    }

    /// The biggest milestone reached when the count goes from `start` to `end`,
    /// ignoring anything at or below `alreadyCelebrated`.
    static func crossed(from start: Int, to end: Int, alreadyCelebrated: Int = 0,
                        rule: MilestoneRule = .default) -> Milestone? {
        between(max(start, alreadyCelebrated), end, rule: rule).last
    }

    static func highest(atOrBelow n: Int, rule: MilestoneRule = .default) -> Int {
        between(0, n, rule: rule).last?.value ?? 0
    }

    static func next(after n: Int, rule: MilestoneRule = .default) -> Milestone? {
        guard rule.mode != .off else { return nil }
        // Major-only steps can be up to 2.5× apart; also reach a high starting point.
        return between(n, max(n * 3, rule.start, 200), rule: rule).first
    }
}
