import SwiftUI

struct ContentView: View {
    var vm: SessionViewModel
    @State private var showOnboarding: Bool
    @State private var wasInBackground = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase

    init(vm: SessionViewModel) {
        self.vm = vm
        _showOnboarding = State(initialValue: !AppPreferences.hasCompletedOnboarding())
    }

    private var isActive: Bool { vm.isRunning || vm.isPaused }

    private var accentColor: Color {
        if let feeling = vm.selectedFeeling {
            return feeling.accentColor
        }
        return vm.selectedMode.accentColor
    }

    var body: some View {
        ZStack {
            Theme.backgroundGradient
                .ignoresSafeArea()

            // Layered aqua-to-cerulean ambient bloom matching the Resonance Ribbon icon
            RadialGradient(
                colors: [accentColor.opacity(Theme.modeBloomOpacity), Theme.accentCerulean.opacity(0.08), .clear],
                center: UnitPoint(x: 0.5, y: 0.28),
                startRadius: 30,
                endRadius: 390
            )
            .ignoresSafeArea()
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: vm.selectedMode)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: vm.selectedFeeling)

            GlassEffectContainer {
                Group {
                    if isActive {
                        sessionTransition(ActiveSessionLayout(vm: vm))
                    } else {
                        sessionTransition(IdleSessionLayout(vm: vm))
                    }
                }
                .animation(
                    reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.15),
                    value: isActive
                )
            }
        }
        .preferredColorScheme(.dark)
        .overlay(alignment: .top) {
            if let banner = vm.completionBanner {
                Button {
                    dismissCompletionBanner()
                } label: {
                    Text(banner)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        // Status toast (content), not interactive control glass
                        .wellnessContentSurface(
                            in: .capsule,
                            color: Theme.accentTeal.opacity(0.85)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 56)
                .transition(
                    reduceMotion
                        ? AnyTransition.opacity
                        : .move(edge: .top).combined(with: .opacity)
                )
                .accessibilityLabel(banner)
                .accessibilityHint("Double tap to dismiss")
                .task(id: banner) {
                    AccessibilityNotification.Announcement(banner).post()
                    let delay: Duration = voiceOverEnabled ? .seconds(5.0) : .seconds(2.5)
                    try? await Task.sleep(for: delay)
                    guard !Task.isCancelled else { return }
                    dismissCompletionBanner()
                }
            }
        }
        .animation(
            reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.2),
            value: vm.completionBanner
        )
        .sensoryFeedback(trigger: vm.completionBanner) { _, new in
            guard new != nil else { return nil }
            return reduceMotion ? .impact(weight: .light) : .success
        }
        // Device off confirmed via write ACK only (not start/resume clearing pending)
        .sensoryFeedback(trigger: vm.deviceOffConfirmedToken) { old, new in
            guard new > old else { return nil }
            return reduceMotion ? .impact(weight: .light) : .success
        }
        // Mounted on root ContentView so haptics fire even while StatusBarView is hidden.
        .sensoryFeedback(trigger: vm.ble.isReady) { old, new in
            guard !old && new else { return nil }
            return reduceMotion ? .impact(weight: .light) : .success
        }
        .sensoryFeedback(trigger: vm.ble.isConnected) { old, new in
            guard old && !new else { return nil }
            return reduceMotion ? .impact(weight: .light) : .warning
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView {
                AppPreferences.markOnboardingCompleted()
                showOnboarding = false
                SessionActionBridge.shared.bind(vm)
            }
            .interactiveDismissDisabled()
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            handleScenePhaseChange(from: oldPhase, to: newPhase)
        }
        // Live Activity intents + wall complete use SessionActionBridge only;
        // defer binding until onboarding is done so Start cannot fire behind the cover.
        .onAppear {
            if !showOnboarding {
                SessionActionBridge.shared.bind(vm)
            }
            if scenePhase == .active, vm.isBackgrounded {
                wasInBackground = false
                vm.handleForegroundTransition()
                vm.refreshSessionEndAlertAuthorization()
            }
        }
        .onChange(of: vm.ble.isReady) { _, ready in
            if ready { SessionActionBridge.shared.drainPending() }
        }
        // Battery-read grace / sample can flip canStart without a ready edge
        .onChange(of: vm.canStart) { _, can in
            if can { SessionActionBridge.shared.drainPending() }
        }
    }

    @ViewBuilder
    private func sessionTransition<Content: View>(_ content: Content) -> some View {
        if reduceMotion {
            content.transition(.opacity)
        } else {
            content.transition(.blurReplace)
        }
    }

    private func dismissCompletionBanner() {
        if reduceMotion {
            vm.clearCompletionBanner()
        } else {
            withAnimation(.easeOut(duration: 0.35)) {
                vm.clearCompletionBanner()
            }
        }
    }

    private func handleScenePhaseChange(from oldPhase: ScenePhase, to newPhase: ScenePhase) {
        if newPhase == .background {
            wasInBackground = true
            vm.handleBackgroundTransition()
        } else if newPhase == .active, (wasInBackground || oldPhase == .background || vm.isBackgrounded) {
            wasInBackground = false
            vm.handleForegroundTransition()
            // User may have flipped system notification permission while away
            vm.refreshSessionEndAlertAuthorization()
        }
    }
}

#Preview {
    ContentView(vm: SessionViewModel(ble: DeviceState()))
}
