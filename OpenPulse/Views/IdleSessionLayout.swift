import SwiftUI

/// Precision Dial idle screen — hardware-native OLED layout with 60-tick radial dial,
/// compact top utility bar, duration presets, tactile 9-bar intensity meter, and Start CTA.
struct IdleSessionLayout: View {
    var vm: SessionViewModel
    @State private var showModeSheet = false
    @State private var showHistory = false
    @State private var showPrivacySettings = false
    @State private var infoMode: StimulationMode? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var modeAccent: Color {
        if let feeling = vm.selectedFeeling {
            return feeling.accentColor
        }
        return vm.selectedMode.accentColor
    }

    /// Quiet bottom caption combining today's habit & wellness framing.
    private var footerWhisperText: String {
        if vm.minutesToday > 0 {
            return "\(vm.minutesToday) min today · Wellness device control"
        }
        if !vm.recentSessions.isEmpty {
            let week = SessionHistory.minutesThisWeek(from: vm.recentSessions)
            return "\(week) min this week · Wellness device control"
        }
        return "Wellness device control — not a medical treatment."
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: Theme.spaceM) {
                    topBar

                    if !vm.ble.isReady {
                        if reduceMotion {
                            ConnectionEmptyState(vm: vm)
                                .transition(.opacity)
                        } else {
                            ConnectionEmptyState(vm: vm)
                                .transition(.blurReplace)
                        }
                    }

                    if vm.pendingDeactivate {
                        PendingOffBanner(isReady: vm.ble.isReady)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .move(edge: .top).combined(with: .opacity)
                            )
                    }

                    Spacer(minLength: 4)

                    // Center hardware dial + duration presets + optional Pace/Pattern toggle
                    VStack(spacing: 14) {
                        PrecisionDialView(vm: vm) {
                            showModeSheet = true
                        }

                        DurationPresetRow(vm: vm)
                            .animation(
                                reduceMotion ? nil : .easeInOut(duration: 0.25),
                                value: vm.selectedMode
                            )

                        if vm.selectedMode.usesBreathingGuide {
                            advancedSegmented(
                                title: "Pace",
                                selection: Binding(
                                    get: { vm.breathePace },
                                    set: { vm.breathePace = $0 }
                                ),
                                options: BreathePace.allCases,
                                label: { $0.label }
                            )
                        } else if vm.selectedMode == .painRelief {
                            advancedSegmented(
                                title: "Pattern",
                                selection: Binding(
                                    get: { vm.easePattern },
                                    set: { vm.easePattern = $0 }
                                ),
                                options: EasePattern.allCases,
                                label: { $0.label }
                            )
                        }
                    }

                    Spacer(minLength: 8)

                    // Bottom hardware dock: tactile 9-bar meter + Start CTA
                    VStack(spacing: 12) {
                        StrengthCardView(vm: vm, showIdleComfortHint: false)

                        ActionButtonView(vm: vm)

                        Text(footerWhisperText)
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .multilineTextAlignment(.center)
                            .padding(.top, 2)
                    }
                }
                .frame(minHeight: max(0, geo.size.height - Theme.spaceS - (Theme.spaceXL + 4)))
            }
            .contentMargins(.horizontal, Theme.spaceL, for: .scrollContent)
            .contentMargins(.top, Theme.spaceS, for: .scrollContent)
            .contentMargins(.bottom, Theme.spaceXL + 4, for: .scrollContent)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.35),
            value: vm.ble.isReady
        )
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.3),
            value: vm.pendingDeactivate
        )
        .sheet(isPresented: $showModeSheet) {
            ModeSelectSheet(vm: vm)
                .presentationDetents([.medium, .large])
                .preferredColorScheme(.dark)
        }
        .sheet(item: $infoMode) { mode in
            ModeInfoSheet(mode: mode, easePattern: vm.easePattern)
                .presentationDetents([.medium, .large])
                .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showHistory) {
            SessionHistorySheet(sessions: vm.recentSessions) {
                vm.clearSessionHistory()
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showPrivacySettings) {
            SessionPrivacySettingsSheet(vm: vm)
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            StatusBarView(vm: vm, compact: true)

            Spacer(minLength: 8)

            topCircleButton(
                systemImage: "clock.arrow.circlepath",
                label: "Session history",
                hint: vm.recentSessions.isEmpty
                    ? "No sessions yet. Stored only on this device."
                    : "Opens your private session log"
            ) {
                showHistory = true
            }

            if vm.selectedMode != .custom {
                topCircleButton(
                    systemImage: "info.circle",
                    label: "About \(vm.sessionTitle)",
                    hint: "Shows pattern details and research"
                ) {
                    infoMode = vm.effectiveInfoMode
                }
            }

            topCircleButton(
                systemImage: "gearshape",
                label: "Settings",
                hint: "Tapper, Apple Health, notifications, and research. On-device only."
            ) {
                showPrivacySettings = true
            }
        }
    }

    private func topCircleButton(
        systemImage: String,
        label: String,
        hint: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textPrimary.opacity(0.88))
                .frame(width: 38, height: 38)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .wellnessGlass(.regular.interactive(), in: .circle)
        .wellnessGlassBorder(in: .circle)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
    }

    @ViewBuilder
    private func advancedSegmented<T: Hashable & Identifiable>(
        title: String,
        selection: Binding<T>,
        options: [T],
        label: @escaping (T) -> String
    ) -> some View {
        HStack(spacing: 6) {
            ForEach(options) { option in
                let selected = selection.wrappedValue.id == option.id
                Button {
                    selection.wrappedValue = option
                } label: {
                    Text(label(option))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(selected ? .white : Theme.textSecondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .frame(minHeight: 36)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .wellnessGlass(
                    selected
                        ? .regular.tint(modeAccent.opacity(0.32)).interactive()
                        : .regular.tint(Color.white.opacity(0.03)).interactive(),
                    in: .capsule,
                    solid: selected ? modeAccent.opacity(0.32) : Theme.solidSurface
                )
                .wellnessGlassBorder(
                    in: .capsule,
                    color: selected ? modeAccent.opacity(0.65) : Theme.surfaceBorderTop,
                    lineWidth: selected ? 1 : 0.75
                )
                .accessibilityLabel("\(title): \(label(option))")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .sensoryFeedback(
            reduceMotion ? .impact(weight: .light) : .selection,
            trigger: selection.wrappedValue.id
        )
    }
}

// MARK: - Mode select sheet (Still)

struct ModeSelectSheet: View {
    var vm: SessionViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(AutonomicState.pickerCases) { state in
                        modeRow(
                            title: state.primaryMode.name,
                            subtitle: state.whenToUse,
                            icon: state.icon,
                            accent: state.accentColor,
                            selected: isFeelingSelected(state)
                        ) {
                            vm.selectFeeling(state)
                            dismiss()
                        }
                    }

                    modeRow(
                        title: "Custom",
                        subtitle: "Manual timer and intensity",
                        icon: "slider.horizontal.3",
                        accent: Theme.textSecondary,
                        selected: vm.selectedMode == .custom && vm.selectedFeeling == nil
                    ) {
                        vm.selectMode(.custom)
                        dismiss()
                    }
                } header: {
                    Text("Session")
                } footer: {
                    Text("Five sessions plus Custom. Stress is the default. Wellness only — not a medical treatment.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func isFeelingSelected(_ state: AutonomicState) -> Bool {
        if vm.selectedMode == .custom { return false }
        if let feeling = vm.selectedFeeling {
            return feeling == state
        }
        return AutonomicState.pickerFeeling(for: vm.selectedMode) == state
    }

    private func modeRow(
        title: String,
        subtitle: String,
        icon: String,
        accent: Color,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(width: 36, height: 36)
                    .background(accent.opacity(0.15), in: .circle)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.accentTeal)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.solidSurfaceElevated.opacity(0.6))
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Mode info

struct ModeInfoSheet: View {
    let mode: StimulationMode
    var easePattern: EasePattern = .wave
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Image(systemName: mode.icon)
                            .font(.title2)
                            .foregroundStyle(mode.accentColor)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(mode.name)
                                .font(.headline)
                                .foregroundStyle(Theme.textPrimary)

                            if !mode.evidenceLevel.isEmpty {
                                Text(mode.evidenceLevel)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(mode.accentColor.opacity(0.8))
                            }
                        }
                    }

                    Text(mode.summary)
                        .font(.body)
                        .foregroundStyle(Theme.textSecondary)

                    if let research = mode.research(easePattern: easePattern) {
                        ModeResearchCard(research: research)
                    }

                    Text("For general wellness only. Not intended to diagnose, treat, cure, or prevent any disease. Consult a clinician if you have questions.")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)

                    if !mode.researchLinks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("RESEARCH")
                                .font(Theme.sectionLabel)
                                .foregroundStyle(Theme.textTertiary)
                                .tracking(1.5)

                            ForEach(mode.researchLinks, id: \.url) { link in
                                if let url = URL(string: link.url) {
                                    Link(destination: url) {
                                        HStack {
                                            Text(link.label)
                                                .font(.callout)
                                                .foregroundStyle(Theme.accentBlue)
                                                .multilineTextAlignment(.leading)

                                            Spacer()

                                            Image(systemName: "arrow.up.right")
                                                .font(.caption)
                                                .foregroundStyle(Theme.accentBlue.opacity(0.6))
                                        }
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                    }
                                    .accessibilityLabel(link.label)
                                    .accessibilityHint("Opens in browser")
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.backgroundGradient.ignoresSafeArea())
            .navigationTitle(mode.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
