import Foundation
import Observation

/// Shared BLE link surface for production (`BluetoothManager`) and tests (`MockDeviceTransport`).
/// Uses Observation (`@Observable`) so SwiftUI tracks exact per-property reads and
/// link/battery callbacks fire post-mutation (`didSet`), eliminating Combine `willSet` races.
@Observable
@MainActor
class DeviceState: NSObject {
    var isConnected = false
    var isScanning = false
    var isReady = false {
        didSet {
            if isReady != oldValue {
                onReadyChanged?(isReady)
            }
        }
    }
    var batteryPercentage: Int? {
        didSet {
            if !suppressBatteryCallbacks, batteryPercentage != oldValue {
                onBatteryStateChanged?()
            }
        }
    }
    var batteryVoltage: Double?
    var isCharging: Bool? {
        didSet {
            if !suppressBatteryCallbacks, isCharging != oldValue {
                onBatteryStateChanged?()
            }
        }
    }
    var isBluetoothOff = false
    var isBluetoothUnauthorized = false
    /// True after a Batt: reply on the current link. Cached % after disconnect is unconfirmed.
    var batterySampleConfirmed = false {
        didSet {
            if !suppressBatteryCallbacks, batterySampleConfirmed != oldValue {
                onBatteryStateChanged?()
            }
        }
    }
    /// Signal level from RSSI reads on the current link. Nil when no link.
    var linkQuality: LinkQuality?

    /// Last known from the `v` and `i` replies. Kept after a disconnect: the device is the same
    /// paired unit, and the footer only shows identity. The next link overwrites them.
    var firmwareVersion: String?
    var deviceName: String?

    /// Last "mode:" the pack reported on this link. Nil until seen; cleared on disconnect.
    var deviceMode: DeviceMode?

    @ObservationIgnored private var suppressBatteryCallbacks = false

    /// Reset per-link telemetry atomically during link transitions without firing spurious
    /// mid-transition `onBatteryStateChanged` callbacks before `isReady` settles.
    func resetLinkTelemetry(clearBatteryPercentage: Bool = false) {
        suppressBatteryCallbacks = true
        defer { suppressBatteryCallbacks = false }
        batterySampleConfirmed = false
        isCharging = nil
        deviceMode = nil
        batteryVoltage = nil
        if clearBatteryPercentage {
            batteryPercentage = nil
        }
    }

    @ObservationIgnored var onReadyChanged: (@MainActor (Bool) -> Void)?
    @ObservationIgnored var onBatteryStateChanged: (@MainActor () -> Void)?
    @ObservationIgnored var onModeReport: (@MainActor (DeviceMode) -> Void)?
    @ObservationIgnored var onDisconnect: (@MainActor () -> Void)?
    @ObservationIgnored var onCommandSent: (@MainActor (String) -> Void)?
    @ObservationIgnored var onNotification: (@MainActor () -> Void)?
    @ObservationIgnored var onWriteFailed: (@MainActor (String) -> Void)?
    @ObservationIgnored var onWriteSucceeded: (@MainActor (String) -> Void)?

    /// True while a withResponse write is in-flight or queued.
    var hasPendingWrites: Bool { false }

    /// True while channel/strength program traffic is outstanding (excludes status queries).
    var hasPendingProgramWrites: Bool { false }

    func sendCommand(_ command: String) {
        onCommandSent?(command)
    }

    func sendCommands(_ commands: [String]) {
        for cmd in commands {
            sendCommand(cmd)
        }
    }

    /// Drop waiting non-deactivate commands. Never abandons in-flight withResponse.
    func cancelProgramWrites() {}
}

extension DeviceState: DeviceTransport {}
