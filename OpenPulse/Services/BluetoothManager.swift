import Foundation
@preconcurrency import CoreBluetooth
import os
import UIKit

/// Bridges non-Sendable CoreBluetooth values across isolation (queue is `.main`).
private struct BLEUncheckedBox<T>: @unchecked Sendable {
    let value: T
}

@MainActor
final class BluetoothManager: DeviceState {
    private static let lastPeripheralKey = "ble.lastPeripheralUUID"
    private static let writeWatchdogSeconds: TimeInterval = 6

    /// Single source of truth for the BLE connection lifecycle.
    /// Entering any new state cancels the previous state's `phaseTask`, making
    /// overlapping scan/backoff/connect timeout tasks structurally impossible.
    private enum ConnectionState {
        case idle
        case bluetoothOff
        case unauthorized
        case restoring(CBPeripheral)
        case scanning
        case backoff
        case connecting(CBPeripheral, armTimeout: Bool)
        case discovering(CBPeripheral, rx: CBCharacteristic?)
        case ready(CBPeripheral, rx: CBCharacteristic)

        var peripheral: CBPeripheral? {
            switch self {
            case .restoring(let p), .connecting(let p, _), .discovering(let p, _), .ready(let p, _):
                return p
            case .idle, .bluetoothOff, .unauthorized, .scanning, .backoff:
                return nil
            }
        }

        var rxCharacteristic: CBCharacteristic? {
            switch self {
            case .discovering(_, let rx): return rx
            case .ready(_, let rx): return rx
            default: return nil
            }
        }

        var isConnected: Bool {
            switch self {
            case .discovering, .ready: return true
            default: return false
            }
        }

        var isReady: Bool {
            if case .ready = self { return true }
            return false
        }

        var isScanning: Bool {
            if case .scanning = self { return true }
            return false
        }
    }

    private let logger = Logger(subsystem: "io.github.stefanpenner.OpenPulse", category: "BLE")
    private var centralManager: CBCentralManager!
    private var state: ConnectionState = .idle
    /// Pure single-flight queue (see `SerialBLEWriteQueue` / BLEWriteQueue.tla).
    private var serialQueue = SerialBLEWriteQueue()
    /// Invalidates stale didWrite after cleanup (does not rely on abandoned callbacks arriving).
    private var writeFence = WriteEpochFence()
    /// Single timeout/retry timer owned by the current `ConnectionState`.
    private var phaseTask: Task<Void, Never>?
    private var writeWatchdogTask: Task<Void, Never>?
    private var statusQueryTask: Task<Void, Never>?
    private var rssiTask: Task<Void, Never>?
    private var rssiMeter = LinkQualityMeter()
    private var retryCount = 0
    private var intentionalDisconnect = false

    override init() {
        super.init()
        // State restoration: re-attach UART after jetsam so pending-off / session
        // reassert can run (Session.tla KillRestoreExpire + bluetooth-central).
        centralManager = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [
                CBCentralManagerOptionRestoreIdentifierKey: BLEConstants.centralRestoreIdentifier
            ]
        )
    }

    // MARK: - Public API

    func scan() {
        switch state {
        case .scanning, .connecting, .discovering, .ready, .restoring:
            return
        case .idle, .backoff, .bluetoothOff, .unauthorized:
            break
        }

        guard centralManager.state == .poweredOn else {
            logger.warning("Cannot scan — Bluetooth not powered on, will scan when ready")
            if centralManager.state == .poweredOff {
                transition(to: .bluetoothOff)
            } else if centralManager.state == .unauthorized {
                transition(to: .unauthorized)
            }
            return
        }

        // While backgrounded, iOS ignores unfiltered scans (withServices: nil).
        // Reconnect directly to the last known peripheral handle instead.
        if UIApplication.shared.applicationState == .background,
           let uuidString = UserDefaults.standard.string(forKey: Self.lastPeripheralKey),
           let uuid = UUID(uuidString: uuidString),
           let known = centralManager.retrievePeripherals(withIdentifiers: [uuid]).first {
            logger.info("Background reconnect to known peripheral \(known.name ?? uuidString)")
            intentionalDisconnect = false
            // Do not cancel after 10s: CoreBluetooth keeps pending direct connects alive across suspension.
            transition(to: .connecting(known, armTimeout: false))
            centralManager.connect(known, options: nil)
            return
        }

        logger.info("Starting scan...")
        transition(to: .scanning)
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
    }

    func disconnect() {
        retryCount = 0
        stopRadioScanIfNeeded()
        let wasConnected = state.isConnected
        let active = state.peripheral
        intentionalDisconnect = false
        if let active, centralManager.state == .poweredOn {
            centralManager.cancelPeripheralConnection(active)
        }
        transition(to: .idle)
        if wasConnected {
            onDisconnect?()
        }
    }

    override func sendCommand(_ command: String) {
        // Notify first so unit tests can observe intent without a live peripheral.
        onCommandSent?(command)
        guard case .ready = state else {
            logger.warning("Cannot send — not ready")
            return
        }
        serialQueue.enqueue(command)
        pumpWriteQueue()
    }

    /// Drop waiting program/status cmds before a safety off.
    /// Never abandons in-flight withResponse — CB single-flight (BLEWriteQueue.tla).
    override func cancelProgramWrites() {
        serialQueue.cancelProgramWrites()
    }

    override func sendCommands(_ commands: [String]) {
        guard !commands.isEmpty else { return }
        for cmd in commands {
            sendCommand(cmd)
        }
    }

    override var hasPendingWrites: Bool {
        serialQueue.hasPending
    }

    override var hasPendingProgramWrites: Bool {
        serialQueue.hasPendingProgramWrites
    }

    func stopScan() {
        stopRadioScanIfNeeded()
        if case .scanning = state {
            transition(to: .idle)
        }
    }

    func stopAutoScan() {
        retryCount = 0
        stopRadioScanIfNeeded()
        switch state {
        case .scanning, .backoff:
            transition(to: .idle)
        default:
            break
        }
    }

    // MARK: - State Machine

    private func transition(to next: ConnectionState) {
        let previous = state
        phaseTask?.cancel()
        phaseTask = nil

        if previous.isScanning, !next.isScanning {
            stopRadioScanIfNeeded()
        }

        // Release delegate if we are dropping a peripheral handle.
        if let oldPeripheral = previous.peripheral, oldPeripheral !== next.peripheral {
            oldPeripheral.delegate = nil
        }

        // Tear down link traffic whenever leaving ready (or dropping peripheral).
        let clearedLink = (previous.isReady && !next.isReady) || (previous.peripheral != nil && next.peripheral == nil)
        if clearedLink {
            clearWriteQueue()
            statusQueryTask?.cancel()
            statusQueryTask = nil
            stopRSSIPolling()
            resetLinkTelemetry(clearBatteryPercentage: false)
        }

        state = next
        if let p = next.peripheral {
            p.delegate = self
        }

        // Update all non-callback link flags, telemetry, and phase tasks BEFORE committing
        // `isReady` so synchronous `onReadyChanged` observers see consistent state and cannot
        // have re-entrant transitions clobbered by trailing mutations.
        isScanning = next.isScanning
        isConnected = next.isConnected
        isBluetoothOff = {
            if case .bluetoothOff = next { return true }
            return false
        }()
        isBluetoothUnauthorized = {
            if case .unauthorized = next { return true }
            return false
        }()

        switch next {
        case .bluetoothOff, .unauthorized:
            retryCount = 0
            resetLinkTelemetry(clearBatteryPercentage: true)
        case .idle, .restoring:
            break
        case .scanning:
            armScanTimeout()
        case .backoff:
            armBackoffRetry()
        case .connecting(_, let armTimeout):
            if armTimeout {
                armHandshakeTimeout()
            }
        case .discovering:
            armHandshakeTimeout()
        case .ready:
            retryCount = 0
            if !previous.isReady {
                resetLinkTelemetry(clearBatteryPercentage: false)
            }
            startRSSIPolling()
            scheduleLinkStatusQueries()
        }

        // Final commit: triggers `onReadyChanged` only after all state and tasks are settled.
        isReady = next.isReady
    }

    private func stopRadioScanIfNeeded() {
        if centralManager.state == .poweredOn {
            centralManager.stopScan()
        }
    }

    private func armScanTimeout() {
        phaseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(BLEConstants.scanTimeout))
            guard !Task.isCancelled, let self, case .scanning = self.state else { return }
            self.logger.info("Scan timed out, will retry (attempt \(self.retryCount + 1))")
            self.transition(to: .backoff)
        }
    }

    private func armBackoffRetry() {
        retryCount += 1
        let delay = retryCount <= 1 ? 0.0 : min(Double(retryCount) * BLEConstants.scanRetryDelay, 10.0)
        phaseTask = Task { [weak self] in
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
            }
            guard !Task.isCancelled, let self, case .backoff = self.state else { return }
            self.scan()
        }
    }

    private func armHandshakeTimeout() {
        phaseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(BLEConstants.scanTimeout))
            guard !Task.isCancelled, let self else { return }
            switch self.state {
            case .connecting(let p, _), .discovering(let p, _):
                self.logger.warning("Connect/handshake timed out — retrying")
                let wasConnected = self.state.isConnected
                self.intentionalDisconnect = false
                if self.centralManager.state == .poweredOn {
                    self.centralManager.cancelPeripheralConnection(p)
                }
                // Canceling a pending (.connecting) peripheral may not emit didDisconnectPeripheral.
                self.transition(to: .backoff)
                if wasConnected {
                    self.onDisconnect?()
                }
            default:
                break
            }
        }
    }

    // MARK: - Write Queue

    private func pumpWriteQueue() {
        guard case .ready(let peripheral, let rxCharacteristic) = state else {
            writeFence.invalidate()
            serialQueue.clear()
            return
        }
        guard let command = serialQueue.beginWrite() else { return }
        guard let data = command.data(using: .utf8) else {
            _ = serialQueue.finishWrite()
            writeFence.finish()
            pumpWriteQueue()
            return
        }
        writeFence.beginWrite()
        let stamp = writeFence.issuedStamp
        peripheral.writeValue(data, for: rxCharacteristic, type: .withResponse)
        armWriteWatchdog(stamp: stamp)
        logger.debug("Sent: \(command.trimmingCharacters(in: .whitespacesAndNewlines))")
    }

    private func armWriteWatchdog(stamp: UInt64) {
        writeWatchdogTask?.cancel()
        writeWatchdogTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.writeWatchdogSeconds))
            guard !Task.isCancelled, let self else { return }
            guard self.writeFence.accepts(stamp), self.serialQueue.inFlight != nil else { return }
            let cmd = self.serialQueue.finishWrite() ?? ""
            self.writeFence.finish()
            self.logger.error("Write timed out — resetting link cmd=\(cmd.trimmingCharacters(in: .whitespacesAndNewlines))")
            if let stalled = self.state.peripheral {
                self.intentionalDisconnect = false
                if self.centralManager.state == .poweredOn {
                    self.centralManager.cancelPeripheralConnection(stalled)
                }
            }
            // Transition to backoff BEFORE callbacks so SessionViewModel sees `isReady == false`
            // and cannot re-enqueue writes onto the stalled peripheral.
            self.transition(to: .backoff)
            if !cmd.isEmpty {
                self.onWriteFailed?(cmd)
            }
            self.onDisconnect?()
        }
    }

    private func clearWriteQueue() {
        writeWatchdogTask?.cancel()
        writeWatchdogTask = nil
        // Invalidate first so any late didWrite cannot finish a post-reconnect write
        writeFence.invalidate()
        serialQueue.clear()
    }

    // MARK: - Polling & Status

    private func sendLinkStatusQueries() {
        sendCommand(BLEConstants.batteryQueryCommand)
        sendCommand(BLEConstants.chargingQueryCommand)
        sendCommand(BLEConstants.firmwareQueryCommand)
        sendCommand(BLEConstants.deviceNameQueryCommand)
    }

    private func scheduleLinkStatusQueries() {
        statusQueryTask?.cancel()
        statusQueryTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled, let self, self.isReady else { return }
            self.sendLinkStatusQueries()
        }
    }

    private func startRSSIPolling() {
        rssiTask?.cancel()
        rssiTask = Task { [weak self] in
            while !Task.isCancelled, let self, case .ready(let peripheral, _) = self.state {
                peripheral.readRSSI()
                try? await Task.sleep(for: .seconds(LinkQuality.pollSeconds))
            }
        }
    }

    private func stopRSSIPolling() {
        rssiTask?.cancel()
        rssiTask = nil
        rssiMeter.reset()
        linkQuality = nil
    }

    private func failHandshake(_ peripheral: CBPeripheral, reason: String) {
        logger.error("\(reason)")
        let wasConnected = state.isConnected
        intentionalDisconnect = false
        if centralManager.state == .poweredOn {
            centralManager.cancelPeripheralConnection(peripheral)
        }
        transition(to: .backoff)
        if wasConnected {
            onDisconnect?()
        }
    }

    private func handleRadioUnavailable(_ target: ConnectionState) {
        let hadLink = state.peripheral != nil
        stopRadioScanIfNeeded()
        transition(to: target)
        if hadLink {
            onDisconnect?()
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothManager: CBCentralManagerDelegate {
    nonisolated func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let box = BLEUncheckedBox(
            value: dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        )
        MainActor.assumeIsolated {
            self.handleRestoredPeripherals(box.value)
        }
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let cbState = central.state
        MainActor.assumeIsolated {
            logger.info("Bluetooth state: \(cbState.rawValue)")
            switch cbState {
            case .poweredOn:
                switch state {
                case .restoring(let restored):
                    resumeRestoredPeripheral(restored)
                case .idle, .bluetoothOff, .unauthorized:
                    scan()
                default:
                    break
                }
            case .unknown, .resetting:
                // Transient startup/reset: preserve any pending restore until poweredOn arrives.
                if case .restoring = state { return }
                handleRadioUnavailable(.idle)
            case .poweredOff:
                handleRadioUnavailable(.bluetoothOff)
            case .unauthorized:
                handleRadioUnavailable(.unauthorized)
            case .unsupported:
                handleRadioUnavailable(.bluetoothOff)
            @unknown default:
                handleRadioUnavailable(.bluetoothOff)
            }
        }
    }

    /// Re-bind UART after iOS relaunches the app for bluetooth-central restore.
    /// `willRestoreState` fires before `.poweredOn`, so defer CB commands until `.poweredOn`.
    @MainActor
    private func handleRestoredPeripherals(_ peripherals: [CBPeripheral]) {
        guard !peripherals.isEmpty else {
            logger.info("BLE restore: no peripherals in state")
            return
        }
        let match = peripherals.first(where: { ($0.name ?? "").hasPrefix(BLEConstants.deviceNamePrefix) })
            ?? peripherals.first
        guard let match else { return }

        logger.info("BLE restore: reattaching \(match.name ?? match.identifier.uuidString)")
        UserDefaults.standard.set(match.identifier.uuidString, forKey: Self.lastPeripheralKey)
        intentionalDisconnect = false

        if centralManager.state == .poweredOn {
            resumeRestoredPeripheral(match)
        } else {
            transition(to: .restoring(match))
        }
    }

    @MainActor
    private func resumeRestoredPeripheral(_ match: CBPeripheral) {
        let shouldArmTimeout = UIApplication.shared.applicationState != .background
        switch match.state {
        case .connected:
            if let uart = match.services?.first(where: { $0.uuid == BLEConstants.uartServiceUUID }),
               let chars = uart.characteristics,
               let rx = chars.first(where: { $0.uuid == BLEConstants.uartRXCharUUID }),
               let tx = chars.first(where: { $0.uuid == BLEConstants.uartTXCharUUID }) {
                if tx.isNotifying {
                    transition(to: .ready(match, rx: rx))
                    return
                }
                transition(to: .discovering(match, rx: rx))
                match.setNotifyValue(true, for: tx)
                return
            }
            transition(to: .discovering(match, rx: nil))
            match.discoverServices([BLEConstants.uartServiceUUID])
        case .connecting:
            transition(to: .connecting(match, armTimeout: shouldArmTimeout))
        case .disconnected, .disconnecting:
            transition(to: .connecting(match, armTimeout: shouldArmTimeout))
            centralManager.connect(match, options: nil)
        @unknown default:
            transition(to: .connecting(match, armTimeout: shouldArmTimeout))
            centralManager.connect(match, options: nil)
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let advertised = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = advertised ?? peripheral.name
        guard let name, name.hasPrefix(BLEConstants.deviceNamePrefix) else { return }

        let pBox = BLEUncheckedBox(value: peripheral)
        let cBox = BLEUncheckedBox(value: central)
        MainActor.assumeIsolated {
            guard case .scanning = self.state else { return }
            logger.info("Found device: \(name)")
            intentionalDisconnect = false
            transition(to: .connecting(pBox.value, armTimeout: true))
            cBox.value.connect(pBox.value, options: nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let pBox = BLEUncheckedBox(value: peripheral)
        MainActor.assumeIsolated {
            switch self.state {
            case .connecting(let p, _), .restoring(let p):
                guard p === pBox.value else { return }
            default:
                return
            }
            logger.info("Connected to \(pBox.value.name ?? "unknown")")
            UserDefaults.standard.set(pBox.value.identifier.uuidString, forKey: Self.lastPeripheralKey)
            transition(to: .discovering(pBox.value, rx: nil))
            pBox.value.discoverServices([BLEConstants.uartServiceUUID])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let pBox = BLEUncheckedBox(value: peripheral)
        let desc = error?.localizedDescription ?? "unknown"
        MainActor.assumeIsolated {
            guard pBox.value === self.state.peripheral else { return }
            logger.error("Failed to connect: \(desc)")
            transition(to: .backoff)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let pBox = BLEUncheckedBox(value: peripheral)
        let desc = error?.localizedDescription ?? "clean"
        MainActor.assumeIsolated {
            guard pBox.value === self.state.peripheral else { return }
            logger.info("Disconnected: \(desc)")
            let wasIntentional = intentionalDisconnect
            intentionalDisconnect = false
            transition(to: wasIntentional ? .idle : .backoff)
            onDisconnect?()
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BluetoothManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let pBox = BLEUncheckedBox(value: peripheral)
        let errDesc = error?.localizedDescription
        MainActor.assumeIsolated {
            guard case .discovering(let p, _) = self.state, p === pBox.value else { return }
            if let errDesc {
                failHandshake(pBox.value, reason: "Service discovery failed: \(errDesc)")
                return
            }
            guard let service = pBox.value.services?.first(where: { $0.uuid == BLEConstants.uartServiceUUID }) else {
                failHandshake(pBox.value, reason: "UART service not found — disconnecting to retry")
                return
            }
            pBox.value.discoverCharacteristics(
                [BLEConstants.uartRXCharUUID, BLEConstants.uartTXCharUUID],
                for: service
            )
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let pBox = BLEUncheckedBox(value: peripheral)
        let sBox = BLEUncheckedBox(value: service)
        let errDesc = error?.localizedDescription
        MainActor.assumeIsolated {
            guard case .discovering(let p, _) = self.state,
                  p === pBox.value,
                  sBox.value.uuid == BLEConstants.uartServiceUUID else { return }
            if let errDesc {
                failHandshake(pBox.value, reason: "Characteristic discovery failed: \(errDesc)")
                return
            }
            guard let characteristics = sBox.value.characteristics else {
                failHandshake(pBox.value, reason: "No UART characteristics returned")
                return
            }

            var rxChar: CBCharacteristic?
            var txChar: CBCharacteristic?
            for char in characteristics {
                if char.uuid == BLEConstants.uartRXCharUUID {
                    rxChar = char
                    logger.info("RX characteristic found")
                } else if char.uuid == BLEConstants.uartTXCharUUID {
                    txChar = char
                }
            }

            guard let rx = rxChar, let tx = txChar else {
                failHandshake(pBox.value, reason: "UART RX/TX characteristic missing — disconnecting to retry")
                return
            }

            if tx.isNotifying {
                logger.info("TX already notifying (restore) — marking ready")
                transition(to: .ready(pBox.value, rx: rx))
            } else {
                logger.info("TX characteristic found, subscribing")
                transition(to: .discovering(pBox.value, rx: rx))
                pBox.value.setNotifyValue(true, for: tx)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        let pBox = BLEUncheckedBox(value: peripheral)
        let cBox = BLEUncheckedBox(value: characteristic)
        let errDesc = error?.localizedDescription
        MainActor.assumeIsolated {
            guard pBox.value === self.state.peripheral,
                  cBox.value.uuid == BLEConstants.uartTXCharUUID else { return }
            if let errDesc {
                failHandshake(pBox.value, reason: "Notification subscription failed: \(errDesc)")
                return
            }
            guard cBox.value.isNotifying else {
                failHandshake(pBox.value, reason: "TX notifications disabled unexpectedly — disconnecting to retry")
                return
            }
            if case .ready = self.state {
                return
            }
            guard case .discovering(_, let rx?) = self.state else {
                failHandshake(pBox.value, reason: "RX characteristic missing on notification ready")
                return
            }
            logger.info("TX notifications active")
            transition(to: .ready(pBox.value, rx: rx))
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard error == nil else { return }
        let rssi = RSSI.intValue
        let pBox = BLEUncheckedBox(value: peripheral)
        MainActor.assumeIsolated {
            guard pBox.value === self.state.peripheral, self.isReady else { return }
            self.linkQuality = self.rssiMeter.add(rssi: rssi)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == BLEConstants.uartRXCharUUID else { return }
        let pBox = BLEUncheckedBox(value: peripheral)
        let errDesc = error?.localizedDescription
        MainActor.assumeIsolated {
            let stamp = self.writeFence.issuedStamp
            guard pBox.value === self.state.peripheral else { return }
            guard self.writeFence.accepts(stamp) else { return }
            guard self.serialQueue.inFlight != nil else {
                self.writeFence.finish()
                return
            }

            self.writeWatchdogTask?.cancel()
            self.writeWatchdogTask = nil
            let cmd = self.serialQueue.finishWrite() ?? ""
            self.writeFence.finish()
            if let errDesc {
                self.logger.error("Write failed: \(errDesc) cmd=\(cmd.trimmingCharacters(in: .whitespacesAndNewlines))")
                self.onWriteFailed?(cmd)
            } else if !cmd.isEmpty {
                self.onWriteSucceeded?(cmd)
            }
            self.pumpWriteQueue()
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil,
              characteristic.uuid == BLEConstants.uartTXCharUUID,
              let data = characteristic.value else { return }

        let pBox = BLEUncheckedBox(value: peripheral)
        let packet = BLEPacketParser.parse(data)

        MainActor.assumeIsolated {
            guard pBox.value === self.state.peripheral else { return }

            // Apply telemetry and mode notices BEFORE onNotification so
            // handleBLENotification sees fresh state and cannot mask mode:0.
            switch packet {
            case .charging(let charging):
                self.isCharging = charging
            case .mode(let mode):
                self.deviceMode = mode
                self.onModeReport?(mode)
            case .battery(let voltage, let percentage):
                self.batteryVoltage = voltage
                self.batteryPercentage = percentage
                self.batterySampleConfirmed = true
            case .firmware(let version):
                self.firmwareVersion = version
            case .deviceName(let name):
                self.deviceName = name
            case nil:
                break
            }

            self.onNotification?()
        }
    }
}
