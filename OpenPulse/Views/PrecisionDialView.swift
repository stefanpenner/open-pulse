import SwiftUI

/// Precision 60-tick radial hardware dial — unified focal instrument for Idle and Active states.
/// - Idle: displays interactive mode selector pill (`STRESS ⌄`), planned clock (`06:00`), and subtle tick ring.
/// - Active (standard): illuminates radial ticks with elapsed progress around the live countdown clock.
/// - Active (Breathe): houses the luminous breathing orb inside the 60-tick session progress ring.
struct PrecisionDialView: View {
    var vm: SessionViewModel
    var onModeTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isActive: Bool { vm.isRunning || vm.isPaused }
    private var isA11yType: Bool { dynamicTypeSize.isAccessibilitySize }
    private var showBreathingOrb: Bool { isActive && vm.selectedMode.usesBreathingGuide }

    private var accentColor: Color {
        vm.selectedFeeling?.accentColor ?? vm.selectedMode.accentColor
    }

    private var dialDiameter: CGFloat {
        isA11yType ? 276 : 254
    }

    // MARK: - Breathing helpers (for active Breathe sessions)

    private var breathingCycle: BreathingCycle {
        if vm.selectedMode == .calm { return vm.breathePace.cycle }
        if vm.selectedMode == .meditation { return .meditation }
        return vm.selectedMode.breathingCycle ?? vm.breathePace.cycle
    }

    private var statusOverride: String? {
        guard isActive else { return nil }
        let showPendingOff = PendingOffPresentation.shouldShowBanner(
            isRunning: vm.isRunning,
            pendingDeviceOff: vm.pendingDeactivate
        )
        guard vm.isPaused || showPendingOff || !vm.ble.isReady else { return nil }
        return vm.sessionStatusText
    }

    private var breathPhaseLabel: String {
        if let statusOverride { return statusOverride }
        return BreathPhasePresentation.guideLabel(phase: vm.breathingPhase)
    }

    private var breathPhaseCountdown: String {
        if vm.isPaused { return "—" }
        guard let phase = vm.breathingPhase else { return "" }
        switch phase {
        case .inhale(let p): return secsLeft(progress: p, duration: breathingCycle.inhaleDuration)
        case .hold(let p):   return secsLeft(progress: p, duration: breathingCycle.holdDuration)
        case .exhale(let p): return secsLeft(progress: p, duration: breathingCycle.exhaleDuration)
        case .rest:          return ""
        }
    }

    private func secsLeft(progress: Double, duration: Int) -> String {
        let remaining = duration - Int((Double(duration) * progress).rounded(.down))
        return "\(max(1, remaining))"
    }

    private var breathOrbScale: CGFloat {
        guard let phase = vm.breathingPhase else { return 0.52 }
        switch phase {
        case .inhale(let p): return 0.52 + 0.48 * p
        case .hold:          return 1.0
        case .exhale(let p): return 1.0 - 0.48 * p
        case .rest:          return 0.52
        }
    }

    private var breathPhaseColor: Color {
        if statusOverride != nil { return Theme.accentAmber }
        guard let phase = vm.breathingPhase else { return accentColor }
        switch phase {
        case .inhale: return Theme.accentPurple
        case .hold:   return Theme.accentAmber
        case .exhale: return Theme.accentCyan
        case .rest:   return Theme.textTertiary
        }
    }

    private var dialAccent: Color {
        if showBreathingOrb { return breathPhaseColor }
        if statusOverride != nil { return Theme.accentAmber }
        return accentColor
    }

    private var captionText: String {
        if isActive {
            return vm.sessionStatusText.uppercased()
        }
        if vm.selectedMode == .sleep {
            return "BEFORE SLEEP · SOFT-START"
        }
        return "SOFT-START ENABLED"
    }

    var body: some View {
        ZStack {
            // Soft ambient aqua-to-cerulean halo behind the instrument dial
            Circle()
                .fill(
                    RadialGradient(
                        colors: [dialAccent.opacity(isActive ? 0.20 : 0.14), Theme.accentCerulean.opacity(0.06), .clear],
                        center: .center,
                        startRadius: 20,
                        endRadius: dialDiameter * 0.64
                    )
                )
                .frame(width: dialDiameter * 1.18, height: dialDiameter * 1.18)
                .accessibilityHidden(true)

            // Inner instrument face
            Circle()
                .fill(Theme.contentHeroFill.opacity(0.90))
                .overlay(
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [Theme.surfaceBorderTop, Theme.surfaceBorderBottom],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                .frame(width: dialDiameter - 44, height: dialDiameter - 44)
                .accessibilityHidden(true)

            // 60-tick precision radial ring
            DialTickRing(
                progress: isActive ? vm.progress : 0,
                isActive: isActive,
                accentColor: dialAccent,
                reduceMotion: reduceMotion
            )
            .frame(width: dialDiameter, height: dialDiameter)
            .accessibilityHidden(true)

            // Center content: either Breathe orb or focal clock
            if showBreathingOrb {
                breathingCenter
            } else {
                standardCenter
            }
        }
        .frame(width: dialDiameter, height: dialDiameter)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: vm.selectedMode)
    }

    private var standardCenter: some View {
        VStack(spacing: 8) {
            modePillButton

            Text(vm.displayTime)
                .font(
                    isA11yType
                        ? .system(.largeTitle, design: .rounded).weight(.light).monospacedDigit()
                        : .system(size: 48, weight: .light, design: .rounded).monospacedDigit()
                )
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .contentTransition(reduceMotion ? .identity : .numericText())
                .animation(reduceMotion ? nil : .default, value: vm.displayTime)
                .accessibilityLabel(
                    isActive
                        ? LiveActivityPresentation.timeAccessibility(remainingSeconds: vm.remainingSeconds)
                        : "\(vm.timerMinutes) minutes"
                )

            Text(captionText)
                .font(.caption2.weight(.semibold))
                .tracking(0.9)
                .foregroundStyle(
                    statusOverride != nil
                        ? Theme.accentAmber
                        : Theme.textTertiary
                )
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.center)
                .frame(maxWidth: dialDiameter - 82)
                .contentTransition(reduceMotion ? .identity : .opacity)
                .animation(reduceMotion ? nil : .default, value: captionText)
        }
    }

    private var breathingCenter: some View {
        let orbSize: CGFloat = dialDiameter - 92
        return ZStack {
            // Breathing radial orb inside the 60-tick ring
            Circle()
                .fill(
                    RadialGradient(
                        colors: [breathPhaseColor.opacity(0.42), breathPhaseColor.opacity(0.10)],
                        center: .center,
                        startRadius: 6,
                        endRadius: orbSize * 0.56
                    )
                )
                .overlay(
                    Circle()
                        .strokeBorder(breathPhaseColor.opacity(0.38), lineWidth: 1)
                )
                .frame(width: orbSize, height: orbSize)
                .scaleEffect(vm.isPaused ? 0.82 : breathOrbScale)
                .animation(reduceMotion ? nil : .linear(duration: 1.0), value: breathOrbScale)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.7), value: breathPhaseColor)

            VStack(spacing: 4) {
                Text(breathPhaseLabel)
                    .font(statusOverride != nil ? .caption.weight(.semibold) : .headline.weight(.medium))
                    .foregroundStyle(statusOverride != nil ? Theme.accentAmber : breathPhaseColor)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.center)
                    .contentTransition(reduceMotion ? .identity : .interpolate)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: breathPhaseLabel)

                if !breathPhaseCountdown.isEmpty {
                    Text(breathPhaseCountdown)
                        .font(.system(.largeTitle, design: .rounded).weight(.light).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(reduceMotion ? .identity : .numericText())
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: breathPhaseCountdown)
                }

                // Single quiet session countdown inside the ring
                Text(vm.displayTime)
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 2)
            }
            .frame(maxWidth: orbSize - 16)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(breathingAccessibilitySummary)
        .sensoryFeedback(trigger: breathPhaseLabel) { _, newPhase in
            // Keep phase haptics even with Reduce Motion — they replace visual motion.
            switch newPhase {
            case "Inhale": .impact(weight: .light, intensity: 0.4)
            case "Hold":   .impact(weight: .medium, intensity: 0.5)
            case "Exhale": .impact(weight: .heavy, intensity: 0.3)
            default: nil
            }
        }
    }

    private var breathingAccessibilitySummary: String {
        let time = LiveActivityPresentation.timeAccessibility(remainingSeconds: vm.remainingSeconds)
        if let statusOverride { return "\(statusOverride), \(time)" }
        let phase = breathPhaseLabel.isEmpty ? "Breathing" : breathPhaseLabel
        let count = breathPhaseCountdown.isEmpty || breathPhaseCountdown == "—" ? "" : ", \(breathPhaseCountdown)"
        let stim = (vm.stimulationActive && !vm.isPaused) ? ", session active" : ""
        return "\(phase)\(count)\(stim), \(time)"
    }

    private var modePillButton: some View {
        Button(action: onModeTap) {
            HStack(spacing: 5) {
                Text(vm.sessionTitle.uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(0.9)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Image(systemName: isActive ? "info.circle" : "chevron.down")
                    .font(.caption2.weight(.bold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(accentColor)
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .background(accentColor.opacity(0.14), in: .capsule)
            .overlay(
                Capsule()
                    .strokeBorder(accentColor.opacity(0.38), lineWidth: 0.75)
            )
            .frame(minHeight: 34)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isActive ? "About \(vm.sessionTitle)" : "Mode: \(vm.sessionTitle)")
        .accessibilityHint(isActive ? "Shows mode pattern and research" : "Opens mode list")
    }
}

/// 60-tick radial progress ring drawn cleanly in Canvas.
private struct DialTickRing: View {
    let progress: Double
    let isActive: Bool
    let accentColor: Color
    let reduceMotion: Bool

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outerR = min(size.width, size.height) / 2 - 4
            let totalTicks = 60
            let clamped = max(0, min(1, progress))
            let activeTicks = isActive ? Int((clamped * Double(totalTicks)).rounded()) : 0

            for i in 0..<totalTicks {
                let angle = (Double(i) / Double(totalTicks)) * 2 * .pi - .pi / 2
                let isMajor = i % 5 == 0
                let tickLen: CGFloat = isMajor ? 13 : 7.5
                let innerR = outerR - tickLen

                let p1 = CGPoint(
                    x: center.x + cos(angle) * innerR,
                    y: center.y + sin(angle) * innerR
                )
                let p2 = CGPoint(
                    x: center.x + cos(angle) * outerR,
                    y: center.y + sin(angle) * outerR
                )

                var path = Path()
                path.move(to: p1)
                path.addLine(to: p2)

                let color: Color
                let width: CGFloat
                let tint = (i % 15 == 0) ? accentColor : (i < 30 ? accentColor : Theme.accentCerulean)
                if isActive {
                    let lit = i <= activeTicks && activeTicks > 0
                    color = lit
                        ? tint.opacity(isMajor ? 0.98 : 0.86)
                        : Color.white.opacity(isMajor ? 0.18 : 0.09)
                    width = isMajor ? 2.2 : 1.35
                } else {
                    color = isMajor
                        ? tint.opacity(0.62)
                        : Theme.accentCerulean.opacity(0.16)
                    width = isMajor ? 2.2 : 1.25
                }

                context.stroke(
                    path,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: width, lineCap: .round)
                )
            }
        }
        .animation(reduceMotion ? nil : .linear(duration: 0.8), value: progress)
    }
}
