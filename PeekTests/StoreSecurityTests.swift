import Foundation
import XCTest
@testable import PeekCore

final class StoreSecurityTests: XCTestCase {
    private var tempDirectory: URL!
    private var storeURL: URL!

    override func setUp() {
        super.setUp()
        tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("peek-tests-\(UUID().uuidString)", isDirectory: true)
        storeURL = tempDirectory.appendingPathComponent("devices.json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDirectory)
        super.tearDown()
    }

    // MARK: Helpers

    private func makeDevice(ip: String, mac: String? = nil, name: String? = nil, ports: [(UInt16, RiskLevel)] = [], isGateway: Bool = false, isSelf: Bool = false, kind: DeviceKind? = nil) -> LocalDevice {
        var device = LocalDevice(identityKey: "ip:\(ip)", ip: ip)
        device.mac = mac
        device.hostname = name
        device.isGateway = isGateway
        device.isSelf = isSelf
        device.openPorts = ports.map { port, risk in
            let info = PortCatalog.info(for: port)
            return OpenPort(port: port, service: info.service, risk: risk, category: info.category, latencyMs: 1.5, banner: nil)
        }
        device.refreshIdentity()
        device.kind = kind ?? DeviceClassifier.classify(device)
        return device
    }

    private func trustedAnnotations(for devices: [LocalDevice]) -> [String: DeviceAnnotation] {
        var result: [String: DeviceAnnotation] = [:]
        for device in devices {
            result[device.identityKey] = DeviceAnnotation(key: device.identityKey, isTrusted: true, ip: device.ip, firstSeen: Date(), lastSeen: Date())
        }
        return result
    }

    // MARK: DeviceStore

    func testFirstScanIsBaselineAndRaisesNoNewDevice() {
        let store = DeviceStore(fileURL: storeURL)
        let devices = [makeDevice(ip: "192.168.1.1", isGateway: true), makeDevice(ip: "192.168.1.10", name: "laptop")]
        XCTAssertFalse(store.hasBaseline)
        let result = store.apply(devices: devices)
        XCTAssertTrue(result.newDevices.isEmpty)
        XCTAssertTrue(store.hasBaseline)
        XCTAssertEqual(store.knownCount, 2)
        XCTAssertEqual(store.annotations["ip:192.168.1.1"]?.ip, "192.168.1.1")
        XCTAssertEqual(store.annotations["ip:192.168.1.10"]?.lastKnownName, "laptop")
        XCTAssertEqual(store.trustedCount, 0)
        XCTAssertEqual(store.unconfirmedCount, 2)
    }

    func testAnnotationsRememberTheNetworkTheyWereSeenOn() {
        let store = DeviceStore(fileURL: storeURL)
        let devices = [makeDevice(ip: "192.168.0.20", mac: "B8:27:EB:11:22:33", name: "raspberrypi")]
        store.apply(devices: devices, networkKey: "192.168.0.0/24|192.168.0.1")
        XCTAssertEqual(store.annotations["mac:B8:27:EB:11:22:33"]?.lastNetwork, "192.168.0.0/24|192.168.0.1")

        // Seeing it again on another Wi-Fi moves the fingerprint; staying on the same keeps it.
        let other = [makeDevice(ip: "10.0.0.20", mac: "B8:27:EB:11:22:33", name: "raspberrypi")]
        store.apply(devices: other, networkKey: "10.0.0.0/24|10.0.0.1")
        XCTAssertEqual(store.annotations["mac:B8:27:EB:11:22:33"]?.lastNetwork, "10.0.0.0/24|10.0.0.1")
        store.apply(devices: other)
        XCTAssertEqual(store.annotations["mac:B8:27:EB:11:22:33"]?.lastNetwork, "10.0.0.0/24|10.0.0.1")
    }

    func testNetworkKeyUsesSubnetAndGateway() {
        var context = NetworkContext()
        XCTAssertNil(context.networkKey)
        context.cidr = "192.168.0.0/24"
        context.gateway = "192.168.0.1"
        XCTAssertEqual(context.networkKey, "192.168.0.0/24|192.168.0.1")
        context.gateway = nil
        XCTAssertEqual(context.networkKey, "192.168.0.0/24|-")
    }

    func testSecondScanReportsOnlyNewcomers() {
        let store = DeviceStore(fileURL: storeURL)
        let a = makeDevice(ip: "192.168.1.10", name: "old-a")
        let b = makeDevice(ip: "192.168.1.11", name: "old-b")
        _ = store.apply(devices: [a, b])

        let c = makeDevice(ip: "192.168.1.12", name: "newcomer")
        let result = store.apply(devices: [a, b, c])
        XCTAssertEqual(result.newDevices.map(\.identityKey), ["ip:192.168.1.12"])
        XCTAssertEqual(store.knownCount, 3)
        XCTAssertEqual(store.annotations["ip:192.168.1.10"]?.timesSeen, 2)
        XCTAssertEqual(store.annotations["ip:192.168.1.12"]?.timesSeen, 1)
        // A third scan with nobody new raises nothing.
        XCTAssertTrue(store.apply(devices: [a, b, c]).newDevices.isEmpty)
    }

    func testEmptyScanDoesNotSetBaselineOrChangeAnything() {
        let store = DeviceStore(fileURL: storeURL)
        let result = store.apply(devices: [])
        XCTAssertTrue(result.newDevices.isEmpty)
        XCTAssertFalse(store.hasBaseline)
        XCTAssertEqual(store.knownCount, 0)
    }

    func testUserEditsSurviveNextScan() {
        let store = DeviceStore(fileURL: storeURL)
        let a = makeDevice(ip: "192.168.1.20", name: "printer-1")
        _ = store.apply(devices: [a])

        store.rename("ip:192.168.1.20", to: "  Office printer  ")
        store.setTrusted("ip:192.168.1.20", true)
        store.setFavorite("ip:192.168.1.20", true)
        store.setNotes("ip:192.168.1.20", "Ink ordered in May")
        XCTAssertEqual(store.trustedCount, 1)
        XCTAssertEqual(store.favoriteCount, 1)

        let renamedAgain = makeDevice(ip: "192.168.1.20", name: "epson-living-room")
        let result = store.apply(devices: [renamedAgain])
        XCTAssertTrue(result.newDevices.isEmpty)
        let annotation = store.annotations["ip:192.168.1.20"]
        XCTAssertEqual(annotation?.userLabel, "Office printer")
        XCTAssertEqual(annotation?.isTrusted, true)
        XCTAssertEqual(annotation?.isFavorite, true)
        XCTAssertEqual(annotation?.notes, "Ink ordered in May")
        XCTAssertEqual(annotation?.lastKnownName, "epson-living-room")
        XCTAssertEqual(annotation?.timesSeen, 2)

        store.rename("ip:192.168.1.20", to: "   ")
        XCTAssertNil(store.annotations["ip:192.168.1.20"]?.userLabel)
    }

    func testNotesAreCappedAndForgetRemovesAnnotation() {
        let store = DeviceStore(fileURL: storeURL)
        let a = makeDevice(ip: "192.168.1.30")
        _ = store.apply(devices: [a])
        store.setNotes("ip:192.168.1.30", String(repeating: "x", count: 700))
        XCTAssertEqual(store.annotations["ip:192.168.1.30"]?.notes.count, 500)
        store.forget("ip:192.168.1.30")
        XCTAssertNil(store.annotation(for: "ip:192.168.1.30"))
        XCTAssertEqual(store.knownCount, 0)
        // The baseline flag stays, so a returning device is announced as new.
        XCTAssertTrue(store.hasBaseline)
        XCTAssertEqual(store.apply(devices: [a]).newDevices.map(\.identityKey), ["ip:192.168.1.30"])
    }

    func testAnnotationMigratesFromIPKeyToMACKeyWithoutAlert() {
        let store = DeviceStore(fileURL: storeURL)
        let first = makeDevice(ip: "192.168.1.40", name: "apple-tv")
        _ = store.apply(devices: [first])
        store.rename("ip:192.168.1.40", to: "Living room TV")
        store.setTrusted("ip:192.168.1.40", true)

        // On the next scan the same device advertises a MAC through Bonjour and gets a mac: key.
        let withMAC = makeDevice(ip: "192.168.1.40", mac: "AA:BB:CC:DD:EE:FF", name: "apple-tv")
        XCTAssertEqual(withMAC.identityKey, "mac:AA:BB:CC:DD:EE:FF")
        let result = store.apply(devices: [withMAC])
        XCTAssertTrue(result.newDevices.isEmpty, "A device that merely revealed its MAC is not a newcomer")
        XCTAssertNil(store.annotations["ip:192.168.1.40"])
        let migrated = store.annotations["mac:AA:BB:CC:DD:EE:FF"]
        XCTAssertEqual(migrated?.userLabel, "Living room TV")
        XCTAssertEqual(migrated?.isTrusted, true)
        XCTAssertEqual(migrated?.mac, "AA:BB:CC:DD:EE:FF")
        XCTAssertEqual(migrated?.timesSeen, 2)
        XCTAssertEqual(store.knownCount, 1)
    }

    func testMACKeyedDeviceFollowsIPChange() {
        let store = DeviceStore(fileURL: storeURL)
        let first = makeDevice(ip: "192.168.1.50", mac: "11:22:33:44:55:66", name: "nas")
        _ = store.apply(devices: [first])
        store.setTrusted("mac:11:22:33:44:55:66", true)

        // DHCP hands out a new address; the MAC keeps the identity stable.
        let moved = makeDevice(ip: "192.168.1.77", mac: "11:22:33:44:55:66", name: "nas")
        let result = store.apply(devices: [moved])
        XCTAssertTrue(result.newDevices.isEmpty)
        XCTAssertEqual(store.knownCount, 1)
        XCTAssertEqual(store.annotations["mac:11:22:33:44:55:66"]?.ip, "192.168.1.77")
        XCTAssertEqual(store.annotations["mac:11:22:33:44:55:66"]?.isTrusted, true)
    }

    func testPersistenceRoundTripAndReset() {
        let store = DeviceStore(fileURL: storeURL)
        let devices = [makeDevice(ip: "192.168.1.60", name: "console"), makeDevice(ip: "192.168.1.61", name: "speaker")]
        _ = store.apply(devices: devices)
        store.rename("ip:192.168.1.60", to: "PlayStation")
        store.setTrusted("ip:192.168.1.60", true)
        store.flushForTesting()

        let reloaded = DeviceStore(fileURL: storeURL)
        XCTAssertTrue(reloaded.hasBaseline)
        XCTAssertEqual(reloaded.knownCount, 2)
        XCTAssertEqual(reloaded.annotations["ip:192.168.1.60"]?.userLabel, "PlayStation")
        XCTAssertEqual(reloaded.annotations["ip:192.168.1.60"]?.isTrusted, true)

        reloaded.resetAll()
        reloaded.flushForTesting()
        XCTAssertFalse(reloaded.hasBaseline)
        XCTAssertEqual(reloaded.knownCount, 0)
        let afterReset = DeviceStore(fileURL: storeURL)
        XCTAssertFalse(afterReset.hasBaseline)
        XCTAssertEqual(afterReset.knownCount, 0)

        // After a reset the next scan is a fresh baseline again.
        XCTAssertTrue(reloaded.apply(devices: devices).newDevices.isEmpty)
        XCTAssertEqual(reloaded.apply(devices: devices + [makeDevice(ip: "192.168.1.62")]).newDevices.count, 1)
    }

    func testUnknownAnnotationEditsAreIgnored() {
        let store = DeviceStore(fileURL: storeURL)
        store.rename("ip:1.2.3.4", to: "x")
        store.setTrusted("ip:1.2.3.4", true)
        store.setFavorite("ip:1.2.3.4", true)
        store.setNotes("ip:1.2.3.4", "x")
        XCTAssertEqual(store.knownCount, 0)
    }

    // MARK: Security audit

    func testEmptyScanIsNotScored() {
        let report = SecurityAudit.evaluate(devices: [], annotations: [:])
        XCTAssertEqual(report.rating, .notScanned)
        XCTAssertEqual(report.score, 0)
        XCTAssertTrue(report.findings.isEmpty)
    }

    func testCleanTrustedNetworkScoresHundred() {
        let devices = [makeDevice(ip: "192.168.1.1", isGateway: true), makeDevice(ip: "192.168.1.10", name: "macbook")]
        let report = SecurityAudit.evaluate(devices: devices, annotations: trustedAnnotations(for: devices), scannedAt: Date())
        XCTAssertEqual(report.score, 100)
        XCTAssertEqual(report.rating, .secure)
        XCTAssertEqual(report.unconfirmedCount, 0)
        XCTAssertEqual(report.exposedPortCount, 0)
        XCTAssertTrue(report.findings.contains { $0.id == "trust-good" })
        XCTAssertTrue(report.findings.contains { $0.id == "ports-good" })
        XCTAssertEqual(report.deviceCount, 2)
        XCTAssertNotNil(report.scannedAt)
    }

    func testUnconfirmedDevicesCostFivePointsEach() {
        let trusted = makeDevice(ip: "192.168.1.10")
        let stranger = makeDevice(ip: "192.168.1.11", name: "stranger")
        var annotations = trustedAnnotations(for: [trusted])
        annotations[stranger.identityKey] = DeviceAnnotation(key: stranger.identityKey, isTrusted: false, ip: stranger.ip, firstSeen: Date(), lastSeen: Date())
        let report = SecurityAudit.evaluate(devices: [trusted, stranger], annotations: annotations)
        XCTAssertEqual(report.score, 95)
        XCTAssertEqual(report.rating, .secure)
        XCTAssertEqual(report.unconfirmedCount, 1)
        XCTAssertTrue(report.findings.contains { $0.id == "trust-\(stranger.identityKey)" && $0.severity == .notice })
        XCTAssertFalse(report.findings.contains { $0.id == "trust-good" })
    }

    func testUnconfirmedPenaltyIsCappedAtTwentyFive() {
        let devices = (1...8).map { makeDevice(ip: "192.168.1.\(100 + $0)") }
        let report = SecurityAudit.evaluate(devices: devices, annotations: [:])
        XCTAssertEqual(report.unconfirmedCount, 8)
        XCTAssertEqual(report.score, 75)
        XCTAssertEqual(report.rating, .fair)
    }

    func testRiskyPortsArePenalisedAndReported() {
        let telnet = makeDevice(ip: "192.168.1.70", name: "old-router", ports: [(23, .critical)])
        let rdp = makeDevice(ip: "192.168.1.71", name: "work-pc", ports: [(3389, .high), (445, .medium)])
        let devices = [telnet, rdp]
        let report = SecurityAudit.evaluate(devices: devices, annotations: trustedAnnotations(for: devices))

        // 14 for Telnet + 9 for RDP + 3 for SMB.
        XCTAssertEqual(report.score, 100 - 14 - 9 - 3)
        XCTAssertEqual(report.criticalCount, 1)
        XCTAssertEqual(report.highCount, 1)
        XCTAssertEqual(report.mediumCount, 1)
        XCTAssertEqual(report.exposedPortCount, 2)
        // 74 lands just below the "fair" band, so the rating asks for attention.
        XCTAssertEqual(report.rating, .attention)

        let ids = Set(report.findings.map(\.id))
        XCTAssertTrue(ids.contains("port-ip:192.168.1.70-23"))
        XCTAssertTrue(ids.contains("port-ip:192.168.1.71-3389"))
        XCTAssertTrue(ids.contains("port-ip:192.168.1.71-445"))
        XCTAssertFalse(ids.contains("ports-good"))
        XCTAssertFalse(ids.contains("ports-high-good"))

        let telnetFinding = report.findings.first { $0.id == "port-ip:192.168.1.70-23" }
        XCTAssertEqual(telnetFinding?.severity, .critical)
        XCTAssertEqual(telnetFinding?.port, 23)
        XCTAssertTrue(telnetFinding?.title.contains("Telnet") == true)
        XCTAssertTrue(telnetFinding?.detail.contains("Port 23") == true)
        XCTAssertEqual(report.findings.first { $0.id == "port-ip:192.168.1.71-3389" }?.severity, .warning)
        XCTAssertEqual(report.findings.first { $0.id == "port-ip:192.168.1.71-445" }?.severity, .notice)

        // Worst findings sort first.
        XCTAssertEqual(report.sortedFindings.first?.id, "port-ip:192.168.1.70-23")
    }

    func testMediumOnlyPortsGiveInfoFinding() {
        let smb = makeDevice(ip: "192.168.1.72", name: "nas", ports: [(445, .medium)])
        let report = SecurityAudit.evaluate(devices: [smb], annotations: trustedAnnotations(for: [smb]))
        XCTAssertEqual(report.score, 97)
        XCTAssertEqual(report.exposedPortCount, 0)
        XCTAssertTrue(report.findings.contains { $0.id == "ports-high-good" && $0.severity == .good })
    }

    func testRiskyPortPenaltyIsCappedAtFifty() {
        // Every high-risk port listed: 8 high (72 points) + 1 critical (14) is well past the 50 point cap.
        let ports: [(UInt16, RiskLevel)] = [(23, .critical), (21, .high), (554, .high), (2049, .high), (3389, .high), (5555, .high), (5900, .high), (6379, .high), (9200, .high)]
        let device = makeDevice(ip: "192.168.1.80", name: "exposed-box", ports: ports)
        let report = SecurityAudit.evaluate(devices: [device], annotations: trustedAnnotations(for: [device]))
        XCTAssertEqual(report.score, 50)
        XCTAssertEqual(report.rating, .attention)
    }

    func testUnconfirmedPlusCriticalPortsCanReachAtRisk() {
        // 25 (unconfirmed cap) + 50 (risky cap) = 75 points off.
        var devices: [LocalDevice] = []
        for index in 0..<6 {
            devices.append(makeDevice(ip: "192.168.1.\(90 + index)", name: "box-\(index)", ports: [(23, .critical), (3389, .high), (5900, .high), (5901, .high), (6379, .high), (9200, .high), (11211, .high)]))
        }
        let report = SecurityAudit.evaluate(devices: devices, annotations: [:])
        XCTAssertEqual(report.score, 25)
        XCTAssertEqual(report.rating, .atRisk)
    }

    func testLowAndInfoPortsAreFreeAndNotReported() {
        let device = makeDevice(ip: "192.168.1.85", name: "printer", ports: [(80, .info), (443, .low), (9100, .low)])
        let report = SecurityAudit.evaluate(devices: [device], annotations: trustedAnnotations(for: [device]))
        XCTAssertEqual(report.score, 100)
        XCTAssertTrue(report.findings.allSatisfy { $0.severity == .good })
    }

    func testRouterAdminPageIsInformationalOnly() {
        let router = makeDevice(ip: "192.168.1.1", ports: [(80, .info), (443, .low)], isGateway: true)
        let report = SecurityAudit.evaluate(devices: [router], annotations: trustedAnnotations(for: [router]))
        XCTAssertEqual(report.score, 100)
        let admin = report.findings.first { $0.id == "router-admin-80" }
        XCTAssertEqual(admin?.severity, .info)
        XCTAssertEqual(admin?.deviceID, router.identityKey)
        XCTAssertEqual(admin?.port, 80)
        XCTAssertNotNil(report.findings.first { $0.id == "router-admin-80" })
        XCTAssertNil(report.findings.first { $0.id == "router-admin-8080" })
    }
}
