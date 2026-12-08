import SwiftUI

struct ActiveSessionLayout: View {
    var vm: SessionViewModel
    @State private var showingInfo = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var accentColor: Color {
        vm.selectedFeeling?.accentColor ?? vm.selectedMode.accentColor
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                activeStack(minHeight: max(0, geo.size.height - Theme.spaceS - (Theme.spaceXL + 4)))
            }
            .contentMargins(.horizontal, Theme.spaceL, for: .scrollContent)
            .contentMargins(.top, Theme.spaceS, for: .scrollContent)
            .contentMargins(.bottom, Theme.spaceXL + 4, for: .scrollContent)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.3),
            value: vm.pendingDeactivate
        )
        .sheet(isPresented: $showingInfo) {
            ModeInfoSheet(mode: vm.effectiveInfoMode, easePattern: vm.easePattern)
                .presentationDetents([.medium, .large])
                .preferredColorScheme(.dark)
        }
    }

    @ViewBuilder
    private func activeStack(minHeight: CGFloat) -> some View {
        VStack(spacing: 12) {
            // Top bar: compact hardware status pill + Info circle
            HStack(spacing: 8) {
                StatusBarView(vm: vm, compact: true)
                Spacer(minLength: 8)
                if vm.selectedMode != .custom {
                    Button { showingInfo = true } label: {
                        Image(systemName: "info.circle")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textPrimary.opacity(0.88))
                            .frame(width: 38, height: 38)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .wellnessGlass(.regular.interactive(), in: .circle)
                    .wellnessGlassBorder(in: .circle)
                    .accessibilityLabel("About \(vm.sessionTitle)")
                }
            }

            // Incomplete stop/pause off — not mid-run reconnect (session still active)
            if PendingOffPresentation.shouldShowBanner(
                isRunning: vm.isRunning,
                pendingDeviceOff: vm.pendingDeactivate
            ) {
                PendingOffBanner(isReady: vm.ble.isReady, isPaused: vm.isPaused)
                    .transition(.opacity)
            }

            Spacer(minLength: 4)

            // Center precision dial + −1m / Channel LEDs / +1m bar
            VStack(spacing: 14) {
                PrecisionDialView(vm: vm) {
                    if vm.selectedMode != .custom {
                        showingInfo = true
                    }
                }

                // Time nudges flanking hardware L · R LEDs (single clock lives on the dial)
                DialNudgeAndChannelRow(vm: vm, accentColor: accentColor)

                // Calm harmonic wave for active non-Breathe modes
                if vm.stimulationActive, !vm.selectedMode.usesBreathingGuide {
                    IntensityWaveView(
                        strength: vm.strength,
                        effectiveStrength: vm.effectiveStrength,
                        accentColor: accentColor
                    )
                    .padding(.horizontal, 12)
                }
            }

            Spacer(minLength: 8)

            // Bottom hardware dock: 9-bar meter + Custom channels + Pause/Stop
            VStack(spacing: 12) {
                StrengthCardView(vm: vm, showIdleComfortHint: false)

                if vm.selectedMode == .custom, vm.isRunning {
                    ChannelCommandPanel(vm: vm)
                }

                ActionButtonView(vm: vm)
            }
        }
        .frame(minHeight: minHeight)
    }
}

private struct DialNudgeAndChannelRow: View {
    var vm: SessionViewModel
    let accentColor: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var canDecrease: Bool { vm.remainingSeconds > 60 }
    private var canIncrease: Bool { vm.canExtendSession }

    var body: some View {
        HStack(spacing: 12) {
            Button { vm.decreaseTimer() } label: {
                Text("−1m")
                    .font(.caption.monospaced().weight(.semibold))
                    .foregroundStyle(canDecrease ? Theme.textPrimary : Theme.textTertiary.opacity(0.32))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 38)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!canDecrease)
            .wellnessGlass(canDecrease ? .regular.interactive() : .regular, in: .capsule)
            .wellnessGlassBorder(in: .capsule)
            .accessibilityLabel("Decrease remaining time")
            .accessibilityHint(canDecrease ? "Subtract one minute" : "Minimum one minute remaining")

            ChannelIndicatorView(
                activeChannel: vm.activeChannel,
                accentColor: accentColor
            )

            Button { vm.increaseTimer() } label: {
                Text("+1m")
                    .font(.caption.monospaced().weight(.semibold))
                    .foregroundStyle(canIncrease ? Theme.textPrimary : Theme.textTertiary.opacity(0.32))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 38)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!canIncrease)
            .wellnessGlass(canIncrease ? .regular.interactive() : .regular, in: .capsule)
            .wellnessGlassBorder(in: .capsule)
            .accessibilityLabel("Increase remaining time")
            .accessibilityHint(canIncrease ? "Add one minute" : "Maximum \(BLEConstants.maxSessionMinutes) minutes reached")
        }
        .sensoryFeedback(
            reduceMotion ? .impact(weight: .light) : .selection,
            trigger: vm.userAdjustedRemainingToken
        )
    }
}

private struct ChannelCommandPanel: View {
    var vm: SessionViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let buttons: [(label: String, cmd: String, a11y: String)] = [
        ("OFF", "0", "Turn channels off"),
        ("Left", "A", "Left channel"),
        ("Ramp", "B", "Ramp intensity"),
        ("Right", "C", "Right channel"),
        ("Both", "D", "Both channels"),
    ]

    var body: some View {
        VStack(spacing: 6) {
            Text("CHANNEL")
                .font(Theme.sectionLabel)
                .foregroundStyle(Theme.textTertiary)
                .tracking(1.5)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) {
                ForEach(buttons, id: \.cmd) { btn in
                    let isActive = vm.debugActiveChannel == btn.cmd
                    Button {
                        vm.sendDebugCommand(btn.cmd)
                    } label: {
                        Text(btn.label)
                            .font(.caption.monospaced().weight(.semibold))
                            .foregroundStyle(isActive ? .white : Theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 42)
                            .padding(.vertical, 4)
                            .padding(.horizontal, 2)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!vm.ble.isReady)
                    .opacity(vm.ble.isReady ? 1 : 0.45)
                    .wellnessGlass(
                        isActive
                            ? (vm.ble.isReady ? .regular.tint(Theme.accentTeal.opacity(0.35)).interactive() : .regular.tint(Theme.accentTeal.opacity(0.35)))
                            : (vm.ble.isReady ? .regular.tint(Color.white.opacity(0.03)).interactive() : .regular),
                        in: RoundedRectangle(cornerRadius: 10),
                        solid: isActive ? Theme.accentTeal.opacity(0.35) : Theme.solidSurface
                    )
                    .wellnessGlassBorder(
                        in: RoundedRectangle(cornerRadius: 10),
                        color: isActive ? Theme.accentTeal.opacity(0.65) : Theme.surfaceBorderTop,
                        lineWidth: isActive ? 1 : 0.75
                    )
                    .accessibilityLabel(btn.a11y)
                    .accessibilityAddTraits(isActive ? .isSelected : [])
                }
            }
        }
        .sensoryFeedback(
            reduceMotion ? .impact(weight: .light) : .selection,
            trigger: vm.debugActiveChannel
        )
    }
}
