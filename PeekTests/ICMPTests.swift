import Foundation
import XCTest
@testable import PeekCore

final class ICMPTests: XCTestCase {
    func testEchoRequestHeaderAndLength() {
        let packet = ICMPProbe.makeEchoRequest(identifier: 0x1234, sequence: 0x0007)
        let bytes = [UInt8](packet)
        XCTAssertEqual(packet.count, 8 + ICMPProbe.payload.count)
        XCTAssertEqual(bytes[0], 8) // echo request
        XCTAssertEqual(bytes[1], 0)
        XCTAssertEqual(Array(bytes[4..<8]), [0x12, 0x34, 0x00, 0x07])
        XCTAssertEqual(Array(bytes[8...]), ICMPProbe.payload)
    }

    func testEchoRequestCarriesAValidChecksum() {
        let bytes = [UInt8](ICMPProbe.makeEchoRequest(identifier: 42, sequence: 9))
        XCTAssertEqual(ICMPProbe.checksum(bytes), 0)
        let withCorruption = bytes.enumerated().map { $0.offset == 8 ? $0.element ^ 0xFF : $0.element }
        XCTAssertNotEqual(ICMPProbe.checksum(withCorruption), 0)
    }

    func testChecksumMatchesRFC1071Example() {
        let header: [UInt8] = [
            0x45, 0x00, 0x00, 0x73, 0x00, 0x00, 0x40, 0x00,
            0x40, 0x11, 0x00, 0x00, 0xC0, 0xA8, 0x00, 0x01,
            0xC0, 0xA8, 0x00, 0xC7
        ]
        XCTAssertEqual(ICMPProbe.checksum(header), 0xB861)
    }

    func testRecognisesBareEchoReplyForOurSequence() {
        let reply: [UInt8] = [0, 0, 0, 0, 0x12, 0x34, 0x00, 0x07, 0x50, 0x65, 0x65, 0x6B]
        XCTAssertTrue(ICMPProbe.isEchoReply(Data(reply), sequence: 7))
        XCTAssertFalse(ICMPProbe.isEchoReply(Data(reply), sequence: 8))
        var request = reply
        request[0] = 8
        XCTAssertFalse(ICMPProbe.isEchoReply(Data(request), sequence: 7))
    }

    func testReplyMustComeFromThePingedAddress() {
        func storage(_ ip: String) -> (sockaddr_storage, in_addr) {
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            inet_pton(AF_INET, ip, &address.sin_addr)
            var from = sockaddr_storage()
            withUnsafeMutableBytes(of: &from) { raw in
                raw.storeBytes(of: address, as: sockaddr_in.self)
            }
            return (from, address.sin_addr)
        }
        let (realReply, realTarget) = storage("192.168.0.166")
        let (otherReply, otherTarget) = storage("192.168.0.50")
        XCTAssertTrue(ICMPProbe.isFromTarget(realReply, target: realTarget))
        XCTAssertFalse(ICMPProbe.isFromTarget(realReply, target: otherTarget), "a fast responder must not make another address look alive")
        XCTAssertFalse(ICMPProbe.isFromTarget(otherReply, target: realTarget))
        XCTAssertFalse(ICMPProbe.isFromTarget(sockaddr_storage(), target: realTarget), "empty storage is not an IPv4 reply")
    }

    func testSkipsRawIPv4HeaderWhenPresent() {
        var packet = [UInt8](repeating: 0, count: 20)
        packet[0] = 0x45
        packet += [0, 0, 0, 0, 0x12, 0x34, 0x00, 0x07, 0x50, 0x65, 0x65, 0x6B]
        XCTAssertTrue(ICMPProbe.isEchoReply(Data(packet), sequence: 7))
        XCTAssertFalse(ICMPProbe.isEchoReply(Data(packet), sequence: 1))
    }

    func testRejectsTruncatedOrEmptyDatagrams() {
        XCTAssertFalse(ICMPProbe.isEchoReply(Data(), sequence: 1))
        XCTAssertFalse(ICMPProbe.isEchoReply(Data([0, 0, 0]), sequence: 1))
        XCTAssertFalse(ICMPProbe.isEchoReply(Data([0x45, 0, 0, 0]), sequence: 1))
    }
}
