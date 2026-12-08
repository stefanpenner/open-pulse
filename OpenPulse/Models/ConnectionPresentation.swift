import Foundation

/// Pure connection status copy (StatusBar / empty state a11y).
enum ConnectionPresentation {
    /// VoiceOver / user-facing link state (matches StatusBar chip).
    static func accessibilityLabel(
        isBluetoothUnauthorized: Bool = false,
        isBluetoothOff: Bool,
        isConnected: Bool,
        isReady: Bool
    ) -> String {
        if isBluetoothUnauthorized { return "Bluetooth permission needed" }
        if isBluetoothOff { return "Bluetooth Off" }
        if isConnected && isReady { return "Connected" }
        if isConnected { return "Connecting" }
        return "Searching for device"
    }

    /// Short chip text (UI).
    static func chipText(
        isBluetoothOff: Bool,
        isConnected: Bool,
        isReady: Bool
    ) -> String {
        if isBluetoothOff { return "Bluetooth Off" }
        if isConnected && isReady { return "Connected" }
        if isConnected { return "Connecting…" }
        return "Searching…"
    }

    /// Full-width empty-state title when device is not ready.
    static func emptyTitle(
        isBluetoothOff: Bool,
        isConnected: Bool,
        isReady: Bool
    ) -> String {
        if isBluetoothOff { return "Bluetooth is off" }
        if isConnected && isReady { return "Connected" }
        if isConnected { return "Finishing connection" }
        return "Looking for your Pulsetto"
    }

    /// Guidance under the empty-state title.
    static func emptyDetail(
        isBluetoothOff: Bool,
        isConnected: Bool,
        isReady: Bool,
        batteryPercent: Int? = nil,
        isCharging: Bool? = nil,
        batterySampleConfirmed: Bool = true
    ) -> String {
        if isBluetoothOff {
            return "Turn on Bluetooth in Control Center, then come back."
        }
        if isConnected && isReady {
            return "Device is ready for a session."
        }
        // Battery honesty while searching/connecting (Still empty state)
        if let pct = batteryPercent {
            let percent = max(0, min(100, pct))
            if BatteryPresentation.isEmpty(percent: pct) {
                return noted(
                    "Battery is empty — charge your Pulsetto before a session.",
                    confirmed: batterySampleConfirmed
                )
            }
            if BatteryPresentation.isLow(percent: pct, isCharging: isCharging) {
                return noted(
                    "Battery low (\(percent)%). Session may end early — charge soon.",
                    confirmed: batterySampleConfirmed
                )
            }
            if !batterySampleConfirmed {
                return "Last battery \(percent)% — confirming after reconnect."
            }
        }
        if isConnected {
            return "Almost there — setting up the device link."
        }
        return "Wear the device and keep it nearby. We’ll connect automatically."
    }

    private static func noted(_ text: String, confirmed: Bool) -> String {
        confirmed ? text : "\(text) (last known)"
    }
}
