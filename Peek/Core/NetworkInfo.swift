import Foundation
import Darwin

/// The first 36 bytes of the kernel's `struct rt_msghdr` (the part before `rtm_rmx`).
/// The iOS SDK does not expose `rt_msghdr` or its RTF_*/RTA_* constants, but the kernel still
/// uses this exact layout for routing-socket dumps on both iOS and macOS.
struct RouteMessageHeader {
    var rtm_msglen: UInt16 = 0
    var rtm_version: UInt8 = 0
    var rtm_type: UInt8 = 0
    var rtm_index: UInt16 = 0
    var rtm_flags: Int32 = 0
    var rtm_addrs: Int32 = 0
    var rtm_pid: Int32 = 0
    var rtm_seq: Int32 = 0
    var rtm_errno: Int32 = 0
    var rtm_use: Int32 = 0
    var rtm_inits: UInt32 = 0
}

/// Routing-table constants from `<net/route.h>`, repeated here so the code compiles on iOS.
enum RouteTable {
    static let version: UInt8 = 5
    static let flagUp: Int32 = 0x1
    static let flagGateway: Int32 = 0x2
    static let flagLLInfo: Int32 = 0x400
    static let addrDestination: Int32 = 0x1
    static let addrGateway: Int32 = 0x2
    static let addrNetmask: Int32 = 0x4
}

/// Reads the phone's local network setup: interface addresses, subnet, default gateway and DNS.
enum NetworkInfo {
    struct Interface {
        let name: String
        let address: String
        let netmask: String
        let flags: Int32

        var isUp: Bool { (flags & IFF_UP) != 0 }
        var isLoopback: Bool { (flags & IFF_LOOPBACK) != 0 }
        var isPointToPoint: Bool { (flags & IFF_POINTOPOINT) != 0 }
    }

    static func interfaces() -> [Interface] {
        var result: [Interface] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return result }
        defer { freeifaddrs(ifaddr) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let pointer = cursor {
            defer { cursor = pointer.pointee.ifa_next }
            let flags = Int32(pointer.pointee.ifa_flags)
            guard let addr = pointer.pointee.ifa_addr, Int32(addr.pointee.sa_family) == AF_INET else { continue }
            let name = String(cString: pointer.pointee.ifa_name)
            guard let address = ipv4String(addr) else { continue }
            var netmask = "255.255.255.255"
            if let mask = pointer.pointee.ifa_netmask, let maskString = ipv4String(mask) {
                netmask = maskString
            }
            result.append(Interface(name: name, address: address, netmask: netmask, flags: flags))
        }
        return result
    }

    static func ipv4String(_ sa: UnsafePointer<sockaddr>) -> String? {
        guard Int32(sa.pointee.sa_family) == AF_INET else { return nil }
        var sin = UnsafeRawPointer(sa).assumingMemoryBound(to: sockaddr_in.self).pointee
        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN) + 1)
        let converted = withUnsafePointer(to: &sin.sin_addr) { pointer in
            inet_ntop(AF_INET, pointer, &buffer, socklen_t(INET_ADDRSTRLEN))
        }
        guard converted != nil else { return nil }
        return String(cString: buffer)
    }

    /// The interface used for local scanning. On iPhone, Wi-Fi is `en0`.
    static func primaryInterface(from list: [Interface]? = nil) -> Interface? {
        let all = list ?? interfaces()
        let wireless = all.filter { $0.isUp && !$0.isLoopback && !$0.isPointToPoint && ($0.name.hasPrefix("en")) && $0.address != "0.0.0.0" && !$0.address.hasPrefix("169.254.") }
        if let en0 = wireless.first(where: { $0.name == "en0" }) { return en0 }
        if let first = wireless.first { return first }
        return nil
    }

    /// This iPhone's own name as set in Settings > General > About. On iOS 16+ `UIDevice.current.name`
    /// usually returns only "iPhone" unless the build has a special entitlement, while the system
    /// host name still carries the user-assigned name (for example "Andrei's iPhone").
    static var selfDeviceName: String {
        if let pretty = LocalDevice.prettyDeviceName(ProcessInfo.processInfo.hostName) { return pretty }
        return "This iPhone"
    }

    static func dnsServers() -> [String] {
        guard let text = try? String(contentsOfFile: "/etc/resolv.conf", encoding: .utf8) else { return [] }
        var servers: [String] = []
        for line in text.components(separatedBy: CharacterSet.newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.lowercased().hasPrefix("nameserver") else { continue }
            let value = trimmed.dropFirst("nameserver".count).trimmingCharacters(in: .whitespaces)
            guard IPv4Address(String(value)) != nil || value.contains(":") else { continue }
            if !servers.contains(String(value)) { servers.append(String(value)) }
        }
        return servers
    }

    /// Default IPv4 gateway from the kernel routing table.
    static func defaultGateway() -> String? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_DUMP, 0]
        var length = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, UInt32(mib.count), &buffer, &length, nil, 0) == 0 else { return nil }
        let headerSize = MemoryLayout<RouteMessageHeader>.size
        var fallback: String?
        return buffer.withUnsafeBytes { raw -> String? in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
            var offset = 0
            while offset + headerSize <= length {
                let rtm = UnsafeRawPointer(base + offset).loadUnaligned(as: RouteMessageHeader.self)
                let messageLength = Int(rtm.rtm_msglen)
                guard messageLength > headerSize, offset + messageLength <= length else { break }
                defer { offset += messageLength }
                let flags = Int32(rtm.rtm_flags)
                guard (flags & RouteTable.flagUp) != 0, (flags & RouteTable.flagGateway) != 0 else { continue }
                let addresses = Int32(rtm.rtm_addrs)
                var destination: String?
                var gateway: String?
                var netmask: String?
                var cursor = offset + headerSize
                for (bit, slot) in [(RouteTable.addrDestination, 0), (RouteTable.addrGateway, 1), (RouteTable.addrNetmask, 2)] {
                    guard (addresses & bit) != 0 else { continue }
                    guard cursor + MemoryLayout<sockaddr>.size <= offset + messageLength else { break }
                    let sa = UnsafeRawPointer(base + cursor).assumingMemoryBound(to: sockaddr.self)
                    let text = Int32(sa.pointee.sa_family) == AF_INET ? ipv4String(sa) : nil
                    switch slot {
                    case 0: destination = text
                    case 1: gateway = text
                    default: netmask = text
                    }
                    let rawLength = Int(sa.pointee.sa_len)
                    let step = rawLength > 0 ? (rawLength + 3) & ~3 : MemoryLayout<sockaddr_in>.size
                    cursor += step
                }
                guard let gw = gateway, gw != "0.0.0.0", gw != "127.0.0.1" else { continue }
                let isDefault = destination == "0.0.0.0" || destination == nil
                if isDefault && (netmask == "0.0.0.0" || netmask == nil) {
                    if destination == "0.0.0.0" { return gw }
                    if fallback == nil { fallback = gw }
                }
            }
            return fallback
        }
    }

    static func context() -> NetworkContext {
        var context = NetworkContext()
        context.hostname = ProcessInfo.processInfo.hostName
        context.dnsServers = dnsServers()
        guard let primary = primaryInterface() else { return context }
        context.interfaceName = primary.name
        context.localIP = primary.address
        context.netmask = primary.netmask
        context.isWiFi = primary.name.hasPrefix("en")
        context.gateway = defaultGateway()
        if let address = IPv4Address(primary.address), let mask = IPv4Address(primary.netmask), let subnet = IPv4Subnet(address: address, netmask: mask) {
            context.prefixLength = subnet.prefix
            context.cidr = subnet.cidrLabel
            context.broadcast = subnet.broadcastAddress.string
        }
        return context
    }

    /// Subnet to scan for the primary interface, if any.
    static func scanSubnet(for context: NetworkContext) -> IPv4Subnet? {
        guard let ip = context.localIP.flatMap(IPv4Address.init), let mask = context.netmask.flatMap(IPv4Address.init) else { return nil }
        return IPv4Subnet(address: ip, netmask: mask)
    }
}
