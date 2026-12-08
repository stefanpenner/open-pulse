import Foundation

/// Privacy / trust copy (unit-tested — wellness framing, no medical claims).
enum PrivacyTrustCopy {
    /// One-line brand promise on Settings sheet.
    static let nothingLeavesPhone = "Nothing leaves this phone."

    static let privateByDesign =
        "Private by design — no accounts, no cloud, no tracking."
}

/// Pure intensity 1…9 policy (device UART range). One-hand / Island nudge safe.
/// Shared by app + widget extension without CoreBluetooth dependencies.
enum StrengthPresentation {
    static let minLevel = 1
    static let maxLevel = 9

    static func clamp(_ value: Int) -> Int {
        max(minLevel, min(maxLevel, value))
    }

    /// Apply delta and clamp (Shortcuts / Island ±).
    static func nudge(_ current: Int, by delta: Int) -> Int {
        clamp(current + delta)
    }

    static func canIncrease(_ current: Int) -> Bool {
        clamp(current) < maxLevel
    }

    static func canDecrease(_ current: Int) -> Bool {
        clamp(current) > minLevel
    }

    /// Island / Lock Screen: offer ± when a session is live (running or paused).
    /// Offline still OK — model updates for next reprogram (no surprise auto-start).
    static func showsLiveActivityNudge(isPaused: Bool, remainingSeconds: Int) -> Bool {
        isPaused || remainingSeconds > 0
    }
}
