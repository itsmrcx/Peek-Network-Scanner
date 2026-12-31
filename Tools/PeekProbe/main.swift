import Foundation
@testable import PeekCore

// A tiny command line probe for the Peek core engine.
// It shows what the macOS build of PeekCore detects on the current network, which is useful for
// checking that discovery, banner reading and classification work before running the iPhone app.
//
// Usage:
//   peekprobe            Show network context only.
//   peekprobe --scan     Run a real scan of the current subnet (takes ~15-20 seconds).
//   peekprobe --check    Run an offline self-check that needs no network (used by CI).

let arguments = Set(CommandLine.arguments.dropFirst())

func describeContext() {
    let context = NetworkInfo.context()
    print("Interface : \(context.interfaceName ?? "none")\(context.isWiFi ? " (Wi-Fi)" : "")")
    print("Local IP  : \(context.localIP ?? "not connected")")
    print("Subnet    : \(context.cidr ?? "n/a")  netmask \(context.netmask ?? "n/a")")
    print("Gateway   : \(context.gateway ?? "not found")")
    print("DNS       : \(context.dnsServers.joined(separator: ", "))")
    print("Hostname  : \(context.hostname ?? "unknown")")
}

func offlineCheck() -> Bool {
    var failures = 0
    func check(_ condition: Bool, _ label: String) {
        print("\(condition ? "ok  " : "FAIL") \(label)")
        if !condition { failures += 1 }
    }
    check(IPv4Address("192.168.1.10")?.raw == 0xC0A8010A, "IPv4 parser")
    check(IPv4Subnet(address: IPv4Address("10.0.0.5")!, prefix: 24)?.usableHostCount == 254, "subnet host count")
    check(BLESignal.classify(name: "AirPods Pro", serviceUUIDs: [], manufacturerData: nil) == .headphones, "BLE classification")
    check(OUILookup.vendor(forMAC: "3C:22:FB:00:00:01") == "Apple", "OUI lookup")
    check(BLECompanyLookup.name(for: 0x004C) == "Apple, Inc.", "BLE company lookup")
    check(BLESignal.serviceName(for: "180D") == "Heart Rate", "BLE service lookup")
    check(BLESignal.bars(rssi: -60) == 3, "BLE signal bars")
    check(BannerParsers.parseHTTP(Data("HTTP/1.1 200 OK\r\nServer: test\r\n\r\n<title>Hi &amp; bye</title>".utf8))?.title == "Hi & bye", "HTTP banner parsing")
    check(NetBIOSCodec.statusQuery().count == 50, "NetBIOS query encoding")
    check(SSDPProtocol.location(from: Data("HTTP/1.1 200 OK\r\nLOCATION: http://192.168.1.1:5000/desc.xml\r\n\r\n".utf8)) == "http://192.168.1.1:5000/desc.xml", "SSDP parsing")
    let audit = SecurityAudit.evaluate(devices: [LocalDevice(identityKey: "ip:1.2.3.4", ip: "1.2.3.4")], annotations: ["ip:1.2.3.4": DeviceAnnotation(key: "ip:1.2.3.4", isTrusted: true, ip: "1.2.3.4", firstSeen: Date(), lastSeen: Date())])
    check(audit.score == 100 && audit.rating == .secure, "security audit")
    return failures == 0
}

if arguments.contains("--help") || arguments.contains("-h") {
    print("""
    PeekProbe - command line probe for the Peek network scanner core

      (no arguments)  Show this device's network context
      --scan          Scan the current subnet for devices and services
      --bonjour       Only browse Bonjour services for 3.5 seconds
      --host <ip>     Inspect a single host: common ports, banners, NetBIOS, SSDP
      --check         Run offline self-checks
      --help          Show this help
    """)
    exit(0)
}

if arguments.contains("--check") {
    exit(offlineCheck() ? 0 : 1)
}

describeContext()

if arguments.contains("--bonjour") {
    let results = await BonjourBrowser().browse(duration: 3.5)
    print("\nBonjour results: \(results.count)")
    for item in results.sorted(by: { ($0.ip ?? "") < ($1.ip ?? "") }) {
        print("  \(item.ip ?? "?")  \(item.type)  \(item.name)\(item.port.map { ":\($0)" } ?? "")  \(item.txt.isEmpty ? "" : "txt=\(item.txt.keys.sorted().prefix(4).joined(separator: ","))")")
    }
    exit(0)
}

if let hostIndex = CommandLine.arguments.firstIndex(of: "--host"), hostIndex + 1 < CommandLine.arguments.count {
    let host = CommandLine.arguments[hostIndex + 1]
    var configuration = ScanConfiguration()
    configuration.hostOverride = [host]
    configuration.bonjourDuration = 0.5
    let summary = await ScanCoordinator.scan(configuration: configuration) { progress in
        FileHandle.standardError.write(Data("  [\(Int(progress.fraction * 100))%] \(progress.phase)\n".utf8))
    }
    print("\nHost \(host): \(summary.devices.count) device record(s)")
    for device in summary.devices {
        printDevice(device)
    }
    exit(0)
}

func printDevice(_ device: LocalDevice) {
    var title = device.resolvedName
    if title == "Unknown device" { title = "(no name)" }
    let flags = [device.isGateway ? "gateway" : nil, device.isSelf ? "this device" : nil].compactMap { $0 }.joined(separator: ", ")
    print("\n\(title)  [\(device.ip)]\(flags.isEmpty ? "" : "  <\(flags)>")")
    print("  kind      : \(device.kind.title)")
    if let mac = device.mac { print("  MAC       : \(mac)") }
    if let maker = device.makerLine { print("  maker     : \(maker)") }
    if let model = device.modelLine { print("  model     : \(model)") }
    if let name = device.hostname { print("  hostname  : \(name)") }
    if let name = device.netbiosName { print("  netbios   : \(name)\(device.netbiosWorkgroup.map { " (workgroup \($0))" } ?? "")") }
    if let name = device.bonjourName { print("  bonjour   : \(name)") }
    if let rtt = device.rttMs { print("  RTT       : \(Formatters.latencyShort(rtt))") }
    print("  found via : \(device.discoveryMethods.sorted().joined(separator: ", "))")
    for open in device.openPorts.sorted(by: { $0.port < $1.port }) {
        let banner = open.banner.map { "  “\($0)”" } ?? ""
        print("  port \(open.port)/tcp \(open.service) [\(open.risk.rawValue)]\(banner)")
    }
    for service in device.services {
        print("  service   : \(service.friendlyType) (\(service.type)) \(service.name)\(service.port.map { " :\($0)" } ?? "")")
    }
}

if arguments.contains("--scan") {
    var configuration = ScanConfiguration()
    configuration.bonjourDuration = 3.0
    configuration.ssdpTimeout = 0.7
    print("\nScanning… (progress on stderr)")
    let started = Date()
    let summary = await ScanCoordinator.scan(configuration: configuration) { progress in
        let line = "  [\(Int(progress.fraction * 100))%] \(progress.phase)\(progress.detail.map { " - \($0)" } ?? "")\n"
        FileHandle.standardError.write(Data(line.utf8))
    }
    print("\nDevices found: \(summary.devices.count) (in \(String(format: "%.1f", Date().timeIntervalSince(started))) s, \(summary.probedHostCount) hosts answered)")
    for device in summary.devices {
        printDevice(device)
    }
    if let error = summary.errorMessage { print("\nNote: \(error)") }
    if summary.probedHostCount == 0 {
        print("\nNo TCP answers. On macOS, allow Local Network access for the terminal app running PeekProbe, or try --bonjour.")
    }
}
