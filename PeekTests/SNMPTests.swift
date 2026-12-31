import Foundation
import XCTest
@testable import PeekCore

final class SNMPTests: XCTestCase {
    func testGetRequestMatchesKnownEncoding() {
        let packet = SNMPProbe.getRequest()
        let expected: [UInt8] = [
            0x30, 0x34, 0x02, 0x01, 0x00, 0x04, 0x06, 0x70, 0x75, 0x62, 0x6C, 0x69, 0x63,
            0xA0, 0x27, 0x02, 0x01, 0x01, 0x02, 0x01, 0x00, 0x02, 0x01, 0x00,
            0x30, 0x1C,
            0x30, 0x0C, 0x06, 0x08, 0x2B, 0x06, 0x01, 0x02, 0x01, 0x01, 0x01, 0x00, 0x05, 0x00,
            0x30, 0x0C, 0x06, 0x08, 0x2B, 0x06, 0x01, 0x02, 0x01, 0x01, 0x05, 0x00, 0x05, 0x00
        ]
        XCTAssertEqual(Array(packet), expected)
    }

    func testParsesSysNameFromGetResponse() {
        let reply = Self.response(sysDescr: "Linux router 5.4", sysName: "Living Room Router")
        let values = SNMPProbe.parseResponse(reply)
        XCTAssertEqual(values["1.3.6.1.2.1.1.5.0"], "Living Room Router")
        XCTAssertEqual(values["1.3.6.1.2.1.1.1.0"], "Linux router 5.4")
        XCTAssertEqual(SNMPProbe.sysName(fromResponse: reply), "Living Room Router")
    }

    func testParsesSystemNameAndDescriptionTogether() {
        let reply = Self.response(sysDescr: "Linux raspberrypi 6.6.31+rpt-rpi-v8 #1 SMP", sysName: "raspberrypi")
        let system = SNMPProbe.system(fromResponse: reply)
        XCTAssertEqual(system.name, "raspberrypi")
        XCTAssertEqual(system.description, "Linux raspberrypi 6.6.31+rpt-rpi-v8 #1 SMP")
        XCTAssertEqual(SNMPProbe.sysDescr(fromResponse: reply), system.description)
        XCTAssertFalse(system.isEmpty)
        XCTAssertTrue(SNMPProbe.system(fromResponse: Data()).isEmpty)
    }

    func testRejectsErrorResponsesAndGarbage() {
        XCTAssertNil(SNMPProbe.sysName(fromResponse: Data([0x30, 0x03, 0x02, 0x01, 0x00])))
        XCTAssertNil(SNMPProbe.sysName(fromResponse: Data("HTTP/1.1 400 Bad Request".utf8)))
        XCTAssertNil(SNMPProbe.sysName(fromResponse: Data()))
        let error = Self.response(sysDescr: nil, sysName: nil, errorStatus: 2)
        XCTAssertNil(SNMPProbe.sysName(fromResponse: error))
    }

    func testTrimsControlCharactersInDeviceStrings() {
        let reply = Self.response(sysDescr: nil, sysName: "  FRITZ!Box\u{0}\u{7}7590  ")
        XCTAssertEqual(SNMPProbe.sysName(fromResponse: reply), "FRITZ!Box 7590")
    }

    // MARK: - Fixture helpers

    private static func response(sysDescr: String?, sysName: String?, errorStatus: Int = 0) -> Data {
        var bindings: [UInt8] = []
        if let sysDescr { bindings += varbind(SNMPProbe.sysDescrOID, value: sysDescr) }
        if let sysName { bindings += varbind(SNMPProbe.sysNameOID, value: sysName) }
        let pdu = tlv(0xA2, int(7) + int(errorStatus) + int(0) + tlv(0x30, bindings))
        return Data(tlv(0x30, int(1) + octet(Array("public".utf8)) + pdu))
    }

    private static func varbind(_ oid: [UInt64], value: String) -> [UInt8] {
        tlv(0x30, encodeOID(oid) + octet(Array(value.utf8)))
    }

    private static func tlv(_ tag: UInt8, _ content: [UInt8]) -> [UInt8] {
        var bytes: [UInt8] = [tag]
        let count = content.count
        if count < 0x80 {
            bytes.append(UInt8(count))
        } else if count < 0x100 {
            bytes += [0x81, UInt8(count)]
        } else {
            bytes += [0x82, UInt8(count >> 8), UInt8(count & 0xFF)]
        }
        return bytes + content
    }

    private static func int(_ value: Int) -> [UInt8] {
        tlv(0x02, [UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)])
    }

    private static func octet(_ bytes: [UInt8]) -> [UInt8] {
        tlv(0x04, bytes)
    }

    private static func encodeOID(_ arcs: [UInt64]) -> [UInt8] {
        var body: [UInt8] = [UInt8(arcs[0] * 40 + arcs[1])]
        for arc in arcs.dropFirst(2) {
            var value = arc
            var chunk: [UInt8] = [UInt8(value & 0x7F)]
            value >>= 7
            while value > 0 {
                chunk.insert(UInt8(value & 0x7F) | 0x80, at: 0)
                value >>= 7
            }
            body += chunk
        }
        return tlv(0x06, body)
    }
}
