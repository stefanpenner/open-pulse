import AVFoundation
import CoreHaptics
import Foundation

// MARK: - Testable seam

@MainActor
protocol SessionAmbientAudioPlaying: AnyObject {
    var isPlaying: Bool { get }
    func sync(
        sound: Bool,
        haptics: Bool,
        joyCon: Bool,
        isRunning: Bool,
        isPaused: Bool,
        isInBackground: Bool
    )
    func stop(fade: Bool)
    /// Which Joy-Con plays which side. Empty when none is found or the setting is off.
    var joyConPlan: JoyConTapper.Plan { get }
    /// Every Joy-Con iOS shows, even one that cannot tap.
    var joyConFound: JoyConTapper.Plan { get }
    /// Watch for Joy-Cons while the pairing card shows, even with no session.
    func setJoyConPreview(_ on: Bool)
    /// One tap left, then one tap right. Ignored while a session plays.
    func testJoyConTaps()
    var onJoyConPlanChange: (@MainActor (JoyConTapper.Plan) -> Void)? { get set }
    var onPlayingChange: (@MainActor () -> Void)? { get set }
}

/// The session tapper: a soft left/right tick-tock sound, haptic taps, or both, on one beat.
/// Privacy-first: local synth only, no file, no network.
@MainActor
final class SessionAmbientAudio: NSObject, SessionAmbientAudioPlaying {
    private struct Outputs: Equatable {
        let sound: Bool
        /// Sides the phone taps.
        let phoneSides: Set<BilateralTicks.Side>
        /// Sides the Joy-Cons tap.
        let joyCons: JoyConTapper.Plan
    }

    private struct Request {
        let sound: Bool
        let haptics: Bool
        let joyCon: Bool
        let isRunning: Bool
        let isPaused: Bool
        let isInBackground: Bool
    }

    private final class ObserverBag: @unchecked Sendable {
        var tokens: [NSObjectProtocol] = []
        func clear() {
            tokens.forEach(NotificationCenter.default.removeObserver)
            tokens.removeAll()
        }
        deinit {
            clear()
        }
    }

    private let joyCons = JoyConHaptics()
    private let audioObservers = ObserverBag()
    private let sessionObservers = ObserverBag()
    private var lastRequest: Request?
    private var inSync = false
    private var isInterrupted = false
    private var hapticRecoveryAttempts = 0
    private static let maxHapticRecoveryAttempts = 3
    var onJoyConPlanChange: (@MainActor (JoyConTapper.Plan) -> Void)?
    var onPlayingChange: (@MainActor () -> Void)?
    var joyConPlan: JoyConTapper.Plan { joyCons.plan }
    var joyConFound: JoyConTapper.Plan { joyCons.found }
    private var joyConPreview = false

    override init() {
        super.init()
        observeAudioSessionInterruptions()
        joyCons.onChange = { [weak self] in
            guard let self else { return }
            self.onJoyConPlanChange?(self.joyCons.plan)
            guard let req = self.lastRequest, req.joyCon, !self.inSync else { return }
            // Only resync when playback is active or actively requested so idle `testJoyConTaps()`
            // failures are not wiped by `retryFailed()`.
            let wantsPlay = AmbientAudioPolicy.shouldPlay(
                enabled: req.sound || req.haptics,
                isRunning: req.isRunning,
                isPaused: req.isPaused,
                isInBackground: req.isInBackground
            )
            if self.isPlaying || wantsPlay {
                self.resync()
            }
        }
    }

    func setJoyConPreview(_ on: Bool) {
        joyConPreview = on
        updateJoyConWatch()
    }

    func testJoyConTaps() {
        guard !isPlaying else { return }
        joyCons.playTest()
    }

    private func updateJoyConWatch() {
        if lastRequest?.joyCon == true || joyConPreview { joyCons.watch() } else { joyCons.unwatch() }
    }

    /// Who taps each side now. The pure reducer decides.
    private func routing(_ r: Request) -> JoyConTapper.Routing {
        JoyConTapper.route(haptics: r.haptics, joyCon: r.joyCon, playing: true,
                           candidates: joyCons.candidates, failed: joyCons.failedIDs)
    }

    private func resync() {
        guard let r = lastRequest else { return }
        sync(sound: r.sound, haptics: r.haptics, joyCon: r.joyCon,
             isRunning: r.isRunning, isPaused: r.isPaused, isInBackground: r.isInBackground)
    }

    private var tickEngine: AVAudioEngine?
    private var tickNode: AVAudioPlayerNode?
    private var hapticEngine: CHHapticEngine?
    private var hapticPlayer: CHHapticAdvancedPatternPlayer?
    private var fadeTask: Task<Void, Never>?
    private var outputs: Outputs?
    private var fadingOut = false
    private(set) var isPlaying: Bool = false {
        didSet {
            if isPlaying != oldValue {
                onPlayingChange?()
            }
        }
    }

    func sync(
        sound: Bool,
        haptics: Bool,
        joyCon: Bool,
        isRunning: Bool,
        isPaused: Bool,
        isInBackground: Bool
    ) {
        inSync = true
        defer { inSync = false }
        let request = Request(sound: sound, haptics: haptics, joyCon: joyCon,
                              isRunning: isRunning, isPaused: isPaused, isInBackground: isInBackground)
        lastRequest = request
        updateJoyConWatch()
        let want = AmbientAudioPolicy.shouldPlay(
            enabled: sound || haptics,
            isRunning: isRunning,
            isPaused: isPaused,
            isInBackground: isInBackground
        )
        guard want else {
            isInterrupted = false
            hapticRecoveryAttempts = 0
            if isPlaying { stop(fade: true) }
            // A new session retries a Joy-Con whose engine failed.
            joyCons.retryFailed()
            return
        }
        guard !isInterrupted else { return }
        // Joy-Cons take the sides they cover. The phone taps only the rest.
        let routed = routing(request)
        let next = Outputs(sound: sound, phoneSides: routed.phone, joyCons: routed.plan)
        // A changed output restarts both, so the sound and the taps share one beat.
        if isPlaying, outputs != next { stopNow() }
        start(next)
    }

    func stop(fade: Bool) {
        if fadingOut && fade { return }
        fadeTask?.cancel()
        fadeTask = nil
        guard isPlaying else { return }
        stopHaptics()
        let startVol = tickNode?.volume ?? 0
        guard fade, startVol > 0.02 else {
            stopNow()
            return
        }
        fadingOut = true
        fadeTask = ramp(from: startVol, to: 0, seconds: AmbientAudioPolicy.fadeOutSeconds) { [weak self] in
            self?.stopNow()
        }
    }

    private func start(_ next: Outputs) {
        if isPlaying, !fadingOut { return }
        // Mid fade-out: restart clean, so the sound and the taps share one beat.
        if fadingOut { stopNow() }
        // Joy-Cons first: their engines are slow, and a failed one gives its side to the phone.
        joyCons.startTaps(next.joyCons)
        var final = next
        if let request = lastRequest, joyCons.plan != next.joyCons {
            let routed = routing(request)
            final = Outputs(sound: next.sound, phoneSides: routed.phone, joyCons: routed.plan)
        }
        if next.sound {
            configureSession()
            if !startTicks() {
                deactivateSessionIfIdle()
            }
        }
        startHaptics(sides: final.phoneSides)
        guard tickNode != nil || hapticPlayer != nil || joyCons.isTapping else { return }
        outputs = final
        isPlaying = true
        guard tickNode != nil else { return }
        let from = tickNode?.volume ?? 0
        fadeTask = ramp(from: from, to: AmbientAudioPolicy.targetVolume, seconds: AmbientAudioPolicy.fadeInSeconds) { [weak self] in
            self?.fadeTask = nil
        }
    }

    private func stopNow() {
        fadeTask?.cancel()
        fadeTask = nil
        fadingOut = false
        audioObservers.clear()
        stopHaptics()
        let hadSound = tickEngine != nil
        tickNode?.stop()
        tickEngine?.stop()
        tickNode = nil
        tickEngine = nil
        outputs = nil
        isPlaying = false
        if hadSound { deactivateSessionIfIdle() }
    }

    private func recoverOutputs() {
        guard isPlaying, !fadingOut else { return }
        stopNow()
        resync()
    }

    private func observeAudioSessionInterruptions() {
        sessionObservers.clear()
        sessionObservers.tokens.append(
            NotificationCenter.default.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                let rawType = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                let type = rawType.flatMap(AVAudioSession.InterruptionType.init(rawValue:))
                MainActor.assumeIsolated {
                    guard let self else { return }
                    switch type {
                    case .began:
                        self.isInterrupted = true
                        self.stopNow()
                    case .ended:
                        self.isInterrupted = false
                        self.hapticRecoveryAttempts = 0
                        self.resync()
                    case nil:
                        break
                    @unknown default:
                        break
                    }
                }
            }
        )
    }

    private func observeAudioLifecycle(for engine: AVAudioEngine) {
        audioObservers.clear()
        audioObservers.tokens.append(
            NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange,
                object: engine,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.recoverOutputs() }
            }
        )
    }

    private func handleHapticEngineStopped(reason: CHHapticEngine.StoppedReason) {
        switch reason {
        case .audioSessionInterrupt, .applicationSuspended:
            stopHaptics()
            if tickNode == nil, !joyCons.isTapping {
                outputs = nil
                isPlaying = false
            }
        default:
            recoverHapticsWithCap()
        }
    }

    private func recoverHapticsWithCap() {
        guard isPlaying, !fadingOut, !isInterrupted else { return }
        guard hapticRecoveryAttempts < Self.maxHapticRecoveryAttempts else {
            stopHaptics()
            if tickNode == nil, !joyCons.isTapping {
                outputs = nil
                isPlaying = false
            }
            return
        }
        hapticRecoveryAttempts += 1
        recoverOutputs()
    }

    // MARK: - Level

    private func setLevel(_ level: Float) {
        tickNode?.volume = level
    }

    private func ramp(from: Float, to: Float, seconds: TimeInterval, done: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        let steps = 14
        let stepDur = seconds / Double(steps)
        return Task { @MainActor [weak self] in
            for i in 1...steps {
                guard !Task.isCancelled, let self else { return }
                self.setLevel(from + (to - from) * Float(i) / Float(steps))
                try? await Task.sleep(for: .seconds(stepDur))
            }
            guard !Task.isCancelled else { return }
            done()
        }
    }

    // MARK: - Sound

    /// Loops one rendered stereo buffer: tick left, then tock right.
    private func startTicks() -> Bool {
        if tickNode != nil { return true }
        let engine = AVAudioEngine()
        let node = AVAudioPlayerNode()
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard rate > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2),
              let buffer = Self.tickBuffer(format: format) else {
            return false
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        node.volume = 0
        do {
            try engine.start()
        } catch {
            return false
        }
        node.scheduleBuffer(buffer, at: nil, options: .loops)
        node.play()
        tickEngine = engine
        tickNode = node
        observeAudioLifecycle(for: engine)
        return true
    }

    private static func tickBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let loop = BilateralTicks.renderLoop(sampleRate: format.sampleRate)
        let frames = AVAudioFrameCount(loop.left.count)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channels = buffer.floatChannelData else {
            return nil
        }
        buffer.frameLength = frames
        loop.left.withUnsafeBufferPointer { channels[0].update(from: $0.baseAddress!, count: $0.count) }
        loop.right.withUnsafeBufferPointer { channels[1].update(from: $0.baseAddress!, count: $0.count) }
        return buffer
    }

    // MARK: - Haptics

    /// Loops the tap pattern on the phone's haptic motor. No-op on hardware without haptics.
    private func startHaptics(sides: Set<BilateralTicks.Side>) {
        guard !sides.isEmpty, hapticPlayer == nil,
              CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        var createdEngine: CHHapticEngine?
        do {
            let engine = try CHHapticEngine()
            createdEngine = engine
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = false
            engine.stoppedHandler = { [weak self] reason in
                Task { @MainActor in self?.handleHapticEngineStopped(reason: reason) }
            }
            engine.resetHandler = { [weak self] in
                Task { @MainActor in self?.recoverHapticsWithCap() }
            }
            try engine.start()
            let player = try engine.makeAdvancedPlayer(with: Self.tapPattern(for: sides))
            player.loopEnabled = true
            player.loopEnd = BilateralTicks.loopSeconds
            try player.start(atTime: CHHapticTimeImmediate)
            hapticEngine = engine
            hapticPlayer = player
        } catch {
            createdEngine?.stoppedHandler = { _ in }
            createdEngine?.resetHandler = {}
            createdEngine?.stop()
            hapticEngine = nil
            hapticPlayer = nil
        }
    }

    private func stopHaptics() {
        joyCons.stopTaps()
        try? hapticPlayer?.stop(atTime: CHHapticTimeImmediate)
        hapticEngine?.stoppedHandler = { _ in }
        hapticEngine?.resetHandler = {}
        hapticEngine?.stop()
        hapticPlayer = nil
        hapticEngine = nil
    }

    static func tapPattern(for sides: Set<BilateralTicks.Side>) throws -> CHHapticPattern {
        let events = BilateralTicks.hapticTaps(for: sides).map { tap in
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: tap.intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: tap.sharpness),
                ],
                relativeTime: tap.time
            )
        }
        return try CHHapticPattern(events: events, parameters: [])
    }

    // MARK: - Session

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        // Ambient: mix with others; no exclusive takeover; no background audio mode required
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true, options: [])
    }

    private func deactivateSessionIfIdle() {
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
}

/// No-op double for unit tests (no AVAudio or haptic hardware).
@MainActor
final class NullAmbientAudio: SessionAmbientAudioPlaying {
    private(set) var isPlaying = false {
        didSet {
            if isPlaying != oldValue {
                onPlayingChange?()
            }
        }
    }
    private(set) var lastSyncSound: Bool?
    private(set) var lastSyncHaptics: Bool?
    private(set) var lastSyncJoyCon: Bool?
    private(set) var joyConPlan = JoyConTapper.Plan()
    private(set) var joyConFound = JoyConTapper.Plan()
    private(set) var joyConPreview = false
    private(set) var joyConTestCount = 0
    var onJoyConPlanChange: (@MainActor (JoyConTapper.Plan) -> Void)?
    var onPlayingChange: (@MainActor () -> Void)?
    private(set) var syncCount = 0
    private(set) var stopCount = 0

    func sync(
        sound: Bool,
        haptics: Bool,
        joyCon: Bool,
        isRunning: Bool,
        isPaused: Bool,
        isInBackground: Bool
    ) {
        syncCount += 1
        lastSyncJoyCon = joyCon
        lastSyncSound = sound
        lastSyncHaptics = haptics
        isPlaying = AmbientAudioPolicy.shouldPlay(
            enabled: sound || haptics,
            isRunning: isRunning,
            isPaused: isPaused,
            isInBackground: isInBackground
        )
    }

    /// Test hook: pretend these Joy-Cons are paired.
    func setPlan(_ plan: JoyConTapper.Plan, found: JoyConTapper.Plan? = nil) {
        joyConPlan = plan
        joyConFound = found ?? plan
        onJoyConPlanChange?(plan)
    }

    func setJoyConPreview(_ on: Bool) { joyConPreview = on }

    func testJoyConTaps() {
        guard !isPlaying else { return }
        joyConTestCount += 1
    }

    func stop(fade: Bool) {
        stopCount += 1
        isPlaying = false
    }
}
