import SwiftUI

struct ActionButtonView: View {
    var vm: SessionViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sessionState: String {
        if vm.isRunning { return "running" }
        if vm.isPaused { return "paused" }
        return "idle"
    }

    private var accentColor: Color {
        vm.selectedFeeling?.accentColor ?? vm.selectedMode.accentColor
    }

    private var primaryHeight: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 60 : 52
    }

    var body: some View {
        Group {
            if vm.isRunning || vm.isPaused {
                HStack(spacing: 12) {
                    let primaryEnabled = !vm.isPaused || vm.canResume
                    Button(action: { vm.isPaused ? vm.resume() : vm.pause() }) {
                        Label(
                            vm.isPaused ? "Resume" : "Pause",
                            systemImage: vm.isPaused ? "play.fill" : "pause.fill"
                        )
                        .font(Theme.buttonLabel)
                        .foregroundStyle(vm.isPaused && primaryEnabled ? Theme.onAccentInk : .white)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: primaryHeight)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!primaryEnabled)
                    .opacity(primaryEnabled ? 1 : 0.45)
                    .wellnessGlass(
                        vm.isPaused && primaryEnabled
                            ? .regular.tint(accentColor).interactive()
                            : (primaryEnabled ? .regular.interactive() : .regular),
                        in: .capsule,
                        solid: vm.isPaused && primaryEnabled ? accentColor : Theme.solidSurfaceElevated
                    )
                    .wellnessGlassBorder(
                        in: .capsule,
                        color: vm.isPaused && primaryEnabled
                            ? accentColor.opacity(0.65)
                            : Theme.surfaceBorderTop
                    )
                    .accessibilityLabel(vm.isPaused ? "Resume session" : "Pause session")
                    .accessibilityHint(vm.isPaused && !vm.canResume ? "Waiting for device connection" : "")

                    Button(action: { vm.stop() }) {
                        Image(systemName: "stop.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: primaryHeight, height: primaryHeight)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .wellnessGlass(.regular.interactive(), in: .circle, solid: Theme.solidSurfaceElevated)
                    .wellnessGlassBorder(in: .circle)
                    .accessibilityLabel("Stop session")
                    .accessibilityHint("Ends the session and turns the device off")
                }
            } else {
                VStack(spacing: 8) {
                    Button(action: { vm.start() }) {
                        Group {
                            if vm.canStart {
                                Text("Start Session")
                                    .font(Theme.buttonLabel)
                                    .foregroundStyle(Theme.onAccentInk)
                            } else {
                                Text(vm.startBlockedReason ?? "Waiting…")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.85)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: primaryHeight)
                        .padding(.horizontal, 20)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!vm.canStart)
                    .modifier(StartButtonSurface(enabled: vm.canStart, accent: accentColor))
                    .accessibilityLabel(vm.canStart ? "Start \(vm.timerMinutes) minute session" : (vm.startBlockedReason ?? "Start unavailable"))
                    .accessibilityHint(
                        vm.canStart
                            ? "Begins the \(vm.sessionTitle) session"
                            : (vm.startBlockedReason ?? "Connect your device to start")
                    )

                    if vm.canStart, let hint = BatteryPresentation.startHint(
                        percent: vm.ble.batteryPercentage, isCharging: vm.ble.isCharging
                    ) {
                        let icon = BatteryPresentation.iconName(percent: vm.ble.batteryPercentage ?? 15)
                        Label(hint, systemImage: icon)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.accentAmber)
                    }
                }
            }
        }
        .sensoryFeedback(trigger: sessionState) { old, new in
            // Reduce Motion: light impacts only (Still control language)
            if reduceMotion {
                switch (old, new) {
                case ("idle", "running"), ("paused", "running"), ("running", "paused"), (_, "idle"):
                    return .impact(weight: .light)
                default:
                    return nil
                }
            }
            switch (old, new) {
            case ("idle", "running"): return .impact(weight: .medium)
            case ("running", "paused"): return .impact(weight: .light)
            case ("paused", "running"): return .impact(weight: .medium)
            case (_, "idle"): return .impact(weight: .heavy)
            default: return nil
            }
        }
    }
}

/// Luminous mode-accent Liquid Glass when ready; calm muted dark capsule when blocked.
private struct StartButtonSurface: ViewModifier {
    let enabled: Bool
    let accent: Color

    func body(content: Content) -> some View {
        if enabled {
            content
                .wellnessGlass(
                    .regular.tint(accent).interactive(),
                    in: .capsule,
                    solid: accent
                )
        } else {
            content
                .wellnessContentSurface(in: .capsule, color: Theme.solidSurfaceElevated)
        }
    }
}
