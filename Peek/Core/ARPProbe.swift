import Foundation
import Darwin

/// Reads the kernel's ARP cache, which maps the IP addresses Peek just talked to (ping/TCP) to
/// their hardware MAC addresses. With a MAC, the IEEE OUI table can name the maker (Raspberry Pi,
/// Espressif, Samsung and so on), the same way WiFiMan and Fing do.
///
/// This is best effort: some iOS builds restrict the routing-table dump. When that happens the
/// function returns an empty map and discovery simply carries on without hardware addresses.
enum ARPProbe {
    /// Hardware addresses currently cached, keyed by IPv4 address ("AA:BB:CC:DD:EE:FF").
    static func entries() -> [String: String] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_FLAGS, RouteTable.flagLLInfo]
        var length = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &length, nil, 0) == 0, length > 0 else { return [:] }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, UInt32(mib.count), &buffer, &length, nil, 0) == 0, length > 0 else { return [:] }
        return parse(buffer, length: length)
    }

    /// Exposed for tests: walks a routing-table dump and keeps only AF_INET ARP entries with a
    /// six-byte link-layer address.
    static func parse(_ buffer: [UInt8], length: Int) -> [String: String] {
        var result: [String: String] = [:]
        let headerSize = MemoryLayout<RouteMessageHeader>.size
        let addressOffset = MemoryLayout<sockaddr_in>.offset(of: \.sin_addr) ?? 4
        let dataOffset = MemoryLayout<sockaddr_dl>.offset(of: \.sdl_data) ?? 8
        let limit = min(length, buffer.count)
        buffer.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var offset = 0
            while offset + headerSize <= limit {
                let header = UnsafeRawPointer(base + offset).loadUnaligned(as: RouteMessageHeader.self)
                let messageLength = Int(header.rtm_msglen)
                guard messageLength > headerSize, offset + messageLength <= limit else { break }
                defer { offset += messageLength }
                guard header.rtm_version == RouteTable.version else { continue }

                let destination = base + offset + headerSize
                let sin = UnsafeRawPointer(destination).loadUnaligned(as: sockaddr_in.self)
                guard sin.sin_family == sa_family_t(AF_INET) else { continue }
                var address = UnsafeRawPointer(destination).load(fromByteOffset: addressOffset, as: in_addr.self)
                var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN) + 1)
                guard inet_ntop(AF_INET, &address, &text, socklen_t(INET_ADDRSTRLEN)) != nil else { continue }
                let ip = String(cString: text)

                let sinLength = Int(sin.sin_len) > 0 ? Int(sin.sin_len) : MemoryLayout<sockaddr_in>.size
                let linkOffset = (sinLength + 3) & ~3
                let macStart = headerSize + linkOffset + dataOffset
                guard headerSize + linkOffset + MemoryLayout<sockaddr_dl>.size <= messageLength else { continue }
                let linkPointer = destination + linkOffset
                let link = UnsafeRawPointer(linkPointer).loadUnaligned(as: sockaddr_dl.self)
                guard Int32(link.sdl_family) == AF_LINK, link.sdl_alen == 6 else { continue }
                let nameLength = Int(link.sdl_nlen)
                let bytesStart = macStart + nameLength
                guard bytesStart + 6 <= messageLength else { continue }
                let bytes = (0..<6).map { UnsafeRawPointer(base + offset).load(fromByteOffset: bytesStart + $0, as: UInt8.self) }
                guard bytes.contains(where: { $0 != 0 }) else { continue }
                guard bytes[0] & 0x01 == 0 else { continue } // skip multicast/broadcast entries
                result[ip] = bytes.map { String(format: "%02X", $0) }.joined(separator: ":")
            }
        }
        return result
    }
}
