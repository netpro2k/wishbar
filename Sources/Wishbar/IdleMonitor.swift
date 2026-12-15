import AppKit
import CoreGraphics

/// Decides whether the user is at the computer, and notifies when they come back.
///
/// "Away" means any of: no mouse/keyboard input for `idleThreshold`, screen locked,
/// displays asleep, or screensaver running. Input idle time comes from
/// CGEventSource, which needs no Accessibility permission.
@MainActor
final class IdleMonitor {
    var idleThreshold: TimeInterval = 120

    private var screensAsleep = false
    private var screensaverRunning = false
    private var onReturn: (() -> Void)?
    private var pollTimer: Timer?
    private var observers: [NSObjectProtocol] = []

    init() {
        let ws = NSWorkspace.shared.notificationCenter
        observers.append(ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensAsleep = true }
        })
        observers.append(ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensAsleep = false }
        })
        let dnc = DistributedNotificationCenter.default()
        observers.append(dnc.addObserver(forName: .init("com.apple.screensaver.didstart"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensaverRunning = true }
        })
        observers.append(dnc.addObserver(forName: .init("com.apple.screensaver.didstop"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensaverRunning = false }
        })
    }

    /// Seconds since the last keyboard/mouse/trackpad event in this login session.
    var secondsSinceInput: TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    var isScreenLocked: Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (dict["CGSSessionScreenIsLocked"] as? Bool) ?? false
    }

    /// Screen can't be seen/heard in context right now, regardless of input.
    private var screenUnavailable: Bool { screensAsleep || screensaverRunning || isScreenLocked }

    var isAway: Bool { screenUnavailable || secondsSinceInput > idleThreshold }

    /// Calls `handler` once the user is clearly back: screen awake and unlocked,
    /// and fresh input within the last couple of seconds. Replaces any earlier handler.
    /// With `requireIdleFirst`, the user must first go idle for that many seconds (for testing).
    func whenUserReturns(requireIdleFirst: TimeInterval? = nil, _ handler: @escaping () -> Void) {
        onReturn = handler
        var needIdle = requireIdleFirst
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let n = needIdle {
                    if self.secondsSinceInput >= n { needIdle = nil }
                    return
                }
                guard !self.screenUnavailable, self.secondsSinceInput < 2 else { return }
                self.pollTimer?.invalidate()
                self.pollTimer = nil
                let h = self.onReturn
                self.onReturn = nil
                h?()
            }
        }
    }

    var isWaiting: Bool { onReturn != nil }
}
