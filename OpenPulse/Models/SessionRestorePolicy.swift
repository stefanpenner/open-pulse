import Foundation

/// Mid-session link-drop safety (surprise re-stim prevention).
enum SessionLinkSafety {
    /// After this long offline while running, auto-pause + durable HW off.
    /// Short BLE blips still soft-reconnect without pause.
    static let offlineAutoPauseSeconds: TimeInterval = 90

    /// True when a running session has been offline long enough to pause for comfort/safety.
    static func shouldAutoPause(
        isRunning: Bool,
        isLinkReady: Bool,
        secondsOffline: TimeInterval?
    ) -> Bool {
        guard isRunning, !isLinkReady, let elapsed = secondsOffline else { return false }
        return elapsed >= offlineAutoPauseSeconds
    }

    /// What a ready edge does after a drop.
    /// A long gap pauses at the freeze instant. A short blip resumes.
    enum ReadyAfterDrop: Equatable {
        case resume
        case pause(freeze: Date)
    }

    static func readyAfterDrop(
        isRunning: Bool,
        offlineSince: Date?,
        now: Date
    ) -> ReadyAfterDrop {
        guard isRunning, let offlineSince else { return .resume }
        let seconds = now.timeIntervalSince(offlineSince)
        guard seconds >= offlineAutoPauseSeconds else { return .resume }
        return .pause(freeze: autoPauseFreezeDate(offlineSince: offlineSince))
    }

    /// Remaining sleep until auto-pause (0 if already past threshold).
    /// Use after process restore so we don't wait a full 90s again.
    static func remainingAutoPauseDelay(
        secondsOffline: TimeInterval?,
        limit: TimeInterval = offlineAutoPauseSeconds
    ) -> TimeInterval {
        guard let elapsed = secondsOffline else { return limit }
        return max(0, limit - elapsed)
    }

    /// Wall time when auto-pause freezes the session clock.
    /// Live wake and kill restore both use this instant.
    /// A late timer must not count time after the threshold as practice.
    static func autoPauseFreezeDate(
        offlineSince: Date,
        limit: TimeInterval = offlineAutoPauseSeconds
    ) -> Date {
        offlineSince.addingTimeInterval(limit)
    }
}

/// Pure policy for LA endsAt → session complete ordering (Still honesty).
enum LiveActivityEndPolicy {
    /// After complete hook: end LA only when session confirms complete (or unbound).
    /// Never end-before-confirm (that shows "Session complete" while stim may continue).
    /// - Parameter sessionConfirmedComplete: bridge/VM says session ended (or unbound cold path).
    static func shouldEndAsCompleted(
        activityStillCurrent: Bool,
        sessionConfirmedComplete: Bool
    ) -> Bool {
        activityStillCurrent && sessionConfirmedComplete
    }

    /// Active practice seconds (pause wall-time excluded).
    static func activeElapsedSeconds(
        now: Date,
        start: Date,
        accumulatedPause: TimeInterval,
        pauseStart: Date?,
        isPaused: Bool = false
    ) -> TimeInterval {
        var pause = max(0, accumulatedPause)
        if let pauseStart {
            pause += max(0, now.timeIntervalSince(pauseStart))
        } else if isPaused {
            // Stamp missing: do not invent past pause; open segment starts at now → +0
            // Combined with shouldConfirmUnboundComplete refuse-when-paused-unstamped.
            pause += 0
        }
        return max(0, now.timeIntervalSince(start) - pause)
    }

    /// True when wall-clock active time meets planned duration (Island endsAt honesty).
    static func shouldCompleteSession(
        now: Date,
        start: Date?,
        totalDurationSeconds: Int,
        accumulatedPause: TimeInterval = 0,
        pauseStart: Date? = nil,
        isPaused: Bool = false
    ) -> Bool {
        guard let start, totalDurationSeconds > 0 else { return false }
        return activeElapsedSeconds(
            now: now,
            start: start,
            accumulatedPause: accumulatedPause,
            pauseStart: pauseStart,
            isPaused: isPaused
        ) >= Double(totalDurationSeconds)
    }

    /// Open-pause start for wall math (matches kill-restore offline freeze).
    static func resolveOpenPauseStart(
        now: Date,
        pauseStart: Date?,
        offlineSince: Date?,
        offlineAutoPauseLimit: TimeInterval = SessionLinkSafety.offlineAutoPauseSeconds
    ) -> Date? {
        if let pauseStart { return pauseStart }
        guard let offlineSince else { return nil }
        let freeze = SessionLinkSafety.autoPauseFreezeDate(
            offlineSince: offlineSince,
            limit: offlineAutoPauseLimit
        )
        // Only apply freeze once threshold has been reached
        guard now >= freeze else { return nil }
        return freeze
    }

    /// Unbound cold path at LA endsAt: claim complete only if no live session
    /// or the persisted session’s wall clock is already past planned end.
    static func shouldConfirmUnboundComplete(
        now: Date,
        persistedStart: Date?,
        totalDurationSeconds: Int,
        accumulatedPause: TimeInterval = 0,
        pauseStart: Date? = nil,
        isPaused: Bool = false,
        offlineSince: Date? = nil,
        lastAlive: Date? = nil
    ) -> Bool {
        guard persistedStart != nil, totalDurationSeconds > 0 else {
            // No durable session — safe to dismiss LA
            return true
        }
        var openPause = resolveOpenPauseStart(
            now: now,
            pauseStart: pauseStart,
            offlineSince: offlineSince
        )
        // Match SessionRestorePolicy jetsam freeze: no offlineSince + stale lastAlive → frozen at lastAlive
        if !isPaused, openPause == nil, offlineSince == nil, let lastAlive,
           now.timeIntervalSince(lastAlive) >= SessionLinkSafety.offlineAutoPauseSeconds {
            openPause = lastAlive
        }
        if isPaused, openPause == nil {
            return false
        }
        return shouldCompleteSession(
            now: now,
            start: persistedStart,
            totalDurationSeconds: totalDurationSeconds,
            accumulatedPause: accumulatedPause,
            pauseStart: openPause,
            isPaused: isPaused || openPause != nil
        )
    }
}

/// Pure kill-restore remaining / finalize decision (wall + offline freeze honesty).
enum SessionRestorePolicy {
    struct Outcome: Equatable, Sendable {
        var remainingSeconds: Int
        /// Open pause stamp to apply (disk, offline freeze, or `now` for unstamped).
        var openPauseStart: Date?
        var shouldFinalizeExpired: Bool
        var treatAsPaused: Bool
    }

    /// Resolve remaining after process death.
    /// - Long offline → auto-paused at freeze date (not drop time).
    /// - Jetsam with no offline stamp → freeze at lastAlive (do not burn dead wall).
    /// - Paused without stamp → never false-complete; keep paused with floor remaining ≥ 1.
    static func resolve(
        now: Date,
        start: Date,
        totalDurationSeconds: Int,
        accumulatedPause: TimeInterval,
        diskPaused: Bool,
        diskPauseStart: Date?,
        offlineSince: Date?,
        lastAlive: Date? = nil
    ) -> Outcome {
        guard totalDurationSeconds > 0 else {
            return Outcome(
                remainingSeconds: 0,
                openPauseStart: nil,
                shouldFinalizeExpired: true,
                treatAsPaused: false
            )
        }

        var treatPaused = diskPaused
        var openPause = diskPauseStart

        // Mid-run offline past threshold → same as live auto-pause freeze
        if !treatPaused, let offlineSince {
            let offlineSeconds = now.timeIntervalSince(offlineSince)
            if SessionLinkSafety.shouldAutoPause(
                isRunning: true,
                isLinkReady: false,
                secondsOffline: offlineSeconds
            ) {
                treatPaused = true
                openPause = SessionLinkSafety.autoPauseFreezeDate(offlineSince: offlineSince)
            }
        }

        // Process death while still "running" with no offlineSince (jetsam / force quit).
        // Do not count wall after last known alive tick as practice.
        if !treatPaused, offlineSince == nil, let lastAlive {
            let gap = now.timeIntervalSince(lastAlive)
            if gap >= SessionLinkSafety.offlineAutoPauseSeconds {
                treatPaused = true
                // Freeze remaining at lastAlive (not lastAlive+90 — no stim after death known)
                openPause = lastAlive
            }
        }

        if treatPaused {
            // Unstamped pause (no disk pauseStart and no offline freeze): refuse finalize
            if openPause == nil {
                let active = LiveActivityEndPolicy.activeElapsedSeconds(
                    now: now,
                    start: start,
                    accumulatedPause: accumulatedPause,
                    pauseStart: nil,
                    isPaused: false
                )
                let rem = max(0, totalDurationSeconds - Int(active))
                return Outcome(
                    remainingSeconds: max(1, rem == 0 ? 1 : rem),
                    openPauseStart: now,
                    shouldFinalizeExpired: false,
                    treatAsPaused: true
                )
            }
            let active = LiveActivityEndPolicy.activeElapsedSeconds(
                now: now,
                start: start,
                accumulatedPause: accumulatedPause,
                pauseStart: openPause,
                isPaused: true
            )
            let rem = max(0, totalDurationSeconds - Int(active))
            if rem <= 0 {
                return Outcome(
                    remainingSeconds: 0,
                    openPauseStart: openPause,
                    shouldFinalizeExpired: true,
                    treatAsPaused: true
                )
            }
            return Outcome(
                remainingSeconds: rem,
                openPauseStart: openPause,
                shouldFinalizeExpired: false,
                treatAsPaused: true
            )
        }

        // Still running (short offline blip possible)
        let active = LiveActivityEndPolicy.activeElapsedSeconds(
            now: now,
            start: start,
            accumulatedPause: accumulatedPause,
            pauseStart: nil,
            isPaused: false
        )
        let rem = max(0, totalDurationSeconds - Int(active))
        if rem <= 0 {
            return Outcome(
                remainingSeconds: 0,
                openPauseStart: nil,
                shouldFinalizeExpired: true,
                treatAsPaused: false
            )
        }
        return Outcome(
            remainingSeconds: rem,
            openPauseStart: nil,
            shouldFinalizeExpired: false,
            treatAsPaused: false
        )
    }
}

/// Cold-launch / BG / BLE-restore path: durable HW-off before any session reprogram.
enum PendingOffPolicy {
    /// Flush deactivate when pending and link ready — even with no active session.
    static func shouldFlushOnReady(
        pendingDeactivate: Bool,
        isLinkReady: Bool,
        isRunning: Bool
    ) -> Bool {
        pendingDeactivate && isLinkReady && !isRunning
    }

    /// After process death + BLE restore: prefer safety off over mid-session reprogram
    /// when durable pending-off is set and the session is not actively running.
    static func shouldPreferOffOnRestore(
        pendingDeactivate: Bool,
        isRunning: Bool
    ) -> Bool {
        pendingDeactivate && !isRunning
    }
}
