import Foundation

/// Parsed UART TX notification from a Pulsetto device.
/// Pure value type so every frame format and malformed payload is unit-tested on macOS.
enum BLEPacket: Equatable, Sendable {
    case charging(Bool)
    case mode(DeviceMode)
    case battery(voltage: Double, percentage: Int)
    case firmware(String)
    case deviceName(String)
}

enum BLEPacketParser {
    /// Parse raw UART TX bytes into a structured packet, or `nil` for unknown/malformed frames.
    static func parse(_ data: Data) -> BLEPacket? {
        guard !data.isEmpty else { return nil }
        let bytes = [UInt8](data)

        // Charging status frame: [0x75, 0x01, 0x30 (not charging) | 0x31 (charging)]
        if bytes.count >= 3, bytes[0] == 0x75, bytes[1] == 0x01 {
            if bytes[2] == 0x31 { return .charging(true) }
            if bytes[2] == 0x30 { return .charging(false) }
            return nil
        }

        guard let text = String(data: data, encoding: .utf8) else { return nil }

        // Stimulation mode notice: "mode:0|A|C|D"
        if let mode = DeviceMode(report: text) {
            return .mode(mode)
        }

        // Battery response: "Batt: 3.95" or "Batt:3.95V"
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("Batt:") {
            let raw = trimmed.dropFirst("Batt:".count).trimmingCharacters(in: .whitespaces)
            let numericChars = raw.prefix(while: { $0.isNumber || $0 == "." })
            guard let voltage = Double(numericChars), voltage.isFinite, voltage > 0 else {
                return nil
            }
            let pct = BLEConstants.batteryPercentage(fromVoltage: voltage)
            return .battery(voltage: voltage, percentage: pct)
        }

        // Device identity replies: "fw:1.1.22" or "Pulsetto_ST_02"
        switch DeviceInfoParser.parse(text) {
        case .firmware(let version):
            return .firmware(version)
        case .name(let name):
            return .deviceName(name)
        case nil:
            return nil
        }
    }
}
