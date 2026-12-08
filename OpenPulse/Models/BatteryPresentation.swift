import Foundation

/// Pure battery chip helpers (testable without UIKit / BLE).
enum BatteryPresentation {
    /// Empty pack (0%) — distinct from low for VO honesty.
    static func isEmpty(percent: Int) -> Bool {
        percent <= 0
    }

    /// Warn at or below this percent.
    static let lowBatteryThresholdPercent = 15

    /// Low warn unless we *know* the pack is charging (`true` suppresses; `nil`/false still warn).
    static func isLow(
        percent: Int,
        isCharging: Bool?,
        threshold: Int = lowBatteryThresholdPercent
    ) -> Bool {
        guard isCharging != true else { return false }
        return percent <= threshold
    }

    /// Seconds after link-ready to await first battery reading before allowing Start on nil.
    /// Escape so mute UART never bricks Start forever.
    static let unknownGraceSeconds: TimeInterval = 2.0

    /// Block new sessions when pack is empty and not charging.
    /// - Unconfirmed sample (stale cache after reconnect): treat as unknown during grace.
    /// - Cached empty still blocks even when unconfirmed (honest).
    /// - After grace, unconfirmed non-empty allows Start (mute UART cannot brick).
    static func blocksStart(
        percent: Int?,
        isCharging: Bool?,
        sampleConfirmed: Bool = true,
        secondsSinceReady: TimeInterval? = nil,
        graceSeconds: TimeInterval = unknownGraceSeconds
    ) -> Bool {
        if isCharging == true { return false }
        // Cached / live empty always blocks when not charging
        if let pct = percent, isEmpty(percent: pct) {
            return true
        }
        if sampleConfirmed {
            // Confirmed non-empty or confirmed nil (rare) — only nil needs grace
            if percent != nil { return false }
            guard let elapsed = secondsSinceReady else { return false }
            return elapsed < graceSeconds
        }
        // Unconfirmed: await fresh Q during grace (stale % must not skip gate)
        guard let elapsed = secondsSinceReady else { return false }
        return elapsed < graceSeconds
    }

    /// Idle hint for a low pack that can still start. Empty blocks start instead.
    static func startHint(percent: Int?, isCharging: Bool?) -> String? {
        guard let pct = percent, !isEmpty(percent: pct), isLow(percent: pct, isCharging: isCharging) else {
            return nil
        }
        return "Battery \(pct)%. Charge soon."
    }

    /// Start-gate copy when empty pack or mid-read blocks a session.
    static let startBlockedEmptyCopy = "Charge your Pulsetto"
    static let startBlockedReadingCopy = "Checking battery…"

    /// User-facing Start block reason (nil when not blocked by battery).
    static func startBlockedReason(
        percent: Int?,
        isCharging: Bool?,
        sampleConfirmed: Bool = true,
        secondsSinceReady: TimeInterval? = nil,
        graceSeconds: TimeInterval = unknownGraceSeconds
    ) -> String? {
        guard blocksStart(
            percent: percent,
            isCharging: isCharging,
            sampleConfirmed: sampleConfirmed,
            secondsSinceReady: secondsSinceReady,
            graceSeconds: graceSeconds
        ) else { return nil }
        // Empty (cached or live) — charge copy takes priority
        if let pct = percent, isEmpty(percent: pct) {
            return startBlockedEmptyCopy
        }
        // Unconfirmed or nil — still reading
        return startBlockedReadingCopy
    }

    static func accessibilityLabel(
        percent: Int,
        isCharging: Bool?,
        isLow: Bool,
        sampleConfirmed: Bool = true
    ) -> String {
        var parts: [String] = []
        let pct = max(0, min(100, percent))
        if isEmpty(percent: pct) { parts.append("Battery empty") }
        else if isLow { parts.append("Battery low") }
        else { parts.append("Battery") }
        parts.append("\(pct) percent")
        if !sampleConfirmed { parts.append("last known") }
        if isCharging == true { parts.append("charging") }
        return parts.joined(separator: ", ")
    }

    /// Chip text — appends "· last" when sample is unconfirmed after reconnect.
    static func chipText(percent: Int, sampleConfirmed: Bool) -> String {
        let pct = max(0, min(100, percent))
        if sampleConfirmed { return "\(pct)%" }
        return "\(pct)% · last"
    }

    static func iconName(percent: Int) -> String {
        switch max(0, min(100, percent)) {
        case 0..<13: "battery.0percent"
        case 13..<38: "battery.25percent"
        case 38..<63: "battery.50percent"
        case 63..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}
