import SwiftUI

/// Mode duration chips, plus a custom wheel.
struct DurationPresetRow: View {
    var vm: SessionViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var minChipWidth: CGFloat = 84
    @State private var showWheel = false
    @State private var selectionToken: UInt64 = 0

    private var presets: [Int] {
        vm.selectedMode.durationPresets.filter { $0 <= BLEConstants.maxSessionMinutes }
    }

    private var isCustomSelected: Bool {
        !SessionDurationOptions.isPreset(vm.timerMinutes, for: vm.selectedMode)
            || (presets.isEmpty && vm.selectedMode == .custom)
    }

    var body: some View {
        if !vm.isRunning, !vm.isPaused {
            VStack(spacing: 8) {
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(spacing: 8) {
                            ForEach(presets, id: \.self) { minutes in
                                presetChip(minutes)
                            }
                            customChip
                        }
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) {
                                ForEach(presets, id: \.self) { minutes in
                                    presetChip(minutes)
                                }
                                customChip
                            }
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: minChipWidth), spacing: 8)],
                                spacing: 8
                            ) {
                                ForEach(presets, id: \.self) { minutes in
                                    presetChip(minutes)
                                }
                                customChip
                            }
                        }
                    }
                }
                .sensoryFeedback(
                    reduceMotion ? .impact(weight: .light) : .selection,
                    trigger: selectionToken
                )

                if vm.selectedMode == .sleep {
                    Text("Use before sleep — not after you’re already asleep.")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Use before sleep, not during sleep")
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: vm.selectedMode)
            .transition(.opacity)
            .sheet(isPresented: $showWheel) {
                DurationWheelSheet(vm: vm)
                    .presentationDetents([.height(320), .medium])
                    .preferredColorScheme(.dark)
            }
        }
    }

    private func presetChip(_ minutes: Int) -> some View {
        chip(
            title: "\(minutes)m",
            selected: vm.timerMinutes == minutes,
            accessibilityLabel: "\(minutes) minutes"
        ) {
            vm.timerMinutes = min(minutes, BLEConstants.maxSessionMinutes)
            selectionToken &+= 1
        }
    }

    private var customChip: some View {
        chip(
            title: isCustomSelected ? "\(vm.timerMinutes)m" : "Custom",
            selected: isCustomSelected,
            accessibilityLabel: isCustomSelected
                ? "Custom duration \(vm.timerMinutes) minutes"
                : "Custom duration",
            hint: "Opens duration picker"
        ) {
            vm.timerMinutes = SessionDurationOptions.snap(vm.timerMinutes, for: vm.selectedMode)
            showWheel = true
        }
    }

    @ViewBuilder
    private func chip(
        title: String,
        selected: Bool,
        accessibilityLabel: String,
        hint: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let accent = vm.selectedFeeling?.accentColor ?? vm.selectedMode.accentColor
        let base = Button(action: action) {
            Text(title)
                .font(.caption.monospaced().weight(.semibold))
                .foregroundStyle(selected ? .white : Theme.textSecondary)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(minHeight: 40)
                .contentShape(Capsule())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .buttonStyle(.plain)
        .wellnessGlass(
            selected
                ? .regular.tint(accent.opacity(0.32)).interactive()
                : .regular.tint(Color.white.opacity(0.03)).interactive(),
            in: .capsule,
            solid: selected ? accent.opacity(0.32) : Theme.solidSurface
        )
        .wellnessGlassBorder(
            in: .capsule,
            color: selected ? accent.opacity(0.65) : Theme.surfaceBorderTop,
            lineWidth: selected ? 1 : 0.75
        )
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(selected ? .isSelected : [])
        if let hint {
            base.accessibilityHint(hint)
        } else {
            base
        }
    }
}

// MARK: - Glass drum sheet

struct DurationWheelSheet: View {
    var vm: SessionViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var values: [Int] {
        SessionDurationOptions.wheelMinutes(for: vm.selectedMode)
    }

    private var minutesBinding: Binding<Int> {
        Binding(
            get: {
                SessionDurationOptions.snap(vm.timerMinutes, for: vm.selectedMode)
            },
            set: { newValue in
                vm.timerMinutes = min(newValue, BLEConstants.maxSessionMinutes)
            }
        )
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Theme.spaceM) {
                Text("\(vm.sessionTitle) · default \(vm.selectedMode.defaultDurationMinutes) min")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.top, Theme.spaceS)

                if reduceMotion {
                    // Stepper / menu — calmer than spinning drum for Reduce Motion
                    durationStepper
                        .padding(.vertical, Theme.spaceL)
                } else {
                    Picker("Session length", selection: minutesBinding) {
                        ForEach(values, id: \.self) { minutes in
                            Text("\(minutes) min")
                                .tag(minutes)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxHeight: 180)
                    .accessibilityLabel("Session length in minutes")
                    .sensoryFeedback(.selection, trigger: vm.timerMinutes)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.spaceL)
            .background(Theme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Session length")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        vm.timerMinutes = SessionDurationOptions.snap(
                            vm.timerMinutes,
                            for: vm.selectedMode
                        )
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            vm.timerMinutes = SessionDurationOptions.snap(vm.timerMinutes, for: vm.selectedMode)
        }
    }

    private var durationStepper: some View {
        let snapped = SessionDurationOptions.snap(vm.timerMinutes, for: vm.selectedMode)
        let idx = values.firstIndex(of: snapped) ?? 0
        return HStack(spacing: 20) {
            let canDec = idx > 0
            let canInc = idx < values.count - 1
            Button {
                if canDec { vm.timerMinutes = values[idx - 1] }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(canDec ? Theme.textSecondary : Theme.textTertiary.opacity(0.35))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canDec)
            .accessibilityLabel("Decrease duration")

            Text("\(snapped) min")
                .font(.largeTitle.weight(.light).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityLabel("\(snapped) minutes")

            Button {
                if canInc { vm.timerMinutes = values[idx + 1] }
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(canInc ? Theme.textSecondary : Theme.textTertiary.opacity(0.35))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canInc)
            .accessibilityLabel("Increase duration")
        }
        .frame(maxWidth: .infinity)
        .sensoryFeedback(
            reduceMotion ? .impact(weight: .light) : .selection,
            trigger: vm.timerMinutes
        )
    }
}
