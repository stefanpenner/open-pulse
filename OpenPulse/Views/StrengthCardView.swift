import SwiftUI

/// Tactile 9-bar hardware intensity meter (`1...9`) with tap/scrub gesture and `−`/`+` glass steppers.
/// Maps 1:1 to Pulsetto's 9 discrete stimulation levels and distinguishes live effective vs target level.
struct StrengthCardView: View {
    var vm: SessionViewModel
    /// Optional comfort caption below the meter.
    var showIdleComfortHint: Bool = false
    /// Hide top header row when parent provides its own.
    var showHeader: Bool = true
    /// Skip outer card chrome when embedded inside a parent surface.
    var embedded: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var accentColor: Color {
        vm.selectedFeeling?.accentColor ?? vm.selectedMode.accentColor
    }

    private var stepperSize: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 52 : 44
    }

    private var canDecrease: Bool { StrengthPresentation.canDecrease(vm.strength) }
    private var canIncrease: Bool { StrengthPresentation.canIncrease(vm.strength) }

    /// Live hardware level when running (e.g., Soft-Start ramp / Sleep fade / Ease wave).
    private var liveEffectiveLevel: Int? {
        guard vm.isRunning, let eff = vm.effectiveStrength else { return nil }
        return eff
    }

    private var meterAccessibilityValue: String {
        if let eff = liveEffectiveLevel {
            return SessionDurationOptions.activeIntensityAccessibility(
                effective: eff,
                target: vm.strength
            )
        }
        return "Level \(vm.strength) of 9"
    }

    var body: some View {
        let content = VStack(spacing: 12) {
            if showHeader {
                HStack(alignment: .firstTextBaseline) {
                    Text("INTENSITY")
                        .font(Theme.sectionLabel)
                        .foregroundStyle(Theme.textTertiary)
                        .tracking(1.5)
                        .accessibilityAddTraits(.isHeader)

                    Spacer(minLength: 8)

                    if let eff = liveEffectiveLevel, eff != vm.strength {
                        HStack(spacing: 6) {
                            Text(eff == 0 ? "OFF" : "ACTIVE \(eff)")
                                .font(.caption2.monospaced().weight(.bold))
                                .foregroundStyle(eff == 0 ? Theme.textTertiary : accentColor)
                            Text("·")
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary.opacity(0.6))
                                .accessibilityHidden(true)
                            Text("LVL \(vm.strength)/9")
                                .font(.caption.monospaced().weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            SessionDurationOptions.activeIntensityAccessibility(
                                effective: eff,
                                target: vm.strength
                            )
                        )
                    } else {
                        Text("LVL \(vm.strength) / 9")
                            .font(.caption.monospaced().weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .contentTransition(reduceMotion ? .identity : .numericText())
                            .animation(reduceMotion ? nil : .default, value: vm.strength)
                            .accessibilityLabel("Target intensity \(vm.strength) of 9")
                    }
                }
            }

            // −  [ ||||||||| ]  +
            HStack(spacing: 12) {
                Button {
                    vm.setStrength(vm.strength - 1)
                } label: {
                    Image(systemName: "minus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(canDecrease ? Theme.textPrimary : Theme.textTertiary.opacity(0.32))
                        .frame(width: stepperSize, height: stepperSize)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canDecrease)
                .wellnessGlass(canDecrease ? .regular.interactive() : .regular, in: .circle)
                .wellnessGlassBorder(in: .circle)
                .accessibilityLabel("Decrease intensity")
                .accessibilityHint(canDecrease ? "" : "Minimum intensity reached")

                // 9 discrete tactile level bars (tap or drag-to-scrub)
                GeometryReader { geo in
                    let barSpacing: CGFloat = 5
                    let totalWidth = max(1, geo.size.width)
                    HStack(alignment: .bottom, spacing: barSpacing) {
                        ForEach(1...9, id: \.self) { level in
                            levelBar(level: level)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let fraction = min(1, max(0, value.location.x / totalWidth))
                                let mapped = Int(floor(fraction * 9.0)) + 1
                                let clamped = StrengthPresentation.clamp(mapped)
                                if clamped != vm.strength {
                                    vm.setStrength(clamped)
                                }
                            }
                    )
                }
                .frame(height: 40)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Intensity level")
                .accessibilityValue(meterAccessibilityValue)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment:
                        vm.setStrength(vm.strength + 1)
                    case .decrement:
                        vm.setStrength(vm.strength - 1)
                    @unknown default:
                        break
                    }
                }

                Button {
                    vm.setStrength(vm.strength + 1)
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(canIncrease ? Theme.textPrimary : Theme.textTertiary.opacity(0.32))
                        .frame(width: stepperSize, height: stepperSize)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canIncrease)
                .wellnessGlass(canIncrease ? .regular.interactive() : .regular, in: .circle)
                .wellnessGlassBorder(in: .circle)
                .accessibilityLabel("Increase intensity")
                .accessibilityHint(canIncrease ? "" : "Maximum intensity reached")
            }

            if showIdleComfortHint, !vm.isRunning, !vm.isPaused {
                Text(SessionDurationOptions.softStartComfortHint)
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                    .multilineTextAlignment(.center)
                    .accessibilityLabel(SessionDurationOptions.softStartComfortHint)
            }
        }
        .sensoryFeedback(
            reduceMotion ? .impact(weight: .light) : .selection,
            trigger: vm.strength
        )

        if embedded {
            content
        } else {
            content
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .wellnessContentSurface(in: RoundedRectangle(cornerRadius: 22))
        }
    }

    @ViewBuilder
    private func levelBar(level: Int) -> some View {
        let height = CGFloat(12 + (level - 1) * 3) // 12pt → 36pt rising instrument curve
        let activeLevel = liveEffectiveLevel ?? vm.strength
        let isLit = level <= activeLevel
        let isTargetCap = liveEffectiveLevel != nil && level > activeLevel && level <= vm.strength
        let barGradient = LinearGradient(
            colors: [accentColor, Theme.accentCerulean.opacity(0.92)],
            startPoint: .top,
            endPoint: .bottom
        )

        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(
                isLit
                    ? AnyShapeStyle(barGradient)
                    : AnyShapeStyle(isTargetCap ? accentColor.opacity(0.26) : Theme.accentCerulean.opacity(0.13))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(
                        isTargetCap ? accentColor.opacity(0.55) : Color.clear,
                        lineWidth: 0.75
                    )
            )
            .shadow(
                color: (isLit && !reduceMotion) ? accentColor.opacity(0.36) : .clear,
                radius: isLit ? 5 : 0
            )
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: activeLevel)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: vm.strength)
    }
}
