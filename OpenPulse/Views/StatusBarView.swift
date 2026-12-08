import SwiftUI

/// Avoids ternary on blurReplace (not on AnyTransition).
private struct ConnectionChipTransition: ViewModifier {
    let reduceMotion: Bool
    func body(content: Content) -> some View {
        if reduceMotion {
            content.transition(.opacity)
        } else {
            content.transition(.blurReplace)
        }
    }
}

struct StatusBarView: View {
    var vm: SessionViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// When true, connection empty state owns the link story — chip would double VO/copy.
    var hideConnectionChip: Bool = false
    /// When true, renders as a compact hardware pill sized to fit beside top utility buttons.
    var compact: Bool = false

    private var showsBattery: Bool { vm.ble.batteryPercentage != nil }
    private var showsConnection: Bool { !hideConnectionChip }
    private var isVisible: Bool { showsConnection || showsBattery }

    var body: some View {
        Group {
            if isVisible {
                HStack(spacing: compact ? 8 : 12) {
                    if showsConnection {
                        connectionControl
                            .animation(
                                reduceMotion ? nil : .easeInOut(duration: 0.3),
                                value: vm.ble.isConnected
                            )
                            .animation(
                                reduceMotion ? nil : .easeInOut(duration: 0.3),
                                value: vm.ble.isReady
                            )
                            .animation(
                                reduceMotion ? nil : .easeInOut(duration: 0.3),
                                value: vm.ble.isBluetoothOff
                            )
                            .animation(
                                reduceMotion ? nil : .easeInOut(duration: 0.3),
                                value: vm.ble.isBluetoothUnauthorized
                            )
                    }

                    if !compact {
                        Spacer(minLength: 0)
                    }

                    if vm.ble.isReady, let quality = vm.ble.linkQuality, (!compact || quality == .weak) {
                        linkInfo(quality)
                    }

                    if let pct = vm.ble.batteryPercentage {
                        batteryInfo(pct)
                    }
                }
                .padding(.horizontal, compact ? 13 : 16)
                .padding(.vertical, compact ? 8 : 10)
                .frame(minHeight: compact ? 36 : nil)
                .wellnessGlass(.regular, in: .capsule)
                .wellnessGlassBorder(in: .capsule)
            }
        }
    }

    @ViewBuilder
    private var connectionControl: some View {
        // Bluetooth unauthorized / off wins over stale Connected flags
        Group {
            if vm.ble.isBluetoothUnauthorized {
                connectionChip(
                    icon: "lock.slash",
                    text: "Permission needed",
                    color: Theme.disconnectedRed,
                    showProgress: false,
                    showDot: false
                )
            } else if vm.ble.isBluetoothOff {
                connectionChip(
                    icon: "antenna.radiowaves.left.and.right.slash",
                    text: ConnectionPresentation.chipText(
                        isBluetoothOff: true, isConnected: false, isReady: false
                    ),
                    color: Theme.disconnectedRed,
                    showProgress: false,
                    showDot: false
                )
            } else if vm.ble.isConnected && vm.ble.isReady {
                connectionChip(
                    icon: nil,
                    text: compact ? "Pulsetto" : ConnectionPresentation.chipText(
                        isBluetoothOff: false, isConnected: true, isReady: true
                    ),
                    color: compact ? Theme.textPrimary : Theme.textSecondary,
                    showProgress: false,
                    showDot: true
                )
            } else if vm.ble.isConnected {
                connectionChip(
                    icon: nil,
                    text: ConnectionPresentation.chipText(
                        isBluetoothOff: false, isConnected: true, isReady: false
                    ),
                    color: Theme.connectedGreen,
                    showProgress: true,
                    showDot: false
                )
            } else {
                connectionChip(
                    icon: nil,
                    text: ConnectionPresentation.chipText(
                        isBluetoothOff: false, isConnected: false, isReady: false
                    ),
                    color: Theme.accentBlue,
                    showProgress: true,
                    showDot: false
                )
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(ConnectionPresentation.accessibilityLabel(
            isBluetoothUnauthorized: vm.ble.isBluetoothUnauthorized,
            isBluetoothOff: vm.ble.isBluetoothOff,
            isConnected: vm.ble.isConnected,
            isReady: vm.ble.isReady
        ))
    }

    @ViewBuilder
    private func connectionChip(
        icon: String?,
        text: String,
        color: Color,
        showProgress: Bool,
        showDot: Bool
    ) -> some View {
        HStack(spacing: 6) {
            if showDot {
                Circle()
                    .fill(Theme.connectedGreen)
                    .frame(width: 7, height: 7)
                    .shadow(
                        color: reduceMotion ? .clear : Theme.connectedGreen.opacity(0.6),
                        radius: 3
                    )
                    .accessibilityHidden(true)
            }
            if showProgress {
                ProgressView()
                    .scaleEffect(0.6)
                    .tint(color)
                    .accessibilityHidden(true)
            }
            if let icon {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.caption2.weight(.medium))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .modifier(ConnectionChipTransition(reduceMotion: reduceMotion))
    }

    /// Signal bars. A weak link also says so, because a drop pauses the session.
    private func linkInfo(_ quality: LinkQuality) -> some View {
        let weak = quality == .weak
        let color = weak ? Theme.accentAmber : Theme.textSecondary
        return HStack(spacing: 4) {
            Image(systemName: "cellularbars", variableValue: quality.bars)
                .font(.caption2)
                .foregroundStyle(color)
                .symbolEffect(.pulse, isActive: weak && !reduceMotion)
            if weak {
                Text("Weak")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(color)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(quality.label)
        .accessibilityHint(quality.hint ?? "")
    }

    private func batteryInfo(_ pct: Int) -> some View {
        let charging = vm.ble.isCharging
        let confirmed = vm.ble.batterySampleConfirmed
        let low = BatteryPresentation.isLow(percent: pct, isCharging: charging)
        let color = low ? Theme.disconnectedRed : (compact ? Theme.connectedGreen : Theme.textSecondary)

        return HStack(spacing: 4) {
            Image(systemName: BatteryPresentation.iconName(percent: pct))
                .font(.caption2)
                .foregroundStyle(color)
                .symbolEffect(.pulse, isActive: low && !reduceMotion)
                .accessibilityHidden(true)

            Text(BatteryPresentation.chipText(percent: pct, sampleConfirmed: confirmed))
                .font(.caption2.monospacedDigit().weight(.medium))
                .foregroundStyle(color)
                .accessibilityHidden(true)

            if charging == true {
                Image(systemName: "bolt.fill")
                    .font(.caption2)
                    .foregroundStyle(Theme.accentTeal)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            BatteryPresentation.accessibilityLabel(
                percent: pct, isCharging: charging, isLow: low, sampleConfirmed: confirmed
            )
        )
    }
}
