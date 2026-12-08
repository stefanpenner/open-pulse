import SwiftUI

/// First-run intro — short, wellness-framed, industry-standard pattern.
struct OnboardingView: View {
    var onContinue: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var iconBadgeSize: CGFloat = 36

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [Theme.accentTeal.opacity(0.28), Theme.accentCerulean.opacity(0.12), .clear],
                                    center: .center,
                                    startRadius: 6,
                                    endRadius: 48
                                )
                            )
                            .frame(width: 92, height: 92)
                            .accessibilityHidden(true)

                        Image(systemName: "waveform.path.ecg")
                            .font(.largeTitle.weight(.light))
                            .imageScale(.large)
                            .foregroundStyle(Theme.accentTeal)
                            .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
                            .accessibilityHidden(true)
                    }

                    Text("Open Pulse")
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)

                    Text("Independent Bluetooth control.\nNo accounts. No tracking.")
                        .font(.body)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                }
                .padding(.top, 12)

                VStack(alignment: .leading, spacing: 16) {
                    onboardingRow(
                        icon: "heart.fill",
                        title: "Choose a session",
                        detail: "Stress, Breathe, Sleep, Focus, or Ease — plus Custom."
                    )
                    onboardingRow(
                        icon: "slider.horizontal.3",
                        title: "Set time & intensity",
                        detail: SessionDurationOptions.softStartComfortHint
                    )
                    onboardingRow(
                        icon: "lock.shield",
                        title: "Stay private",
                        detail: "Mindful Minutes and end alerts stay opt-in. Open Settings anytime from the home screen."
                    )
                    onboardingRow(
                        icon: "antenna.radiowaves.left.and.right",
                        title: "Connect your device",
                        detail: "Turn on Bluetooth and keep your compatible device nearby — it connects automatically."
                    )
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Content checklist — glass reserved for Continue control
                .wellnessContentSurface(in: .rect(cornerRadius: 20))
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Text("For general wellness only — not a medical device.\nIndependent open-source app, not affiliated with Pulsetto.")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("For general wellness only, not a medical device. Independent open-source app, not affiliated with Pulsetto.")

                Button(action: onContinue) {
                    Text("Continue")
                        .font(Theme.buttonLabel)
                        .foregroundStyle(Theme.onAccentInk)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 54)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .wellnessGlass(
                    .regular.tint(Theme.accentTeal).interactive(),
                    in: .capsule,
                    solid: Theme.accentTeal
                )
                .accessibilityLabel("Continue to app")
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 20)
            .background(
                LinearGradient(
                    colors: [Theme.backgroundBottom.opacity(0), Theme.backgroundBottom.opacity(0.95), Theme.backgroundBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea(edges: .bottom)
            )
        }
        .background(Theme.backgroundGradient.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func onboardingRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accentTeal)
                .frame(width: iconBadgeSize, height: iconBadgeSize)
                .background(Theme.accentTeal.opacity(0.14), in: .circle)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    OnboardingView(onContinue: {})
}
