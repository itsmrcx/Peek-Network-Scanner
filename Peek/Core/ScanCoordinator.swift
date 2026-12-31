import Foundation

struct ScanProgress: Sendable {
    let fraction: Double
    let phase: String
    let detail: String?
}

struct ScanSummary {
    let devices: [LocalDevice]
    let context: NetworkContext
    /// Hosts that answered on at least one discovery port. Zero usually means Local Network access is off.
    let probedHostCount: Int
    let errorMessage: String?
}

struct ScanConfiguration: Sendable {
    var discoveryPorts: [UInt16] = PortCatalog.discoveryPorts
    var detailedPorts: [UInt16] = PortCatalog.detailedPorts
    var connectTimeout: TimeInterval = 0.65
    var bannerTimeout: TimeInterval = 1.2
    var maxDiscoveryConcurrency: Int = 320
    var maxDetailConcurrency: Int = 96
    var useBonjour: Bool = true
    var bonjourDuration: TimeInterval = 3.5
    var useICMP: Bool = true
    var icmpTimeout: TimeInterval = 0.8
    var maxICMPConcurrency: Int = 96
    var useSSDP: Bool = true
    var ssdpTimeout: TimeInterval = 1.0
    var useSNMP: Bool = true
    var snmpTimeout: TimeInterval = 0.7
    var useNetBIOS: Bool = true
    var useReverseDNS: Bool = true
    var maxHosts: Int = 1022
    /// Used by tests and diagnostics to scan specific addresses instead of the detected subnet.
    var hostOverride: [String]? = nil
    /// The name shown for this iPhone when the network doesn't give us a better one. Empty keeps
    /// the plain "This iPhone" fallback.
    var selfName: String = ""
}

/// Runs a full local network scan: host discovery, port and banner inspection, Bonjour, SSDP/UPnP,
/// NetBIOS and reverse DNS. Pure Swift and Foundation/Network only, so it can be exercised on macOS too.
enum ScanCoordinator {
    private struct HostFindings {
        var openPorts: Set<UInt16> = []
        var minRTT: Double?
    }

    private enum EnrichmentPiece {
        case dns(String?)
        case snmp(SNMPProbe.SystemInfo)
        case netbios([NetBIOSName])
        case ssdp([Data])
    }

    private struct Enrichment {
        var reverseName: String?
        var snmpName: String?
        var snmpDescription: String?
        var netbiosNames: [NetBIOSName] = []
        var ssdpReplies: [Data] = []
    }

    private struct HostWork {
        let host: String
        let port: UInt16
    }

    static func scan(configuration: ScanConfiguration = ScanConfiguration(), progress: @escaping @Sendable (ScanProgress) -> Void = { _ in }) async -> ScanSummary {
        let context = NetworkInfo.context()
        let started = Date()
        progress(ScanProgress(fraction: 0.02, phase: "Reading your network", detail: nil))

        let hosts: [String]
        let subnet: IPv4Subnet?
        if let override = configuration.hostOverride {
            hosts = override
            subnet = nil
        } else {
            guard let detected = NetworkInfo.scanSubnet(for: context), let localIP = context.localIP else {
                progress(ScanProgress(fraction: 1, phase: "No Wi-Fi connection", detail: "Connect to a Wi-Fi network to scan it"))
                return ScanSummary(devices: [], context: context, probedHostCount: 0, errorMessage: "Peek isn't connected to a Wi-Fi network. Join Wi-Fi, then scan again.")
            }
            subnet = detected
            var list = detected.scanAddresses(limit: configuration.maxHosts).map(\.string)
            if !list.contains(localIP) { list.insert(localIP, at: 0) }
            if let gateway = context.gateway, !list.contains(gateway), detected.contains(IPv4Address(gateway) ?? IPv4Address(raw: 0)) {
                list.append(gateway)
            }
            hosts = Array(Set(list)).sorted { (IPv4Address($0)?.raw ?? 0) < (IPv4Address($1)?.raw ?? 0) }
        }

        // Start the slow, passive discovery helpers so they run while TCP probing is busy.
        // ICMP ping covers phones, tablets and quiet gadgets that expose no TCP ports at all.
        let hostSet = Set(hosts)
        let icmpTask: Task<[String: Double], Never>? = configuration.useICMP
            ? Task { await ICMPProbe.sweep(hosts: hosts, timeout: configuration.icmpTimeout, concurrency: configuration.maxICMPConcurrency) }
            : nil
        let bonjourTask: Task<[BonjourResult], Never>? = configuration.useBonjour
            ? Task { await BonjourBrowser().browse(duration: configuration.bonjourDuration) }
            : nil
        let multicastSSDPTask: Task<[UDPDatagram], Never>? = configuration.useSSDP
            ? Task { await LocalUDPProbe.ssdpMulticastWithSource(timeout: 1.5) }
            : nil

        // Phase 1: which hosts are alive?
        let discoveryPorts = Array(Set(configuration.discoveryPorts)).sorted()
        let discoveryWork: [HostWork] = hosts.flatMap { host in discoveryPorts.map { HostWork(host: host, port: $0) } }
        let totalDiscovery = max(1, discoveryWork.count)
        var findings: [String: HostFindings] = [:]
        var completedDiscovery = 0
        let timeout = configuration.connectTimeout

        await withTaskGroup(of: (HostWork, TCPProbeResult).self) { group in
            var iterator = discoveryWork.makeIterator()
            var inFlight = 0
            for _ in 0..<min(configuration.maxDiscoveryConcurrency, discoveryWork.count) {
                if let work = iterator.next() {
                    inFlight += 1
                    group.addTask {
                        let result = await TCPProbe.connect(host: work.host, port: work.port, timeout: timeout)
                        return (work, result)
                    }
                }
            }
            while inFlight > 0 {
                guard let (work, result) = await group.next() else { break }
                inFlight -= 1
                completedDiscovery += 1
                if result.open {
                    var entry = findings[work.host] ?? HostFindings()
                    entry.openPorts.insert(work.port)
                    if let latency = result.latencyMs {
                        entry.minRTT = min(entry.minRTT ?? latency, latency)
                    }
                    findings[work.host] = entry
                }
                if completedDiscovery % 16 == 0 || completedDiscovery == totalDiscovery {
                    let fraction = 0.05 + 0.43 * Double(completedDiscovery) / Double(totalDiscovery)
                    let found = findings.count
                    progress(ScanProgress(fraction: fraction, phase: "Discovering devices", detail: found == 0 ? "Listening for answers" : "\(found) responded so far"))
                }
                if let next = iterator.next() {
                    inFlight += 1
                    group.addTask {
                        let result = await TCPProbe.connect(host: next.host, port: next.port, timeout: timeout)
                        return (next, result)
                    }
                }
            }
        }

        // Fold in the ping sweep before choosing hosts for the detailed pass, so devices that only
        // answer ICMP get the same port, name and maker inspection as TCP responders.
        progress(ScanProgress(fraction: 0.47, phase: "Discovering devices", detail: "Checking quiet devices with a ping"))
        let icmpTimes = await icmpTask?.value ?? [:]
        for (host, latency) in icmpTimes where hostSet.contains(host) {
            var entry = findings[host] ?? HostFindings()
            entry.minRTT = min(entry.minRTT ?? latency, latency)
            findings[host] = entry
        }
        let icmpHosts = Set(icmpTimes.keys.filter { hostSet.contains($0) })

        // Hosts worth a closer look: anything that answered TCP or ping, plus this device and the router.
        var active = Set(findings.keys).union(icmpHosts)
        if let localIP = context.localIP, hosts.contains(localIP) { active.insert(localIP) }
        if let gateway = context.gateway, hosts.contains(gateway) { active.insert(gateway) }
        let activeHosts = active.sorted { (IPv4Address($0)?.raw ?? 0) < (IPv4Address($1)?.raw ?? 0) }

        // Phase 2: detailed port scan + greetings on responsive hosts.
        let detailedPorts = Array(Set(configuration.detailedPorts)).sorted()
        let detailWork: [HostWork] = activeHosts.flatMap { host in detailedPorts.map { HostWork(host: host, port: $0) } }
        let totalDetail = max(1, detailWork.count)
        var completedDetail = 0
        var portsByHost: [String: [OpenPort]] = [:]
        let bannerTimeout = configuration.bannerTimeout
        progress(ScanProgress(fraction: 0.50, phase: "Identifying devices", detail: activeHosts.count == 0 ? "No hosts answered" : "Inspecting \(activeHosts.count) hosts"))

        await withTaskGroup(of: (String, OpenPort?).self) { group in
            var iterator = detailWork.makeIterator()
            var inFlight = 0
            for _ in 0..<min(configuration.maxDetailConcurrency, detailWork.count) {
                if let work = iterator.next() {
                    inFlight += 1
                    group.addTask {
                        let openPort = await inspect(host: work.host, port: work.port, connectTimeout: timeout, bannerTimeout: bannerTimeout)
                        return (work.host, openPort)
                    }
                }
            }
            while inFlight > 0 {
                guard let (host, openPort) = await group.next() else { break }
                inFlight -= 1
                completedDetail += 1
                if let openPort {
                    portsByHost[host, default: []].append(openPort)
                }
                if completedDetail % 8 == 0 || completedDetail == totalDetail {
                    let fraction = 0.50 + 0.30 * Double(completedDetail) / Double(totalDetail)
                    let openCount = portsByHost.values.reduce(0) { $0 + $1.count }
                    progress(ScanProgress(fraction: fraction, phase: "Identifying devices", detail: openCount == 0 ? "Checking common services" : "\(openCount) open services so far"))
                }
                if let next = iterator.next() {
                    inFlight += 1
                    group.addTask {
                        let openPort = await inspect(host: next.host, port: next.port, connectTimeout: timeout, bannerTimeout: bannerTimeout)
                        return (next.host, openPort)
                    }
                }
            }
        }

        // Phase 3: names and descriptions from reverse DNS, NetBIOS and SSDP/UPnP.
        var enrichment: [String: Enrichment] = [:]
        if !activeHosts.isEmpty {
            progress(ScanProgress(fraction: 0.82, phase: "Reading names", detail: "Asking devices who they are"))
            await withTaskGroup(of: (String, Enrichment).self) { group in
                for host in activeHosts {
                    group.addTask {
                        var info = Enrichment()
                        await withTaskGroup(of: EnrichmentPiece.self) { inner in
                            if configuration.useReverseDNS {
                                inner.addTask { .dns(await TCPProbe.reverseDNS(ip: host)) }
                            }
                            if configuration.useSNMP {
                                inner.addTask { .snmp(await SNMPProbe.fetchSystem(host: host, timeout: configuration.snmpTimeout)) }
                            }
                            if configuration.useNetBIOS {
                                inner.addTask { .netbios(await LocalUDPProbe.netBIOSNames(host: host)) }
                            }
                            if configuration.useSSDP {
                                inner.addTask { .ssdp(await LocalUDPProbe.ssdpSearch(host: host, timeout: configuration.ssdpTimeout)) }
                            }
                            for await piece in inner {
                                switch piece {
                                case .dns(let name): info.reverseName = name
                                case .snmp(let system):
                                    info.snmpName = system.name
                                    info.snmpDescription = system.description
                                case .netbios(let names): info.netbiosNames = names
                                case .ssdp(let replies): info.ssdpReplies = replies
                                }
                            }
                        }
                        return (host, info)
                    }
                }
                for await (host, info) in group {
                    enrichment[host] = info
                }
            }
            progress(ScanProgress(fraction: 0.92, phase: "Finishing up", detail: "Matching names and makers"))
        }

        // Assemble devices from what TCP told us.
        var devicesByIP: [String: LocalDevice] = [:]
        for host in activeHosts {
            var device = LocalDevice(identityKey: "ip:\(host)", ip: host)
            device.openPorts = (portsByHost[host] ?? []).sorted { $0.port < $1.port }
            // Use a web UI title as a fallback name (for example "FRITZ!Box 7530" or "DiskStation").
            device.webTitle = device.openPorts.compactMap { port -> String? in
                guard PortCatalog.webPorts.contains(port.port) else { return nil }
                return BannerParsers.deviceName(fromHTTPBanner: port.banner)
            }.first
            if let hit = findings[host] {
                device.rttMs = hit.minRTT
                if !hit.openPorts.isEmpty { device.discoveryMethods.insert("TCP") }
            }
            if icmpHosts.contains(host) { device.discoveryMethods.insert("Ping") }
            if host == context.localIP {
                device.isSelf = true
                device.discoveryMethods.insert("This device")
                if let ownName = LocalDevice.prettyDeviceName(configuration.selfName) { device.hostname = ownName }
            }
            if host == context.gateway, !device.isSelf { device.isGateway = true; device.discoveryMethods.insert("Router") }

            if let info = enrichment[host] {
                if let raw = info.reverseName {
                    let cleaned = raw.trimmingCharacters(in: CharacterSet(charactersIn: "."))
                    let lower = cleaned.lowercased()
                    if !cleaned.isEmpty, cleaned != host, lower != "localhost", !lower.hasPrefix("localhost.") {
                        device.hostname = cleaned
                    }
                }
                // Routers, NAS boxes and printers often publish their configured name via SNMP.
                if device.hostname == nil, let snmp = LocalDevice.prettyDeviceName(info.snmpName) {
                    device.hostname = snmp
                    device.discoveryMethods.insert("SNMP")
                }
                if !info.netbiosNames.isEmpty {
                    let names = NetBIOSCodec.workstation(from: info.netbiosNames)
                    device.netbiosName = names.name
                    device.netbiosWorkgroup = names.workgroup
                    device.discoveryMethods.insert("NetBIOS")
                }
                var location: String?
                var server: String?
                for reply in info.ssdpReplies {
                    if location == nil { location = SSDPProtocol.location(from: reply) }
                    if server == nil { server = SSDPProtocol.server(from: reply) }
                }
                if location != nil || server != nil {
                    device.discoveryMethods.insert("SSDP")
                    device.ssdpLocation = location
                    device.ssdpServer = server
                    if let location, let upnp = await LocalUDPProbe.upnpDescription(at: location) {
                        device.ssdpFriendlyName = upnp.friendlyName
                        device.ssdpManufacturer = upnp.manufacturer
                        device.ssdpModel = upnp.modelName
                        device.ssdpModelNumber = upnp.modelNumber
                        device.ssdpUDN = upnp.udn
                    }
                }
            }
            devicesByIP[host] = device
        }

        // Phase 4: merge Bonjour and multicast SSDP results. Both can add devices that never opened
        // a TCP port and never answered a ping (printers, speakers, NAS boxes, smart-home bridges).
        func isOnScannedNetwork(_ ip: String) -> Bool {
            if let subnet, let address = IPv4Address(ip), subnet.contains(address) { return true }
            if ip == context.localIP || ip == context.gateway { return true }
            return configuration.hostOverride != nil
        }
        let bonjourResults = await bonjourTask?.value ?? []
        if !bonjourResults.isEmpty {
            let grouped = Dictionary(grouping: bonjourResults.filter { $0.ip != nil }, by: { $0.ip! })
            for (ip, results) in grouped {
                guard isOnScannedNetwork(ip) else { continue }
                var device = devicesByIP[ip] ?? LocalDevice(identityKey: "ip:\(ip)", ip: ip, discoveryMethods: ["Bonjour"])
                mergeBonjour(results, into: &device)
                devicesByIP[ip] = device
            }
        }

        let multicastReplies = await multicastSSDPTask?.value ?? []
        if !multicastReplies.isEmpty {
            let grouped = Dictionary(grouping: multicastReplies, by: \.host)
            for (ip, replies) in grouped {
                guard isOnScannedNetwork(ip) else { continue }
                var device = devicesByIP[ip] ?? LocalDevice(identityKey: "ip:\(ip)", ip: ip, discoveryMethods: ["SSDP"])
                device.discoveryMethods.insert("SSDP")
                var location: String?
                var server: String?
                for reply in replies {
                    if location == nil { location = SSDPProtocol.location(from: reply.data) }
                    if server == nil { server = SSDPProtocol.server(from: reply.data) }
                }
                if let server, device.ssdpServer == nil { device.ssdpServer = server }
                if let location {
                    let isNewLocation = device.ssdpLocation != location
                    device.ssdpLocation = location
                    if (isNewLocation || device.ssdpFriendlyName == nil), let upnp = await LocalUDPProbe.upnpDescription(at: location) {
                        device.ssdpFriendlyName = upnp.friendlyName
                        device.ssdpManufacturer = upnp.manufacturer
                        device.ssdpModel = upnp.modelName
                        device.ssdpModelNumber = upnp.modelNumber
                        device.ssdpUDN = upnp.udn
                    }
                }
                devicesByIP[ip] = device
            }
        }

        // The ARP cache now holds the MAC of every host that answered ping or TCP, so the maker can
        // be looked up from the IEEE OUI table (Raspberry Pi, Espressif and so on), like WiFiMan.
        let arpEntries = ARPProbe.entries()

        // Final touches: maker, model, identity and kind.
        var devices = Array(devicesByIP.values)
        for index in devices.indices {
            var device = devices[index]
            if device.mac == nil, let mac = arpEntries[device.ip] {
                device.mac = mac
                device.discoveryMethods.insert("ARP")
            }
            let bonjourVendor = device.vendor
            if let mac = device.mac {
                if let oui = OUILookup.vendor(forMAC: mac) { device.vendor = oui }
            }
            if device.vendor == nil, let bonjourVendor, !bonjourVendor.isEmpty {
                device.vendor = bonjourVendor
            } else if device.vendor == nil, let ssdpMaker = device.ssdpManufacturer, !ssdpMaker.isEmpty {
                device.vendor = ssdpMaker
            }
            if device.vendor == nil {
                // iOS hides hardware addresses for most gadgets, so the OUI lookup above often has
                // nothing to work with. Fall back to the names the device itself shares: default
                // hostnames, mDNS models and SNMP descriptions reveal Raspberry Pi and Espressif.
                var hints: [String?] = [
                    device.hostname, device.bonjourName, device.netbiosName, device.ssdpFriendlyName,
                    device.ssdpServer, device.ssdpModel, device.model, device.webTitle, device.webServer
                ]
                if let enrichment = enrichment[device.ip] {
                    hints.append(enrichment.snmpDescription)
                    hints.append(enrichment.snmpName)
                }
                if let inferred = MakerHints.vendor(from: hints) {
                    device.vendor = inferred
                    device.discoveryMethods.insert("Name hint")
                }
            }
            if device.model == nil, let ssdpModel = device.ssdpModel, !ssdpModel.isEmpty {
                device.model = ssdpModel
            }
            device.lastSeen = Date()
            device.refreshIdentity()
            device.kind = DeviceClassifier.classify(device)
            devices[index] = device
        }
        devices.sort { (IPv4Address($0.ip)?.raw ?? 0) < (IPv4Address($1.ip)?.raw ?? 0) }
        let elapsed = Date().timeIntervalSince(started)
        progress(ScanProgress(fraction: 1, phase: "Scan complete", detail: "\(devices.count) devices in \(String(format: "%.1f", elapsed)) s"))
        return ScanSummary(devices: devices, context: context, probedHostCount: findings.count, errorMessage: nil)
    }

    // MARK: - Per-port inspection

    private static func inspect(host: String, port: UInt16, connectTimeout: TimeInterval, bannerTimeout: TimeInterval) async -> OpenPort? {
        let result = await TCPProbe.connect(host: host, port: port, timeout: connectTimeout)
        guard result.open else { return nil }
        let info = PortCatalog.info(for: port)
        let kind = PortCatalog.bannerKind(for: port)
        var banner: String?
        if kind != .none {
            banner = await TCPProbe.fetchBanner(host: host, port: port, kind: kind, timeout: bannerTimeout)
        }
        let roundedLatency = result.latencyMs.map { (($0 * 10).rounded()) / 10 }
        return OpenPort(port: port, service: info.service, risk: info.risk, category: info.category, latencyMs: roundedLatency, banner: banner)
    }

    // MARK: - Bonjour merge

    private static func typePriority(_ type: String) -> Int {
        let order = ["_airplay", "_googlecast", "_raop", "_sonos", "_spotify-connect", "_hap", "_companion-link", "_ipp", "_printer", "_pdl-datastream", "_uscan", "_workstation", "_smb", "_afpovertcp", "_ssh", "_http", "_https", "_androidtvremote2", "_daap", "_amzn-wplay", "_homekit", "_home-assistant", "_scanner"]
        let lower = type.lowercased()
        if let index = order.firstIndex(where: { lower.hasPrefix($0) }) { return index }
        return order.count
    }

    private static func mergeBonjour(_ results: [BonjourResult], into device: inout LocalDevice) {
        let sorted = results.sorted { typePriority($0.type) < typePriority($1.type) }
        for result in sorted {
            let service = AdvertisedService(name: result.name, type: result.type, port: result.port, txt: result.txt)
            if !device.services.contains(where: { $0.type == service.type && $0.name == service.name && $0.port == service.port }) {
                device.services.append(service)
            }
            device.discoveryMethods.insert("Bonjour")

            if device.bonjourName == nil {
                var candidate = result.txt["fn"]?.trimmingCharacters(in: .whitespacesAndNewlines)
                if candidate?.isEmpty != false { candidate = nil }
                if candidate == nil {
                    var name = result.name
                    if let at = name.lastIndex(of: "@"), name.contains("@") {
                        name = String(name[name.index(after: at)...])
                    }
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { candidate = trimmed }
                }
                if let candidate { device.bonjourName = candidate }
            }
            if device.model == nil, let model = result.advertisedModel {
                device.model = model
            }
            if device.vendor == nil, let manufacturer = result.advertisedManufacturer {
                device.vendor = manufacturer
            }
            if device.mac == nil, let mac = result.advertisedMAC {
                device.mac = mac
            }
        }
        device.services.sort { typePriority($0.type) < typePriority($1.type) }
    }
}
