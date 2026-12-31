import Foundation
import XCTest
@testable import PeekCore

final class LookupTests: XCTestCase {
    // MARK: OUI

    func testOUIVendorLookupNormalisesSeparators() {
        // Apple has registered 3C:22:FB among many other prefixes.
        XCTAssertEqual(OUILookup.vendor(forMAC: "3c:22:fb:12:34:56"), "Apple")
        XCTAssertEqual(OUILookup.vendor(forMAC: "3C-22-FB-AA-BB-CC"), "Apple")
        XCTAssertEqual(OUILookup.vendor(forMAC: "3c22fbaabbcc"), "Apple")
        XCTAssertEqual(OUILookup.prefix(fromMAC: "3C:22:FB:12:34:56"), "3C22FB")
        XCTAssertNil(OUILookup.vendor(forMAC: "not a mac"))
        XCTAssertNil(OUILookup.vendor(forMAC: "3C:22"))
    }

    func testOUITableIsPopulatedAndWellFormed() {
        XCTAssertGreaterThan(OUILookup.vendors.count, 10_000)
        for (prefix, vendor) in OUILookup.vendors {
            XCTAssertEqual(prefix.count, 6, "prefix \(prefix) should be six hex digits")
            XCTAssertTrue(prefix.allSatisfy { $0.isHexDigit && !$0.isLowercase })
            XCTAssertFalse(vendor.isEmpty)
        }
        // A sample of common makers should all resolve.
        let sample = ["Apple", "Samsung", "Espressif", "TP-Link", "Raspberry Pi", "Hikvision", "Sonos", "Ubiquiti", "Synology", "MikroTik"]
        let present = Set(OUILookup.vendors.values)
        for maker in sample {
            XCTAssertTrue(present.contains(maker), "missing maker \(maker)")
        }
    }

    func testOUISpotChecks() {
        // TP-Link 50:C7:BF and Espressif 24:0A:C4 are long-standing registrations.
        XCTAssertEqual(OUILookup.vendor(forMAC: "50:C7:BF:00:11:22"), "TP-Link")
        XCTAssertEqual(OUILookup.vendor(forMAC: "24:0A:C4:11:22:33"), "Espressif")
        // A locally administered unicast prefix should not normally be assigned by the IEEE.
        XCTAssertNil(OUILookup.vendor(forMAC: "02:00:00:00:00:01"))
    }

    // MARK: Bluetooth SIG lookups

    func testBLECompanyLookup() {
        XCTAssertEqual(BLECompanyLookup.name(for: 0x004C), "Apple, Inc.")
        XCTAssertEqual(BLECompanyLookup.name(for: 0x0006), "Microsoft")
        XCTAssertEqual(BLECompanyLookup.name(for: 0x0000), "Ericsson AB")
        XCTAssertNil(BLECompanyLookup.name(for: 0xFFFF))
    }

    func testBLEServiceLookupStandardAndCustom() {
        XCTAssertEqual(BLEServiceLookup.standard[0x180D], "Heart Rate")
        XCTAssertEqual(BLEServiceLookup.standard[0x180F], "Battery")
        XCTAssertEqual(BLEServiceLookup.standard[0x1812], "Human Interface Device")
        XCTAssertNotNil(BLEServiceLookup.custom["6E400001-B5A3-F393-E0A9-E50E24DCCA9E"])
    }

    // MARK: Signal maths

    func testSignalBarsBoundaries() {
        XCTAssertEqual(BLESignal.bars(rssi: -30), 4)
        XCTAssertEqual(BLESignal.bars(rssi: -55), 4)
        XCTAssertEqual(BLESignal.bars(rssi: -55.1), 3)
        XCTAssertEqual(BLESignal.bars(rssi: -67), 3)
        XCTAssertEqual(BLESignal.bars(rssi: -67.1), 2)
        XCTAssertEqual(BLESignal.bars(rssi: -80), 2)
        XCTAssertEqual(BLESignal.bars(rssi: -80.1), 1)
        XCTAssertEqual(BLESignal.bars(rssi: -100), 1)
        XCTAssertEqual(BLESignal.qualityLabel(rssi: -50), "Excellent")
        XCTAssertEqual(BLESignal.qualityLabel(rssi: -62), "Good")
        XCTAssertEqual(BLESignal.qualityLabel(rssi: -75), "Fair")
        XCTAssertEqual(BLESignal.qualityLabel(rssi: -90), "Weak")
    }

    func testDistanceEstimate() {
        // At the reference TX power the estimate should be exactly one metre.
        XCTAssertEqual(BLESignal.estimatedDistance(rssi: -59, txPowerAtOneMeter: -59), 1.0, accuracy: 0.0001)
        // Default TX power when the device does not advertise one.
        XCTAssertEqual(BLESignal.estimatedDistance(rssi: -59, txPowerAtOneMeter: nil), 1.0, accuracy: 0.0001)
        // 20 dB weaker should be about ten times farther away.
        XCTAssertEqual(BLESignal.estimatedDistance(rssi: -79, txPowerAtOneMeter: -59), 10.0, accuracy: 0.0001)
        // Extremely low readings are treated as -100 dBm, which is about 112 m away with the default TX power.
        XCTAssertEqual(BLESignal.estimatedDistance(rssi: -120, txPowerAtOneMeter: nil), pow(10.0, 41.0 / 20.0), accuracy: 0.001)
        // Stronger than reference clamps to the 0.1 m floor; extreme values clamp to the 200 m ceiling.
        XCTAssertEqual(BLESignal.estimatedDistance(rssi: -20, txPowerAtOneMeter: -59), 0.1, accuracy: 0.0001)
        XCTAssertEqual(BLESignal.estimatedDistance(rssi: -120, txPowerAtOneMeter: -30), 200.0, accuracy: 0.0001)
        // Monotonic: lower RSSI never gives a nearer estimate.
        var previous = 0.0
        for rssi in stride(from: -40, through: -95, by: -5) {
            let distance = BLESignal.estimatedDistance(rssi: Double(rssi), txPowerAtOneMeter: -59)
            XCTAssertGreaterThanOrEqual(distance, previous)
            previous = distance
        }
    }

    func testProximityLabels() {
        XCTAssertEqual(BLESignal.proximityLabel(distanceMeters: 0.4), "Right here")
        XCTAssertEqual(BLESignal.proximityLabel(distanceMeters: 2.0), "Nearby")
        XCTAssertEqual(BLESignal.proximityLabel(distanceMeters: 6.0), "In the room")
        XCTAssertEqual(BLESignal.proximityLabel(distanceMeters: 15.0), "Further away")
        XCTAssertEqual(BLESignal.distanceLabel(0.6), "Under 1 m")
        XCTAssertEqual(BLESignal.distanceLabel(2.34), "About 2.3 m")
        XCTAssertEqual(BLESignal.distanceLabel(14.6), "About 15 m")
    }

    func testSmoothedRSSI() {
        // First sighting takes the raw value.
        XCTAssertEqual(BLESignal.smoothed(previous: -90, newRSSI: -60, previousSightings: 0), -60)
        // Later sightings blend: 0.7 * previous + 0.3 * new.
        XCTAssertEqual(BLESignal.smoothed(previous: -60, newRSSI: -70, previousSightings: 3), -63, accuracy: 0.0001)
    }

    // MARK: UUID handling

    func testCanonicalAndShortUUIDs() {
        XCTAssertEqual(BLESignal.canonicalUUID("180D"), "0000180D-0000-1000-8000-00805F9B34FB")
        XCTAssertEqual(BLESignal.canonicalUUID("0x180d"), "0000180D-0000-1000-8000-00805F9B34FB")
        XCTAssertEqual(BLESignal.canonicalUUID("0000180d-0000-1000-8000-00805f9b34fb"), "0000180D-0000-1000-8000-00805F9B34FB")
        XCTAssertEqual(BLESignal.canonicalUUID("6e400001b5a3f393e0a9e50e24dcca9e"), "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
        XCTAssertEqual(BLESignal.shortUUID("0000180D-0000-1000-8000-00805F9B34FB"), "180D")
        XCTAssertEqual(BLESignal.shortUUID("6E400001-B5A3-F393-E0A9-E50E24DCCA9E"), "6E400001")
    }

    func testServiceNames() {
        XCTAssertEqual(BLESignal.serviceName(for: "180D"), "Heart Rate")
        XCTAssertEqual(BLESignal.serviceName(for: "0000180F-0000-1000-8000-00805F9B34FB"), "Battery")
        XCTAssertEqual(BLESignal.serviceName(for: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E"), "Nordic UART")
        // Known 16-bit aliases in the vendor range resolve to their names; unknown ones get a generic label.
        XCTAssertEqual(BLESignal.serviceName(for: "FE2C"), "Google Fast Pair")
        XCTAssertEqual(BLESignal.serviceName(for: "FEE0"), "Vendor-specific service")
        XCTAssertNil(BLESignal.serviceName(for: "12345678-1234-5678-1234-56789ABCDEF0"))
        XCTAssertEqual(BLESignal.serviceDisplayName(for: "180D"), "Heart Rate")
        XCTAssertEqual(BLESignal.serviceDisplayName(for: "12345678-1234-5678-1234-56789ABCDEF0"), "12345678-1234-5678-1234-56789ABCDEF0")
    }

    func testManufacturerInfo() {
        // Apple (0x004C) little-endian, followed by payload 10 05.
        let data = Data([0x4C, 0x00, 0x10, 0x05])
        let info = BLESignal.manufacturerInfo(from: data)
        XCTAssertEqual(info?.companyID, 0x004C)
        XCTAssertEqual(info?.companyName, "Apple, Inc.")
        XCTAssertEqual(info?.payload, Data([0x10, 0x05]))
        XCTAssertNil(BLESignal.manufacturerInfo(from: Data([0x4C])))
        XCTAssertNil(BLESignal.manufacturerInfo(from: nil))
        XCTAssertEqual(BLESignal.hexString(Data([0x4C, 0x00, 0xAF])), "4C 00 AF")
    }

    func testBLEKindClassification() {
        XCTAssertEqual(BLESignal.classify(name: "AirPods Pro", serviceUUIDs: [], manufacturerData: nil), .headphones)
        XCTAssertEqual(BLESignal.classify(name: "Galaxy Watch6", serviceUUIDs: [], manufacturerData: nil), .watch)
        XCTAssertEqual(BLESignal.classify(name: "JBL Flip 6", serviceUUIDs: [], manufacturerData: nil), .speaker)
        XCTAssertEqual(BLESignal.classify(name: "Tile Mate", serviceUUIDs: [], manufacturerData: nil), .tracker)
        XCTAssertEqual(BLESignal.classify(name: "Tesla Model 3", serviceUUIDs: [], manufacturerData: nil), .car)
        XCTAssertEqual(BLESignal.classify(name: "MX Master 3", serviceUUIDs: [], manufacturerData: nil), .keyboard)
        XCTAssertEqual(BLESignal.classify(name: nil, serviceUUIDs: ["180D"], manufacturerData: nil), .health)
        XCTAssertEqual(BLESignal.classify(name: "Something", serviceUUIDs: ["1812"], manufacturerData: nil), .keyboard)
        XCTAssertEqual(BLESignal.classify(name: "Mystery", serviceUUIDs: [], manufacturerData: nil), .unknown)
        XCTAssertEqual(BLESignal.classify(name: nil, serviceUUIDs: [], manufacturerData: nil), .unknown)
        // Health service wins over a generic name.
        XCTAssertEqual(BLESignal.classify(name: "My Band", serviceUUIDs: ["0000180D-0000-1000-8000-00805F9B34FB"], manufacturerData: nil), .health)
    }
}
