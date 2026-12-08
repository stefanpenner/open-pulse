import Foundation

/// Single source of truth for durable active-session persistence keys and typed load/save.
/// Shared by `SessionViewModel` and `SessionActionBridge` (zero raw key duplication).
struct PersistedSession: Equatable, Sendable {
    var startDate: Date
    var totalDuration: Int
    var accumulatedPauseTime: TimeInterval
    var pauseStartDate: Date?
    var isPaused: Bool
    var modeRaw: String
    var feelingRaw: String?
    var strength: Int
    var breathePaceRaw: String?
    var easePatternRaw: String?
    var offlineSince: Date?
    var lastAlive: Date?
    var customSoftBeginElapsed: Int?
    var softSnapshot: SoftStartSnapshot?
    var phaseLengthSeconds: Int?
    var lastComfortStrength: Int?
    var userStrengthFloor: Int?
    var mindfulSegments: [MindfulSegment]
    var mindfulSegmentStart: Date?

    struct MindfulSegment: Equatable, Sendable {
        var start: Date
        var end: Date
    }
}

enum SessionPersistenceStore {
    enum Key {
        static let startDate = "session.startDate"
        static let totalDuration = "session.totalDuration"
        static let pauseTime = "session.accumulatedPauseTime"
        static let pauseStartDate = "session.pauseStartDate"
        static let isPaused = "session.isPaused"
        static let mode = "session.mode"
        static let feeling = "session.feeling"
        static let strength = "session.strength"
        static let breathePace = "session.breathePace"
        static let easePattern = "session.easePattern"
        static let phaseLengthSeconds = "session.phaseLengthSeconds"
        static let lastComfortStrength = "session.lastComfortStrength"
        static let userStrengthFloor = "session.userStrengthFloor"
        static let mindfulSegments = "session.mindfulSegments"
        static let mindfulSegmentStart = "session.mindfulSegmentStart"
        static let customSoftBeginElapsed = "session.customSoftBeginElapsed"
        static let softSnapshot = "session.softSnapshot"
        static let offlineSince = "session.offlineSince"
        static let lastAlive = "session.lastAlive"

        static let all: [String] = [
            startDate, totalDuration, pauseTime, pauseStartDate, isPaused,
            mode, feeling, strength, breathePace, easePattern,
            customSoftBeginElapsed, softSnapshot,
            phaseLengthSeconds, lastComfortStrength, userStrengthFloor,
            mindfulSegments, mindfulSegmentStart,
            offlineSince, lastAlive,
        ]
    }

    static func load(from defaults: UserDefaults) -> PersistedSession? {
        guard let startTimestamp = defaults.object(forKey: Key.startDate) as? TimeInterval else {
            return nil
        }
        let totalDuration = defaults.integer(forKey: Key.totalDuration)
        let phaseLen = defaults.integer(forKey: Key.phaseLengthSeconds)
        let comfort = defaults.integer(forKey: Key.lastComfortStrength)
        let pin = defaults.integer(forKey: Key.userStrengthFloor)

        let softSnap: SoftStartSnapshot? = defaults.data(forKey: Key.softSnapshot)
            .flatMap { try? JSONDecoder().decode(SoftStartSnapshot.self, from: $0) }

        let segments: [PersistedSession.MindfulSegment] = {
            guard let data = defaults.data(forKey: Key.mindfulSegments),
                  let raw = try? JSONDecoder().decode([[Double]].self, from: data) else {
                return []
            }
            return raw.compactMap { pair in
                guard pair.count == 2 else { return nil }
                let s = Date(timeIntervalSince1970: pair[0])
                let e = Date(timeIntervalSince1970: pair[1])
                guard e > s else { return nil }
                return PersistedSession.MindfulSegment(start: s, end: e)
            }
        }()

        let customSoftBegin: Int? = defaults.object(forKey: Key.customSoftBeginElapsed) != nil
            ? defaults.integer(forKey: Key.customSoftBeginElapsed)
            : nil

        return PersistedSession(
            startDate: Date(timeIntervalSince1970: startTimestamp),
            totalDuration: totalDuration,
            accumulatedPauseTime: defaults.double(forKey: Key.pauseTime),
            pauseStartDate: storedDate(defaults, key: Key.pauseStartDate),
            isPaused: defaults.bool(forKey: Key.isPaused),
            modeRaw: defaults.string(forKey: Key.mode) ?? StimulationMode.stressRelief.rawValue,
            feelingRaw: defaults.string(forKey: Key.feeling),
            strength: defaults.integer(forKey: Key.strength),
            breathePaceRaw: defaults.string(forKey: Key.breathePace),
            easePatternRaw: defaults.string(forKey: Key.easePattern),
            offlineSince: storedDate(defaults, key: Key.offlineSince),
            lastAlive: storedDate(defaults, key: Key.lastAlive),
            customSoftBeginElapsed: customSoftBegin,
            softSnapshot: softSnap,
            phaseLengthSeconds: phaseLen > 0 ? phaseLen : nil,
            lastComfortStrength: comfort > 0 ? comfort : nil,
            userStrengthFloor: pin > 0 ? pin : nil,
            mindfulSegments: segments,
            mindfulSegmentStart: storedDate(defaults, key: Key.mindfulSegmentStart)
        )
    }

    static func save(_ session: PersistedSession, to defaults: UserDefaults) {
        defaults.set(session.startDate.timeIntervalSince1970, forKey: Key.startDate)
        defaults.set(session.totalDuration, forKey: Key.totalDuration)
        defaults.set(session.accumulatedPauseTime, forKey: Key.pauseTime)
        setDate(session.pauseStartDate, key: Key.pauseStartDate, defaults: defaults)
        defaults.set(session.isPaused, forKey: Key.isPaused)
        defaults.set(session.modeRaw, forKey: Key.mode)
        if let feelingRaw = session.feelingRaw {
            defaults.set(feelingRaw, forKey: Key.feeling)
        } else {
            defaults.removeObject(forKey: Key.feeling)
        }
        defaults.set(session.strength, forKey: Key.strength)
        if let paceRaw = session.breathePaceRaw {
            defaults.set(paceRaw, forKey: Key.breathePace)
        } else {
            defaults.removeObject(forKey: Key.breathePace)
        }
        if let patternRaw = session.easePatternRaw {
            defaults.set(patternRaw, forKey: Key.easePattern)
        } else {
            defaults.removeObject(forKey: Key.easePattern)
        }
        setDate(session.offlineSince, key: Key.offlineSince, defaults: defaults)
        setDate(session.lastAlive, key: Key.lastAlive, defaults: defaults)

        if let softBegin = session.customSoftBeginElapsed {
            defaults.set(softBegin, forKey: Key.customSoftBeginElapsed)
        } else {
            defaults.removeObject(forKey: Key.customSoftBeginElapsed)
        }

        if let snap = session.softSnapshot,
           let data = try? JSONEncoder().encode(snap) {
            defaults.set(data, forKey: Key.softSnapshot)
        } else {
            defaults.removeObject(forKey: Key.softSnapshot)
        }

        setOptionalPositiveInt(session.phaseLengthSeconds, key: Key.phaseLengthSeconds, defaults: defaults)
        setOptionalPositiveInt(session.lastComfortStrength, key: Key.lastComfortStrength, defaults: defaults)
        setOptionalPositiveInt(session.userStrengthFloor, key: Key.userStrengthFloor, defaults: defaults)

        saveMindfulSegments(session.mindfulSegments, openStart: session.mindfulSegmentStart, to: defaults)
    }

    static func saveMindfulSegments(
        _ segments: [PersistedSession.MindfulSegment],
        openStart: Date?,
        to defaults: UserDefaults
    ) {
        let segs: [[Double]] = segments.map {
            [$0.start.timeIntervalSince1970, $0.end.timeIntervalSince1970]
        }
        if let data = try? JSONEncoder().encode(segs) {
            defaults.set(data, forKey: Key.mindfulSegments)
        }
        setDate(openStart, key: Key.mindfulSegmentStart, defaults: defaults)
    }

    static func clear(from defaults: UserDefaults) {
        for key in Key.all {
            defaults.removeObject(forKey: key)
        }
    }

    private static func storedDate(_ defaults: UserDefaults, key: String) -> Date? {
        (defaults.object(forKey: key) as? TimeInterval)
            .map { Date(timeIntervalSince1970: $0) }
    }

    private static func setDate(_ date: Date?, key: String, defaults: UserDefaults) {
        if let date {
            defaults.set(date.timeIntervalSince1970, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private static func setOptionalPositiveInt(_ value: Int?, key: String, defaults: UserDefaults) {
        if let value, value > 0 {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}
