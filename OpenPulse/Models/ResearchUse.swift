import Foundation

/// One research finding, and what the app does because of it.
struct ResearchUse: Equatable, Sendable {
    let finding: String
    let action: String
}

/// Why a mode's pattern looks the way it does. `ResearchUseTests` checks each claim against the engine.
struct ModeResearch: Equatable, Sendable {
    let uses: [ResearchUse]
    /// An honest limit of the evidence, shown under the rows.
    let note: String?
}

extension StimulationMode {
    /// Nil when the user controls the pattern, or when no row is true for this engine.
    var research: ModeResearch? {
        research(easePattern: .wave)
    }

    /// Pattern-aware research notes. Ease · Burst runs `HeadacheEngine` (no wave), so returns nil.
    func research(easePattern: EasePattern) -> ModeResearch? {
        switch self {
        case .stressRelief, .nausea: ModeResearch.stress
        case .sleep:                 ModeResearch.sleep
        case .focus, .learn:         ModeResearch.focus
        case .calm, .meditation:     ModeResearch.breathe
        case .painRelief:            easePattern == .wave ? ModeResearch.ease : nil
        case .headache, .custom:     nil
        }
    }
}

extension ModeResearch {
    static let stress = ModeResearch(uses: [
        ResearchUse(
            finding: "Continuous stimulation did better than on and off for the same time.",
            action: "Stress stays on, on both sides, for the full session."
        ),
        ResearchUse(
            finding: "Studies used one steady strength.",
            action: "Stress keeps your strength the same."
        ),
        ResearchUse(
            finding: "Heart rate changes came after about 10 minutes.",
            action: "The default is 6 minutes. You can choose 10."
        ),
    ], note: nil)

    static let sleep = ModeResearch(uses: [
        ResearchUse(
            finding: "Stimulation late in the night reduced deep sleep.",
            action: "Use Sleep before bed. The session ends. It never runs all night."
        ),
        ResearchUse(
            finding: "A medium strength gave the best deep sleep.",
            action: "The default strength is 5, the middle of the scale."
        ),
        ResearchUse(
            finding: "The body slows down when you fall asleep.",
            action: "The strength fades in the last part of the session."
        ),
    ], note: "The side changes and the fade are tests. No study shows that they help.")

    static let focus = ModeResearch(uses: [
        ResearchUse(
            finding: "Most focus studies used the left side.",
            action: "Focus uses only the left side."
        ),
        ResearchUse(
            finding: "30 seconds on and 30 seconds off is the usual research pattern.",
            action: "Focus uses this pattern."
        ),
        ResearchUse(
            finding: "Stimulation before a task helped more than stimulation during it.",
            action: "Use Focus before you work."
        ),
        ResearchUse(
            finding: "Too much or too little strength did not help.",
            action: "Use a strength that you can feel and that stays comfortable."
        ),
    ], note: nil)

    static let breathe = ModeResearch(uses: [
        ResearchUse(
            finding: "The body takes in stimulation better when you breathe out.",
            action: "Stimulation is off for most of the breath in. It is on through the hold and the breath out."
        ),
        ResearchUse(
            finding: "Slow breathing is well studied.",
            action: "The guide paces slow breaths, fewer than 5 each minute."
        ),
    ], note: "The breathing itself does most of the work.")

    static let ease = ModeResearch(uses: [
        ResearchUse(
            finding: "Strong but comfortable stimulation gave the most relief in studies.",
            action: "Ease has the highest default strength."
        ),
        ResearchUse(
            finding: "A steady feeling can fade as you get used to it.",
            action: "Ease moves the strength a little up and down, on a 30-second wave."
        ),
    ], note: "No study shows relief from a session this short. Studies used 30 minutes or more.")
}

/// A safety rule on the "Research and safety" screen.
struct SafetyRule: Equatable, Sendable {
    let icon: String
    let text: String
}

/// Copy for the app-wide "Research and safety" screen.
enum ResearchSafety {
    static let intro = "The device takes only a few commands: side, strength, on, and off. The app builds each mode from these."

    static let rules: [SafetyRule] = [
        SafetyRule(
            icon: "power",
            text: "When a session stops or pauses, the app keeps sending \"off\" until the device confirms it."
        ),
        SafetyRule(
            icon: "exclamationmark.shield",
            text: "If the device reports that it is on when it must be off, the app sends \"off\"."
        ),
        SafetyRule(
            icon: "battery.25percent",
            text: "A pack under \(String(format: "%.1f V", locale: Locale(identifier: "en_US_POSIX"), BLEConstants.batteryDeadVoltage)) cannot start. The app uses the official battery curve."
        ),
        SafetyRule(
            icon: "cellularbars",
            text: "A weak signal shows a warning, because a drop pauses the session."
        ),
    ]

    static let usersFinding = "People who use similar apps reported dropped sessions, untrusted battery levels, and subscriptions."

    static let usersActions = [
        "The app shows a clear link and battery status.",
        "No account, no subscription, no network.",
    ]

    static let tapper = ResearchUse(
        finding: "Left and right tappers usually run at about one beat each second.",
        action: "The tick-tock and the taps use this beat."
    )

    static let disclaimer = "For general wellness only. Not a medical device or treatment."
}
