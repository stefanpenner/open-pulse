import Foundation
import Testing
@testable import OpenPulse

@Suite("SessionPersistenceStore")
struct PersistedSessionTests {
    @Test("Save, load, and clear round-trip all fields cleanly")
    func roundTrip() {
        let suite = "test.persist.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let snap = SoftStartSnapshot(enabled: true, userTakenOver: false, lastSent: 4, beginElapsed: 10)
        let session = PersistedSession(
            startDate: t0,
            totalDuration: 600,
            accumulatedPauseTime: 45,
            pauseStartDate: t0.addingTimeInterval(200),
            isPaused: true,
            modeRaw: StimulationMode.calm.rawValue,
            feelingRaw: AutonomicState.anxious.rawValue,
            strength: 6,
            breathePaceRaw: BreathePace.meditate.rawValue,
            easePatternRaw: EasePattern.wave.rawValue,
            offlineSince: t0.addingTimeInterval(150),
            lastAlive: t0.addingTimeInterval(200),
            customSoftBeginElapsed: 12,
            softSnapshot: snap,
            phaseLengthSeconds: 240,
            lastComfortStrength: 5,
            userStrengthFloor: 4,
            mindfulSegments: [.init(start: t0, end: t0.addingTimeInterval(120))],
            mindfulSegmentStart: t0.addingTimeInterval(210)
        )

        SessionPersistenceStore.save(session, to: d)
        let loaded = SessionPersistenceStore.load(from: d)
        #expect(loaded == session)

        SessionPersistenceStore.clear(from: d)
        #expect(SessionPersistenceStore.load(from: d) == nil)
        #expect(d.object(forKey: SessionPersistenceStore.Key.startDate) == nil)
        #expect(d.object(forKey: SessionPersistenceStore.Key.softSnapshot) == nil)
    }

    @Test("Load returns nil when no session start exists")
    func emptyDefaultsReturnsNil() {
        let suite = "test.persist.empty.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        #expect(SessionPersistenceStore.load(from: d) == nil)
    }

    @Test("Mindful segments drop inverted intervals on load")
    func dropsInvalidMindfulSegments() {
        let suite = "test.persist.segs.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        d.set(t0.timeIntervalSince1970, forKey: SessionPersistenceStore.Key.startDate)
        d.set(300, forKey: SessionPersistenceStore.Key.totalDuration)
        let raw: [[Double]] = [
            [t0.timeIntervalSince1970, t0.addingTimeInterval(-10).timeIntervalSince1970],
            [t0.timeIntervalSince1970, t0.addingTimeInterval(90).timeIntervalSince1970],
        ]
        d.set(try? JSONEncoder().encode(raw), forKey: SessionPersistenceStore.Key.mindfulSegments)

        let loaded = SessionPersistenceStore.load(from: d)
        #expect(loaded?.mindfulSegments.count == 1)
        #expect(loaded?.mindfulSegments.first?.end == t0.addingTimeInterval(90))
    }

    @Test("ConnectionPresentation reports Bluetooth unauthorized accessibility label")
    func bluetoothUnauthorizedA11yLabel() {
        let label = ConnectionPresentation.accessibilityLabel(
            isBluetoothUnauthorized: true,
            isBluetoothOff: false,
            isConnected: false,
            isReady: false
        )
        #expect(label == "Bluetooth permission needed")
    }
}
