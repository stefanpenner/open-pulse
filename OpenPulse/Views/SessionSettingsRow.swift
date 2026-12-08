import SwiftUI
import UIKit

/// Privacy + notifications sheet — Mindful Minutes and session end alerts.
/// Still idle opens this via gear; duration/intensity live on the main shell.
struct SessionPrivacySettingsSheet: View {
    var vm: SessionViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showsResearch = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Optional local ticks (on-device synth — no streaming / accounts)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("TAPPER")
                            .font(Theme.sectionLabel)
                            .foregroundStyle(Theme.textTertiary)
                            .tracking(1.5)
                            .accessibilityAddTraits(.isHeader)

                        Toggle(isOn: Binding(
                            get: { vm.ambientMusicEnabled },
                            set: { vm.setAmbientMusicEnabled($0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Tick-tock sound")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text("Soft left-right tick-tock during sessions, like tappers. On-device only — no streaming or accounts. Off by default.")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Theme.accentTeal)
                        .accessibilityHint("Optional. Plays only while a session runs in the foreground.")

                        Divider().overlay(Theme.surfaceDivider)

                        Toggle(isOn: Binding(
                            get: { vm.hapticTicksEnabled },
                            set: { vm.setHapticTicksEnabled($0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Haptic taps")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text("The phone taps on the same beat: a sharp tap for left, a soft tap for right. Hold the phone or keep it in a pocket. Off by default.")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Theme.accentTeal)
                        .accessibilityHint("Optional. Taps only while a session runs in the foreground.")

                        Divider().overlay(Theme.surfaceDivider)

                        Toggle(isOn: Binding(
                            get: { vm.joyConEnabled },
                            set: { vm.setJoyConEnabled($0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Use Joy-Con")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(!vm.hapticTicksEnabled
                                     ? "Turn on Haptic taps first to use Joy-Cons."
                                     : (vm.joyConEnabled
                                        ? vm.joyConStatus
                                        : "Hold one Joy-Con in each hand. Each taps its own side. Off by default."))
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Theme.accentTeal)
                        .disabled(!vm.hapticTicksEnabled)
                        .opacity(vm.hapticTicksEnabled ? 1 : 0.5)
                        .accessibilityHint("Optional. Needs Haptic taps. Pair your Joy-Cons in Bluetooth settings first.")

                        if vm.hapticTicksEnabled || vm.joyConEnabled {
                            JoyConPairingCard(vm: vm)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .wellnessContentSurface(in: .rect(cornerRadius: Theme.cornerCard))

                    // Privacy-first Health integration (write-only Mindful Minutes)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("APPLE HEALTH")
                            .font(Theme.sectionLabel)
                            .foregroundStyle(Theme.textTertiary)
                            .tracking(1.5)
                            .accessibilityAddTraits(.isHeader)

                        Toggle(isOn: Binding(
                            get: { vm.mindfulMinutesEnabled },
                            set: { vm.setMindfulMinutesEnabled($0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Save Mindful Minutes")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text("Writes Breathe sessions (1+ min) to Health. Never reads your data.")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Theme.accentTeal)
                        .accessibilityHint("Optional. Open Pulse only writes mindful minutes when enabled.")
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .wellnessContentSurface(in: .rect(cornerRadius: Theme.cornerCard))

                    // Opt-in session end alert (local only — no tracking)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("NOTIFICATIONS")
                            .font(Theme.sectionLabel)
                            .foregroundStyle(Theme.textTertiary)
                            .tracking(1.5)
                            .accessibilityAddTraits(.isHeader)

                        Toggle(isOn: Binding(
                            get: { vm.sessionEndAlertsEnabled },
                            set: { vm.setSessionEndAlertsEnabled($0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Session end alert")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text("Optional local reminder when a session finishes in the background. Never leaves your device.")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Theme.accentTeal)
                        .accessibilityHint("Optional. On-device notification only. No accounts or tracking.")

                        Divider().overlay(Theme.surfaceDivider)

                        Toggle(isOn: Binding(
                            get: { vm.sessionRemindersEnabled },
                            set: { vm.setSessionRemindersEnabled($0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Session reminders")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text("Optional morning and evening nudge. Never shames you for missing a day.")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Theme.accentTeal)
                        .accessibilityHint("Optional local reminders only. No accounts or tracking.")

                        if vm.notificationsDenied {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(SessionEndNotifier.deniedHelpText())
                                    .font(.caption2)
                                    .foregroundStyle(Theme.accentAmber)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityLabel(SessionEndNotifier.deniedHelpText())
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    Link("Open Settings", destination: url)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Theme.accentTeal)
                                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                        .accessibilityLabel("Open Settings")
                                        .accessibilityHint("Opens iOS Settings for Open Pulse notifications")
                                }
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .wellnessContentSurface(in: .rect(cornerRadius: Theme.cornerCard))

                    VStack(spacing: 6) {
                        Text(PrivacyTrustCopy.nothingLeavesPhone)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                        Text(PrivacyTrustCopy.privateByDesign)
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)

                    Button { showsResearch = true } label: {
                        HStack {
                            Image(systemName: "book.closed")
                                .foregroundStyle(Theme.accentTeal)
                                .accessibilityHidden(true)
                            Text("Research and safety")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textTertiary)
                                .accessibilityHidden(true)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .wellnessContentSurface(in: .rect(cornerRadius: Theme.cornerCard))
                    .accessibilityHint("Shows the safety rules and how research and user feedback shaped the app.")

                    VStack(alignment: .leading, spacing: 8) {
                        Text("LEGAL")
                            .font(Theme.sectionLabel)
                            .foregroundStyle(Theme.textTertiary)
                            .tracking(1.5)
                            .accessibilityAddTraits(.isHeader)

                        Text("For general wellness device control only. Open Pulse is not a medical device and does not diagnose, treat, cure, or prevent any disease. Do not use with implanted medical devices such as a pacemaker, or against your hardware maker’s safety instructions.")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("Open Pulse is an independent, unofficial open-source app under the MIT License. It is not made by, endorsed by, or affiliated with Pulsetto or Nintendo. Pulsetto, Joy-Con, and Apple Health are trademarks of their respective owners.")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .wellnessContentSurface(in: .rect(cornerRadius: Theme.cornerCard))

                    DeviceInfoFooter(ble: vm.ble)
                }
                .padding(16)
            }
            .background(Theme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                vm.refreshSessionEndAlertAuthorization()
                vm.setJoyConPairingVisible(true)
            }
            .onDisappear { vm.setJoyConPairingVisible(false) }
            .sheet(isPresented: $showsResearch) { ResearchSafetySheet() }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}

/// Calm pairing help for Joy-Cons: state per side, three steps, a test, and a link to Settings.
private struct JoyConPairingCard: View {
    var vm: SessionViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(JoyConPairing.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityAddTraits(.isHeader)

            ForEach(vm.joyConPairingRows, id: \.side) { row in
                Label(row.text, systemImage: row.isReady ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.caption)
                    .foregroundStyle(row.isReady ? Theme.accentTeal : Theme.textTertiary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(row.accessibilityLabel)
            }

            VStack(alignment: .leading, spacing: 4) {
                ForEach(JoyConPairing.steps, id: \.self) { step in
                    Text(step)
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    joyConActionButtons
                }
                VStack(alignment: .leading, spacing: 4) {
                    joyConActionButtons
                }
            }

            Text(JoyConPairing.settingsNote)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private var joyConActionButtons: some View {
        Button(JoyConPairing.testButtonTitle) { vm.testJoyConTaps() }
            .font(.caption.weight(.semibold))
            .foregroundStyle(vm.canTestJoyCon ? Theme.accentTeal : Theme.textTertiary)
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .disabled(!vm.canTestJoyCon)
            .accessibilityHint(JoyConPairing.testHint)

        if let url = URL(string: UIApplication.openSettingsURLString) {
            Link(JoyConPairing.settingsLinkTitle, destination: url)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accentTeal)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .accessibilityHint(JoyConPairing.settingsNote)
        }
    }
}

/// Quiet footer: device name and firmware, when the device has told us.
private struct DeviceInfoFooter: View {
    var ble: DeviceState

    var body: some View {
        if let text = DeviceInfoParser.footer(name: ble.deviceName, firmware: ble.firmwareVersion) {
            Text(text)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Device " + text)
        }
    }
}
