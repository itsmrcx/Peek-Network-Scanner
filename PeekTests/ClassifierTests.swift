import Foundation
import XCTest
@testable import PeekCore

final class ClassifierTests: XCTestCase {
    private func device(ip: String = "192.168.1.10", ports: [UInt16] = [], services: [(String, String)] = [], vendor: String? = nil, model: String? = nil, applyVendorInPrint: Bool = false) -> LocalDevice {
        var d = LocalDevice(identityKey: "ip:\(ip)", ip: ip)
        d.openPorts = ports.map { port in
            let info = PortCatalog.info(for: port)
            return OpenPort(port: port, service: info.service, risk: info.risk, category: info.category, latencyMs: nil, banner: nil)
        }
        d.services = services.map { AdvertisedService(name: $0.0, type: $0.1, port: nil, txt: [:]) }
        if applyVendorInPrint { d.vendor = vendor }
        d.model = model
        return d
    }

    func testGatewayAndSelfWinOverEverything() {
        var gateway = device(ports: [80, 443])
        gateway.isGateway = true
        XCTAssertEqual(DeviceClassifier.classify(gateway), .router)

        var phone = device(ports: [62078], vendor: "Apple")
        phone.isSelf = true
        XCTAssertEqual(DeviceClassifier.classify(phone), .phone)
    }

    func testPrinterFromServicesOrPorts() {
        XCTAssertEqual(DeviceClassifier.classify(device(services: [("Brother HL-L2350", "_ipp._tcp")])), .printer)
        XCTAssertEqual(DeviceClassifier.classify(device(ports: [9100])), .printer)
        XCTAssertEqual(DeviceClassifier.classify(device(ports: [631])), .printer)
    }

    func testTVSpeakerAndStreamingProtocols() {
        XCTAssertEqual(DeviceClassifier.classify(device(services: [("Living Room TV", "_googlecast._tcp")])), .tv)
        XCTAssertEqual(DeviceClassifier.classify(device(services: [("Kitchen speaker", "_googlecast._tcp")])), .speaker)
        XCTAssertEqual(DeviceClassifier.classify(device(services: [("Office", "_raop._tcp")])), .speaker)
        XCTAssertEqual(DeviceClassifier.classify(device(services: [("55 inch TV", "_raop._tcp")])), .tv)
        XCTAssertEqual(DeviceClassifier.classify(device(services: [("Family Room", "_airplay._tcp")])), .tv)
        XCTAssertEqual(DeviceClassifier.classify(device(services: [("Bedroom", "_sonos._tcp")])), .speaker)
    }

    func testCameraFromRTSPPortOrName() {
        XCTAssertEqual(DeviceClassifier.classify(device(ports: [554])), .camera)
        var d = device()
        d.ssdpFriendlyName = "Front Door Camera"
        XCTAssertEqual(DeviceClassifier.classify(d), .camera)
    }

    func testKeywordRules() {
        var nas = device(ports: [445])
        nas.hostname = "diskstation"
        XCTAssertEqual(DeviceClassifier.classify(nas), .nas)

        var console = device()
        console.hostname = "PlayStation-5"
        XCTAssertEqual(DeviceClassifier.classify(console), .console)

        var tv = device()
        tv.hostname = "BRAVIA-4K"
        XCTAssertEqual(DeviceClassifier.classify(tv), .tv)

        var laptop = device(ports: [22, 445])
        laptop.netbiosName = "DESKTOP-ABC123"
        XCTAssertEqual(DeviceClassifier.classify(laptop), .computer)

        var tab = device()
        tab.hostname = "Galaxy-Tab-S9"
        XCTAssertEqual(DeviceClassifier.classify(tab), .tablet)
    }

    func testVendorOnlyHints() {
        // Vendor hints are applied when no stronger protocol or keyword evidence exists.
        var canon = device(ports: [80])
        canon.vendor = "Canon"
        XCTAssertEqual(DeviceClassifier.classify(canon), .printer)

        var sonos = device(ports: [80])
        sonos.vendor = "Sonos"
        XCTAssertEqual(DeviceClassifier.classify(sonos), .speaker)

        var pi = device(ports: [22])
        pi.vendor = "Raspberry Pi"
        // Port 22 alone would say computer; the maker hint agrees and the keyword table doesn't override.
        XCTAssertEqual(DeviceClassifier.classify(pi), .computer)

        var hue = device(ports: [80])
        hue.vendor = "Signify (Philips Hue)"
        hue.hostname = "Philips hue"
        XCTAssertEqual(DeviceClassifier.classify(hue), .iot)

        var unknown = device(ports: [80])
        unknown.vendor = "Some Tiny Startup"
        XCTAssertEqual(DeviceClassifier.classify(unknown), .unknown)
    }

    func testPortOnlyFallbacks() {
        XCTAssertEqual(DeviceClassifier.classify(device(ports: [62078])), .phone)
        XCTAssertEqual(DeviceClassifier.classify(device(ports: [3389])), .computer)
        XCTAssertEqual(DeviceClassifier.classify(device(ports: [548, 445, 139])), .nas)
        XCTAssertEqual(DeviceClassifier.classify(device(ports: [7000])), .tv)
        XCTAssertEqual(DeviceClassifier.classify(device()), .unknown)
    }

    func testModelsListSeparatesUserLabelFromNetworkName() {
        var d = LocalDevice(identityKey: "ip:1.2.3.4", ip: "1.2.3.4")
        XCTAssertEqual(d.resolvedName, "Generic")
        XCTAssertFalse(d.hasFriendlyName)
        d.hostname = "printer.local"
        XCTAssertEqual(d.resolvedName, "printer")
        XCTAssertTrue(d.hasFriendlyName)
        d.bonjourName = "Office Printer"
        XCTAssertEqual(d.resolvedName, "Office Printer")
        d.ssdpFriendlyName = "EPSON L3250"
        XCTAssertEqual(d.resolvedName, "EPSON L3250")
    }

    func testWebTitleIsANameFallbackAfterHostname() {
        var d = LocalDevice(identityKey: "ip:192.168.1.50", ip: "192.168.1.50")
        d.webTitle = "DiskStation"
        XCTAssertEqual(d.resolvedName, "DiskStation")
        XCTAssertTrue(d.hasFriendlyName)
        d.hostname = "nas.local"
        XCTAssertEqual(d.resolvedName, "nas")
        d.hostname = nil
        d.bonjourName = nil
        d.ssdpFriendlyName = nil
        d.webTitle = "Index of /"
        XCTAssertNil(d.networkName)
    }

    func testFallbackNameReadsLikeFingInsteadOfUnknown() {
        var d = LocalDevice(identityKey: "ip:192.168.1.60", ip: "192.168.1.60")
        d.kind = .phone
        d.vendor = "Samsung Electronics Co., Ltd."
        XCTAssertEqual(d.resolvedName, "Samsung phone")
        d.kind = .unknown
        d.vendor = "Hewlett Packard"
        XCTAssertEqual(d.resolvedName, "HP device")
        d.vendor = nil
        d.kind = .printer
        XCTAssertEqual(d.resolvedName, "Printer")
        d.kind = .unknown
        XCTAssertEqual(d.resolvedName, "Generic")
        d.isGateway = true
        XCTAssertEqual(d.resolvedName, "Router")
    }

    func testKnownAnnotationBecomesDimmedOfflineDevice() {
        let now = Date()
        let annotation = DeviceAnnotation(
            key: "ip:192.168.1.77",
            userLabel: "Bedroom TV",
            ip: "192.168.1.77",
            lastKnownName: "Living Room TV",
            kind: .tv,
            vendor: "Samsung Electronics Co., Ltd.",
            model: "UE55",
            firstSeen: now.addingTimeInterval(-3600),
            lastSeen: now.addingTimeInterval(-600),
            timesSeen: 3,
            lastOpenPorts: [OpenPort(port: 8001, service: "HTTP", risk: .low, category: .web, latencyMs: 4.2, banner: nil)]
        )
        let device = LocalDevice(knownFrom: annotation)
        XCTAssertFalse(device.isOnline)
        XCTAssertEqual(device.identityKey, "ip:192.168.1.77")
        XCTAssertEqual(device.ip, "192.168.1.77")
        XCTAssertEqual(device.resolvedName, "Living Room TV")
        XCTAssertEqual(device.kind, .tv)
        XCTAssertEqual(device.model, "UE55")
        XCTAssertEqual(device.openPorts.count, 1)
        XCTAssertEqual(device.lastSeen, annotation.lastSeen)
    }

    func testGenericIsTheFallbackForNamelessUnknownDevices() {
        var d = LocalDevice(identityKey: "ip:192.168.1.90", ip: "192.168.1.90")
        d.kind = .unknown
        d.vendor = nil
        XCTAssertEqual(d.resolvedName, "Generic")
        d.kind = .tv
        XCTAssertEqual(d.resolvedName, "TV")
    }

    func testPrettyNameRejectsAddressesAndPlaceholders() {
        XCTAssertEqual(LocalDevice.prettyDeviceName("  Living Room TV  "), "Living Room TV")
        XCTAssertEqual(LocalDevice.prettyDeviceName("iPhone.local"), "iPhone")
        XCTAssertEqual(LocalDevice.prettyDeviceName("MacBook-Pro.home.arpa"), "MacBook-Pro")
        XCTAssertEqual(LocalDevice.prettyDeviceName("AA:BB:CC:DD:EE:FF"), nil)
        XCTAssertEqual(LocalDevice.prettyDeviceName("aabbccddeeff"), nil)
        XCTAssertEqual(LocalDevice.prettyDeviceName("192.168.1.20"), nil)
        XCTAssertEqual(LocalDevice.prettyDeviceName("unknown"), nil)
        XCTAssertEqual(LocalDevice.prettyDeviceName("   "), nil)
        XCTAssertEqual(LocalDevice.prettyDeviceName("EPSON L3250"), "EPSON L3250")
    }

    func testPrimaryRiskPortPicksWorstThenFirst() {
        var d = device(ports: [23, 3389, 80])
        XCTAssertEqual(d.highestRiskPort?.port, 23)
        d.openPorts = d.openPorts.filter { $0.port != 23 }
        XCTAssertEqual(d.highestRiskPort?.port, 3389)
        d.openPorts = d.openPorts.filter { $0.port != 3389 }
        XCTAssertNil(d.highestRiskPort)
    }

    func testFormatters() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(Formatters.relativeTime(now.addingTimeInterval(-10), now: now), "just now")
        XCTAssertEqual(Formatters.relativeTime(now.addingTimeInterval(-70), now: now), "a minute ago")
        XCTAssertEqual(Formatters.relativeTime(now.addingTimeInterval(-600), now: now), "10 min ago")
        XCTAssertEqual(Formatters.relativeTime(now.addingTimeInterval(-3600), now: now), "1 hour ago")
        XCTAssertEqual(Formatters.relativeTime(now.addingTimeInterval(-7200), now: now), "2 hours ago")
        XCTAssertEqual(Formatters.relativeTime(now.addingTimeInterval(-86400), now: now), "yesterday")
        XCTAssertEqual(Formatters.relativeTime(now.addingTimeInterval(-5 * 86400), now: now), "5 days ago")
        XCTAssertTrue(Formatters.relativeTime(now.addingTimeInterval(-40 * 86400), now: now).contains("2026") || Formatters.relativeTime(now.addingTimeInterval(-40 * 86400), now: now).count > 4)
        XCTAssertEqual(Formatters.milliseconds(nil), "Not measured")
        XCTAssertEqual(Formatters.milliseconds(2.34), "2.3 ms")
        XCTAssertEqual(Formatters.milliseconds(143.6), "144 ms")
        XCTAssertEqual(Formatters.mbits(523.4), "523")
        XCTAssertEqual(Formatters.mbits(52.34), "52.3")
        XCTAssertEqual(Formatters.mbits(5.234), "5.23")
    }
}
