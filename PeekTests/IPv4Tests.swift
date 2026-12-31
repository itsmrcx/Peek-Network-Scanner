import Foundation
import XCTest
@testable import PeekCore

final class IPv4Tests: XCTestCase {
    func testParsesDottedQuad() {
        XCTAssertEqual(IPv4Address("192.168.1.10")?.raw, 0xC0A8010A)
        XCTAssertEqual(IPv4Address("0.0.0.0")?.raw, 0)
        XCTAssertEqual(IPv4Address("255.255.255.255")?.raw, 0xFFFFFFFF)
        XCTAssertEqual(IPv4Address(" 10.0.0.1 ")?.string, "10.0.0.1")
    }

    func testRejectsMalformedAddresses() {
        XCTAssertNil(IPv4Address(""))
        XCTAssertNil(IPv4Address("192.168.1"))
        XCTAssertNil(IPv4Address("192.168.1.256"))
        XCTAssertNil(IPv4Address("192.168.01.1"))
        XCTAssertNil(IPv4Address("192.168.1.1.1"))
        XCTAssertNil(IPv4Address("a.b.c.d"))
        XCTAssertNil(IPv4Address("192.168..1"))
        XCTAssertNil(IPv4Address("-1.0.0.0"))
        XCTAssertNil(IPv4Address("192.168.1.1/24"))
    }

    func testReplacingLastOctet() {
        let base = IPv4Address("192.168.1.55")!
        XCTAssertEqual(base.replacingLastOctet(1).string, "192.168.1.1")
        XCTAssertEqual(base.replacingLastOctet(254).string, "192.168.1.254")
    }

    func testNetworkOrderRoundTrip() {
        let address = IPv4Address("10.20.30.40")!
        XCTAssertEqual(IPv4Address(networkOrderBytes: address.networkOrder), address)
        XCTAssertEqual(address.networkOrder, UInt32(bigEndian: address.raw))
    }

    func testSlash24SubnetMaths() {
        let subnet = IPv4Subnet(address: IPv4Address("192.168.1.37")!, prefix: 24)!
        XCTAssertEqual(subnet.networkAddress.string, "192.168.1.0")
        XCTAssertEqual(subnet.broadcastAddress.string, "192.168.1.255")
        XCTAssertEqual(subnet.usableHostCount, 254)
        XCTAssertEqual(subnet.cidrLabel, "192.168.1.0/24")
        XCTAssertTrue(subnet.contains(IPv4Address("192.168.1.1")!))
        XCTAssertTrue(subnet.contains(IPv4Address("192.168.1.254")!))
        XCTAssertFalse(subnet.contains(IPv4Address("192.168.2.1")!))
        XCTAssertEqual(subnet.scanAddresses().count, 254)
        XCTAssertEqual(subnet.scanAddresses().first?.string, "192.168.1.1")
        XCTAssertEqual(subnet.scanAddresses().last?.string, "192.168.1.254")
    }

    func testNetmaskInitialiser() {
        let subnet = IPv4Subnet(address: IPv4Address("172.20.5.9")!, netmask: IPv4Address("255.255.255.0")!)
        XCTAssertEqual(subnet?.prefix, 24)
        XCTAssertEqual(subnet?.networkAddress.string, "172.20.5.0")
        XCTAssertNil(IPv4Subnet(address: IPv4Address("10.0.0.1")!, netmask: IPv4Address("255.0.255.0")!))
        XCTAssertNil(IPv4Subnet(address: IPv4Address("10.0.0.1")!, prefix: 33))
    }

    func testPointToPointAndHostSubnets() {
        let slash30 = IPv4Subnet(address: IPv4Address("10.0.0.5")!, prefix: 30)!
        XCTAssertEqual(slash30.usableHostCount, 2)
        XCTAssertEqual(slash30.allHosts().map(\.string), ["10.0.0.5", "10.0.0.6"])
        XCTAssertEqual(slash30.scanAddresses().map(\.string), ["10.0.0.5", "10.0.0.6"])

        let slash31 = IPv4Subnet(address: IPv4Address("10.0.0.4")!, prefix: 31)!
        XCTAssertEqual(slash31.allHosts().count, 2)

        let slash32 = IPv4Subnet(address: IPv4Address("10.0.0.7")!, prefix: 32)!
        XCTAssertEqual(slash32.allHosts().map(\.string), ["10.0.0.7"])
    }

    func testLargeSubnetNarrowsToLocalSlash24() {
        let big = IPv4Subnet(address: IPv4Address("10.42.7.99")!, prefix: 16)!
        XCTAssertEqual(big.usableHostCount, 65534)
        // allHosts refuses to allocate tens of thousands of entries by default.
        XCTAssertTrue(big.allHosts().isEmpty)
        let addresses = big.scanAddresses()
        XCTAssertEqual(addresses.count, 254)
        XCTAssertEqual(addresses.first?.string, "10.42.7.1")
        XCTAssertEqual(addresses.last?.string, "10.42.7.254")
        XCTAssertTrue(addresses.contains(IPv4Address("10.42.7.99")!))
        XCTAssertFalse(addresses.contains(IPv4Address("10.42.8.1")!))
    }

    func testUsableHostCountBoundaries() {
        XCTAssertEqual(IPv4Subnet(address: IPv4Address("192.168.0.1")!, prefix: 0)!.usableHostCount, Int(UInt32.max) - 1)
        XCTAssertEqual(IPv4Subnet(address: IPv4Address("192.168.0.1")!, prefix: 29)!.usableHostCount, 6)
        XCTAssertEqual(IPv4Subnet.mask(forPrefix: 0), 0)
        XCTAssertEqual(IPv4Subnet.mask(forPrefix: 32), 0xFFFFFFFF)
        XCTAssertEqual(IPv4Subnet.mask(forPrefix: 20), 0xFFFFF000)
    }
}
