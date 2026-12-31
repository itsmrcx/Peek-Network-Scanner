import Foundation
import XCTest
@testable import PeekCore

final class ARPTests: XCTestCase {
    func testEmptyOrGarbageDumpIsIgnored() {
        XCTAssertTrue(ARPProbe.parse([], length: 0).isEmpty)
        XCTAssertTrue(ARPProbe.parse([0, 1, 2, 3, 4, 5], length: 6).isEmpty)
        XCTAssertTrue(ARPProbe.parse([UInt8](repeating: 0xFF, count: 256), length: 256).isEmpty)
    }

    func testReadingCacheNeverThrows() {
        // On Macs and iPhones where the kernel withholds the ARP table this is empty; where it is
        // available the values must look like real unicast MAC addresses.
        let entries = ARPProbe.entries()
        for (ip, mac) in entries {
            XCTAssertNotNil(IPv4Address(ip), "unexpected IP key \(ip)")
            let parts = mac.split(separator: ":")
            XCTAssertEqual(parts.count, 6)
            XCTAssertTrue(parts.allSatisfy { $0.count == 2 && $0.allSatisfy(\.isHexDigit) })
            let first = UInt8(parts[0], radix: 16) ?? 1
            XCTAssertEqual(first & 0x01, 0, "multicast MAC should be skipped")
        }
    }

    func testRaspberryPiAndEspressifAreNamedFromARPMAC() {
        XCTAssertEqual(OUILookup.vendor(forMAC: "B8:27:EB:4A:5B:6C"), "Raspberry Pi")
        XCTAssertEqual(OUILookup.vendor(forMAC: "E4:5F:01:00:11:22"), "Raspberry Pi")
        XCTAssertEqual(OUILookup.vendor(forMAC: "24:0A:C4:AA:BB:CC"), "Espressif")
        var device = LocalDevice(identityKey: "ip:192.168.0.40", ip: "192.168.0.40")
        device.mac = "B8:27:EB:4A:5B:6C"
        device.vendor = OUILookup.vendor(forMAC: device.mac!)
        device.kind = .unknown
        XCTAssertEqual(device.makerLine, "Raspberry Pi")
        XCTAssertEqual(device.resolvedName, "Raspberry Pi device")
    }
}
