import Foundation

enum LiveActivityPresentation {
    /// Session progress 0…1 for lock screen / Dynamic Island.
    static func progress(remainingSeconds: Int, totalSeconds: Int) -> Double {
        let total = max(1, totalSeconds)
        let remaining = max(0, remainingSeconds)
        return min(1, max(0, 1.0 - Double(remaining) / Double(total)))
    }

    /// Glanceable status — wellness framing only.
    static func statusLine(
        isPaused: Bool,
        isRunning: Bool,
        pendingDeviceOff: Bool,
        modeStatus: String,
        modeName: String,
        isLinkReady: Bool
    ) -> String {
        // Pending off wins while paused (incomplete HW stop)
        if pendingDeviceOff, isPaused {
            return "Paused · stopping device"
        }
        if pendingDeviceOff, !isRunning {
            return "Turning device off"
        }
        // Always honest about pause — never show stale stim phase copy on Island
        if isPaused {
            // Match app: resume needs ready link
            if !isLinkReady { return "Paused · waiting for device" }
            return "Paused"
        }
        if isRunning, !isLinkReady {
            return "Reconnecting…"
        }
        if modeStatus.isEmpty {
            return modeName.isEmpty ? "In session" : modeName
        }
        return modeStatus
    }

    /// Compact Island SF Symbol — honest about power-off / link / pause / rest.
    /// Power only when pending-off is *user-visible* (paused/idle) — mid-run durable
    /// pending is reconnect, not “turning off” (matches app banner honesty).
    static func compactIconName(
        isPaused: Bool,
        isRunning: Bool,
        pendingDeviceOff: Bool,
        isLinkReady: Bool,
        isStimulationActive: Bool
    ) -> String {
        // Same rule as PendingOffPresentation.shouldShowBanner (widget has no SessionSafety)
        if claimsPendingOffChrome(isRunning: isRunning, pendingDeviceOff: pendingDeviceOff) {
            return "power"
        }
        // Link-down wins over pause so Island matches "Reconnecting…" / waiting copy
        if !isLinkReady { return "antenna.radiowaves.left.and.right" }
        if isPaused { return "pause.fill" }
        if !isStimulationActive { return "moon.zzz" }
        return "waveform.path.ecg"
    }

    /// True when Island accent should claim “turning off” (orange).
    /// Mid-run durable pending must not orange-power (session still active).
    static func claimsPendingOffChrome(
        isRunning: Bool,
        pendingDeviceOff: Bool
    ) -> Bool {
        pendingDeviceOff && !isRunning
    }

    /// Compact / minimal Island VoiceOver — prefer VM statusText; fallbacks match statusLine.
    static func compactAccessibility(
        statusText: String,
        isPaused: Bool,
        isRunning: Bool = false,
        pendingDeviceOff: Bool,
        isLinkReady: Bool = true
    ) -> String {
        if !statusText.isEmpty {
            return statusText
        }
        // Same honesty as statusLine — pass real isRunning so mid-run pending
        // does not fall into "Turning device off".
        let line = statusLine(
            isPaused: isPaused,
            isRunning: isRunning,
            pendingDeviceOff: pendingDeviceOff,
            modeStatus: "",
            modeName: "",
            isLinkReady: isLinkReady
        )
        return line == "In session" ? "Open Pulse session" : line
    }

    /// VoiceOver for remaining time on Island / lock screen.
    static func timeAccessibility(remainingSeconds: Int) -> String {
        let t = max(0, remainingSeconds)
        let m = t / 60
        let s = t % 60
        if m > 0 {
            return "\(m) minutes \(s) seconds remaining"
        }
        return "\(s) seconds remaining"
    }

    /// Zero-padded mm:ss for Island / lock screen.
    static func formatTime(_ total: Int) -> String {
        let t = max(0, total)
        return String(format: "%02d:%02d", t / 60, t % 60)
    }

    /// Glanceable LA control (pause / resume / stop). Single action per HIG.
    enum ControlAction: Equatable, Sendable {
        case pause
        case resume
        case stop
        case none
    }

    /// Which control to offer.
    /// - Resume only when paused + link ready + HW not mid-off.
    /// - Stop when paused but cannot resume (offline / stopping) — never trap Island.
    /// - Stop when running offline (mid-drop escape) — Pause only when link ready.
    /// - Stop when idle + pending off (completed linger) — re-arm HW off, never trap.
    /// - Pause while running with ready link.
    static func controlAction(
        isPaused: Bool,
        isRunning: Bool,
        pendingDeviceOff: Bool,
        isLinkReady: Bool
    ) -> ControlAction {
        if isPaused {
            if isLinkReady && !pendingDeviceOff {
                return .resume
            }
            // Offline or HW still stopping — Stop ends session (Shortcuts parity)
            return .stop
        }
        if isRunning {
            // Mid-run durable pendingDeviceOff is armed for kill-safety (PendingOff.tla),
            // not a user-requested stop; matches claimsPendingOffChrome / statusLine.
            // Mid-session link drop: one-tap end, not Pause→Stop trap.
            return isLinkReady ? .pause : .stop
        }
        // Idle / completed linger
        if pendingDeviceOff {
            // Session complete while HW still stopping — Stop re-arms off (idle Stop path)
            return .stop
        }
        return .none
    }

    /// Expanded lock-screen status when statusText empty (widget fallback).
    static func lockScreenFallback(
        isPaused: Bool,
        isRunning: Bool = false,
        pendingDeviceOff: Bool,
        isLinkReady: Bool = true
    ) -> String {
        statusLine(
            isPaused: isPaused,
            isRunning: isRunning,
            pendingDeviceOff: pendingDeviceOff,
            modeStatus: "",
            modeName: "",
            isLinkReady: isLinkReady
        )
    }

    /// Session end wall time for system-driven LA countdown (nil when frozen/paused/offline).
    /// Offline freezes the Island timer so system countdown cannot hit 00:00 while
    /// session remaining is still >0 (kill-restore soft pause / reconnect honesty).
    static func endsAt(
        remainingSeconds: Int,
        isPaused: Bool,
        isLinkReady: Bool = true,
        now: Date = Date()
    ) -> Date? {
        guard isLinkReady, !isPaused, remainingSeconds > 0 else { return nil }
        return now.addingTimeInterval(TimeInterval(remainingSeconds))
    }

    /// Whether the widget should use Text(timerInterval:) vs static formatTime.
    /// Offline freezes even if a stale endsAt leaked in.
    /// Past endsAt also freezes — process-dead ContentState must not show 00:00
    /// while remainingSeconds is still >0 (static formatTime is honest).
    static func usesLiveCountdown(
        endsAt: Date?,
        isPaused: Bool,
        isLinkReady: Bool = true,
        now: Date = Date()
    ) -> Bool {
        guard isLinkReady, !isPaused, let endsAt else { return false }
        return endsAt > now
    }

    /// Final glanceable copy when a session finishes (wellness only).
    /// Lock-screen complete copy. When hardware off is still pending, say so (Still honesty).
    static func completedStatus(modeName: String, pendingDeviceOff: Bool = false) -> String {
        let name = modeName.trimmingCharacters(in: .whitespacesAndNewlines)
        let head = name.isEmpty ? "Session complete" : "Session complete · \(name)"
        if pendingDeviceOff {
            return "\(head) · turning device off"
        }
        return head
    }

    /// How long the completed LA may linger on Lock Screen after end.
    static let completedDismissalSeconds: TimeInterval = 30
}
