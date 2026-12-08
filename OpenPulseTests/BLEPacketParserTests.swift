import Foundation
import Testing
@testable import OpenPulse

@Suite("BLEPacketParser")
struct BLEPacketParserTests {
    @Test("Charging frames parse 0x31 as true, 0x30 as false, others as nil")
    func chargingFrames() {
        #expect(BLEPacketParser.parse(Data([0x75, 0x01, 0x31])) == .charging(true))
        #expect(BLEPacketParser.parse(Data([0x75, 0x01, 0x30])) == .charging(false))
        #expect(BLEPacketParser.parse(Data([0x75, 0x01, 0x32])) == nil)
        #expect(BLEPacketParser.parse(Data([0x75, 0x01])) == nil)
    }

    @Test("Mode report frames parse all hardware modes")
    func modeReports() {
        #expect(BLEPacketParser.parse(Data("mode:0\r\n".utf8)) == .mode(.off))
        #expect(BLEPacketParser.parse(Data("mode:A\n".utf8)) == .mode(.left))
        #expect(BLEPacketParser.parse(Data("mode:C\n".utf8)) == .mode(.right))
        #expect(BLEPacketParser.parse(Data("mode:D\n".utf8)) == .mode(.bilateral))
        #expect(BLEPacketParser.parse(Data("mode:Z\n".utf8)) == nil)
    }

    @Test("Battery frames parse voltage and official curve percentage")
    func batteryFrames() {
        #expect(BLEPacketParser.parse(Data("Batt: 3.90\r\n".utf8)) == .battery(voltage: 3.9, percentage: 100))
        #expect(BLEPacketParser.parse(Data("Batt:3.70V\n".utf8)) == .battery(voltage: 3.7, percentage: 50))
        #expect(BLEPacketParser.parse(Data("Batt: 3.30".utf8)) == .battery(voltage: 3.3, percentage: 0))
        #expect(BLEPacketParser.parse(Data("Batt: 0.00".utf8)) == nil)
        #expect(BLEPacketParser.parse(Data("Batt: ???".utf8)) == nil)
        #expect(BLEPacketParser.parse(Data("Batt: 3.7.1".utf8)) == nil)
    }

    @Test("Device info frames parse firmware and name")
    func deviceInfoFrames() {
        #expect(BLEPacketParser.parse(Data("fw:1.1.22\r\n".utf8)) == .firmware("1.1.22"))
        #expect(BLEPacketParser.parse(Data("Pulsetto_ST_02\n".utf8)) == .deviceName("Pulsetto_ST_02"))
    }

    @Test("Empty, invalid UTF-8, and unknown payloads return nil")
    func unknownPayloads() {
        #expect(BLEPacketParser.parse(Data()) == nil)
        #expect(BLEPacketParser.parse(Data([0xFF, 0xFE, 0xFD])) == nil)
        #expect(BLEPacketParser.parse(Data("OK\n".utf8)) == nil)
    }
}
