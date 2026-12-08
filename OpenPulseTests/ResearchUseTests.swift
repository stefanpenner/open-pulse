import Foundation
import Testing
@testable import OpenPulse

/// The research copy must stay true to the code. Each claim here is checked against the engine.
@Suite("ResearchUse")
struct ResearchUseTests {
    // MARK: - Coverage

    @Test("Each primary mode explains its pattern; Custom does not")
    func coverage() {
        for mode in StimulationMode.primaryModes {
            let research = mode.research
            #expect(research != nil, "\(mode) has no research copy")
            #expect((research?.uses.count ?? 0) >= 2, "\(mode) needs at least 2 rows")
        }
        #expect(StimulationMode.custom.research == nil)
    }

    @Test("Merged modes share copy only where the engine is the same")
    func mergedModes() {
        #expect(StimulationMode.learn.research == StimulationMode.focus.research)
        #expect(StimulationMode.nausea.research == StimulationMode.stressRelief.research)
        #expect(StimulationMode.meditation.research == StimulationMode.calm.research)
        #expect(StimulationMode.headache.research == nil)
        #expect(StimulationMode.painRelief.research(easePattern: .wave) == ModeResearch.ease)
        #expect(StimulationMode.painRelief.research(easePattern: .burst) == nil)
    }

    @Test("Ease and Breathe keep their honest notes")
    func notes() {
        #expect(StimulationMode.painRelief.research?.note?.contains("No study") == true)
        #expect(StimulationMode.calm.research?.note != nil)
        #expect(StimulationMode.sleep.research?.note != nil)
    }

    @Test("All copy is simple: no semicolon, 20 words or fewer per sentence")
    func simpleEnglish() {
        for text in allCopy {
            #expect(!text.contains(";"), "semicolon: \(text)")
            for sentence in text.split(whereSeparator: { ".?!".contains($0) }) {
                let words = sentence.split(separator: " ").count
                #expect(words <= 20, "\(words) words: \(sentence)")
            }
        }
    }

    // MARK: - Claims match the engines

    @Test("Stress: on, both sides, for the full session")
    func stressContinuous() {
        let ticks = run(StimulationMode.stressRelief.makeEngine()!, seconds: 6 * 60)
        #expect(ticks.allSatisfy { $0.isStimulationActive && $0.activeChannel == .bilateral })
        #expect(StimulationMode.stressRelief.defaultDurationMinutes == 6)
        #expect(StimulationMode.stressRelief.durationPresets.contains(10))
    }

    @Test("Focus: left side only, 30 seconds on and 30 seconds off")
    func focusLeft() {
        let ticks = run(StimulationMode.focus.makeEngine()!, seconds: 6 * 60)
        #expect(ticks.allSatisfy { $0.activeChannel == .left || $0.activeChannel == .off })
        #expect(ticks.contains { $0.isStimulationActive })
        #expect(FocusEngine.onSeconds == 30)
        #expect(FocusEngine.cycleSeconds == 60)
    }

    @Test("Breathe: on through the breath out, off early in the breath in, slow pace")
    func breatheGated() {
        let ticks = run(StimulationMode.calm.makeEngine()!, seconds: BreathingCycle.calm.cycleLength * 3)
        let exhale = ticks.filter { if case .exhale = $0.breathingPhase { true } else { false } }
        let earlyInhale = ticks.filter {
            if case .inhale(let p) = $0.breathingPhase { p < 0.4 } else { false }
        }
        #expect(!exhale.isEmpty && exhale.allSatisfy(\.isStimulationActive))
        #expect(!earlyInhale.isEmpty && earlyInhale.allSatisfy { !$0.isStimulationActive })
        for cycle in [BreathingCycle.calm, BreathingCycle.meditation] {
            #expect(60.0 / Double(cycle.cycleLength) < 5)
        }
    }

    @Test("Sleep: middle strength, fades at the end, never all night")
    func sleepFades() {
        #expect(StimulationMode.sleep.defaultStrength == 5)
        let ticks = run(StimulationMode.sleep.makeEngine()!, seconds: 10 * 60, base: 6)
        let last = ticks.last?.effectiveStrength
        #expect(last != nil && last! < 6)
        #expect(BLEConstants.maxSessionMinutes <= 60)
    }

    @Test("Ease: highest default strength, small wave up and down")
    func easeWave() {
        let top = StimulationMode.primaryModes.map(\.defaultStrength).max()
        #expect(StimulationMode.painRelief.defaultStrength == top)
        let ticks = run(StimulationMode.painRelief.makeEngine()!, seconds: 180, base: 5)
        let levels = Set(ticks.suffix(60).compactMap { $0.effectiveStrength ?? 5 })
        #expect(levels.count > 1)
        #expect(levels.allSatisfy { (4...6).contains($0) })
    }

    // MARK: - App-wide screen

    @Test("Battery rule names the real dead voltage")
    func batteryRule() {
        let volts = String(format: "%.1f V", BLEConstants.batteryDeadVoltage)
        #expect(ResearchSafety.rules.contains { $0.text.contains(volts) })
    }

    @Test("Tapper beat is about one each second")
    func tapperBeat() {
        #expect((0.5...1.5).contains(BilateralTicks.beatSeconds))
    }

    @Test("Users part names the complaints and the answers")
    func usersPart() {
        #expect(ResearchSafety.usersFinding.contains("subscriptions"))
        #expect(ResearchSafety.usersActions.contains { $0.contains("No account") })
    }

    // MARK: - Helpers

    private var allCopy: [String] {
        let modes = StimulationMode.allCases.compactMap(\.research)
        let rows = modes.flatMap { $0.uses.flatMap { [$0.finding, $0.action] } + [$0.note].compactMap { $0 } }
        return rows + [ResearchSafety.intro, ResearchSafety.usersFinding, ResearchSafety.tapper.finding,
                       ResearchSafety.tapper.action, ResearchSafety.disclaimer]
            + ResearchSafety.rules.map(\.text) + ResearchSafety.usersActions
    }

    private func run(_ engine: ModeEngine, seconds: Int, base: Int = 5) -> [ModeTickResult] {
        var engine = engine
        _ = engine.start(baseStrength: base, totalDuration: seconds)
        return (1..<seconds).map { engine.tick(elapsed: $0, totalDuration: seconds, baseStrength: base) }
    }
}
