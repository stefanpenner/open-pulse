import SwiftUI
import UIKit

/// Industry-standard empty state when the device is not ready.
/// Surfaces the real blocker instead of only a tiny status chip.
struct ConnectionEmptyState: View {
    var vm: SessionViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var title: String {
        if vm.ble.isBluetoothUnauthorized {
            return "Bluetooth permission needed"
        }
        return ConnectionPresentation.emptyTitle(
            isBluetoothOff: vm.ble.isBluetoothOff,
            isConnected: vm.ble.isConnected,
            isReady: vm.ble.isReady
        )
    }

    private var detail: String {
        if vm.ble.isBluetoothUnauthorized {
            return "Allow Bluetooth in Settings so Open Pulse can find your Pulsetto."
        }
        return ConnectionPresentation.emptyDetail(
            isBluetoothOff: vm.ble.isBluetoothOff,
            isConnected: vm.ble.isConnected,
            isReady: vm.ble.isReady,
            batteryPercent: vm.ble.batteryPercentage,
            isCharging: vm.ble.isCharging,
            batterySampleConfirmed: vm.ble.batterySampleConfirmed
        )
    }

    private var isBlocked: Bool {
        vm.ble.isBluetoothOff || vm.ble.isBluetoothUnauthorized
    }

    private var icon: String {
        if vm.ble.isBluetoothUnauthorized {
            return "lock.shield"
        }
        if vm.ble.isBluetoothOff {
            return "antenna.radiowaves.left.and.right.slash"
        }
        return "dot.radiowaves.left.and.right"
    }

    private var iconTint: Color {
        isBlocked ? Theme.disconnectedRed : Theme.accentTeal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: icon)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(iconTint)
                    .symbolEffect(
                        .variableColor.iterative,
                        isActive: !reduceMotion && !isBlocked && !vm.ble.isReady
                    )
                    .frame(width: 42, height: 42)
                    .background(iconTint.opacity(0.14), in: .circle)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            if vm.ble.isBluetoothUnauthorized,
               let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: url)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.onAccentInk)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 38)
                    .background(Theme.accentTeal, in: .capsule)
                    .accessibilityHint("Opens iOS Settings to allow Bluetooth for Open Pulse")
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Content surface — glass reserved for controls
        .wellnessContentSurface(in: .rect(cornerRadius: Theme.cornerCard))
    }
}
