import Foundation

/// A small, dependency-free IPv4 address helper used for subnet maths and scanning.
struct IPv4Address: Hashable, Codable, Comparable, CustomStringConvertible {
    /// Numeric value with the first octet in the most significant byte (192.168.1.10 -> 0xC0A8010A).
    let raw: UInt32

    init(raw: UInt32) {
        self.raw = raw
    }

    /// Strict dotted-quad parser. Rejects leading zeros ("010"), spaces and out-of-range octets.
    init?(_ string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var value: UInt32 = 0
        for part in parts {
            guard !part.isEmpty, part.count <= 3 else { return nil }
            if part.count > 1 && part.first == "0" { return nil }
            guard let octet = UInt32(part), octet <= 255 else { return nil }
            value = (value << 8) | octet
        }
        self.raw = value
    }

    var octets: (UInt8, UInt8, UInt8, UInt8) {
        (UInt8((raw >> 24) & 0xFF), UInt8((raw >> 16) & 0xFF), UInt8((raw >> 8) & 0xFF), UInt8(raw & 0xFF))
    }

    var string: String {
        let o = octets
        return "\(o.0).\(o.1).\(o.2).\(o.3)"
    }

    var description: String { string }

    static func < (lhs: IPv4Address, rhs: IPv4Address) -> Bool { lhs.raw < rhs.raw }

    /// Returns `self` with the last octet replaced by `host`.
    func replacingLastOctet(_ host: UInt8) -> IPv4Address {
        IPv4Address(raw: (raw & 0xFFFFFF00) | UInt32(host))
    }
}

extension IPv4Address {
    /// Builds an address from network-order bytes (as stored in `sockaddr_in`).
    init(networkOrderBytes bytes: UInt32) {
        self.raw = UInt32(bigEndian: bytes)
    }

    /// Network-order representation suitable for `in_addr.s_addr`.
    var networkOrder: UInt32 { raw.bigEndian }
}

/// An IPv4 subnet described by an address inside it and a prefix length (0...32).
struct IPv4Subnet: Hashable, Codable, CustomStringConvertible {
    let address: IPv4Address
    let prefix: Int

    init?(address: IPv4Address, prefix: Int) {
        guard (0...32).contains(prefix) else { return nil }
        self.address = address
        self.prefix = prefix
    }

    /// Builds a subnet from an address and a contiguous dotted-quad netmask.
    init?(address: IPv4Address, netmask: IPv4Address) {
        let mask = netmask.raw
        let inverted = ~mask
        // A valid netmask is a run of ones followed by a run of zeros.
        guard (inverted & (inverted &+ 1)) == 0 else { return nil }
        self.address = address
        self.prefix = mask.nonzeroBitCount
    }

    static func mask(forPrefix prefix: Int) -> UInt32 {
        if prefix <= 0 { return 0 }
        if prefix >= 32 { return 0xFFFFFFFF }
        return ~UInt32(0) << UInt32(32 - prefix)
    }

    var maskRaw: UInt32 { Self.mask(forPrefix: prefix) }
    var mask: IPv4Address { IPv4Address(raw: maskRaw) }
    var networkRaw: UInt32 { address.raw & maskRaw }
    var broadcastRaw: UInt32 { networkRaw | ~maskRaw }
    var networkAddress: IPv4Address { IPv4Address(raw: networkRaw) }
    var broadcastAddress: IPv4Address { IPv4Address(raw: broadcastRaw) }

    /// Number of addresses that can normally be assigned to hosts.
    var usableHostCount: Int {
        switch prefix {
        case 32: return 1
        case 31: return 2
        default: return Int(broadcastRaw - networkRaw - 1)
        }
    }

    var description: String { "\(networkAddress.string)/\(prefix)" }

    func contains(_ other: IPv4Address) -> Bool {
        (other.raw & maskRaw) == networkRaw
    }

    /// All usable host addresses, capped so a huge subnet cannot freeze the phone's memory.
    func allHosts(limit: Int = 2048) -> [IPv4Address] {
        guard prefix < 31 else {
            if prefix == 32 { return [address] }
            return [IPv4Address(raw: networkRaw), IPv4Address(raw: broadcastRaw)]
        }
        let count = usableHostCount
        guard count > 0, count <= limit else { return [] }
        var result: [IPv4Address] = []
        result.reserveCapacity(count)
        var current = networkRaw &+ 1
        let last = broadcastRaw &- 1
        while current <= last {
            result.append(IPv4Address(raw: current))
            if current == UInt32.max { break }
            current &+= 1
        }
        return result
    }

    /// The addresses worth probing. Normal home networks (/24 and smaller) are scanned in full.
    /// Very large networks (for example /16) are narrowed to the /24 that holds this device.
    func scanAddresses(limit: Int = 1022) -> [IPv4Address] {
        if usableHostCount <= limit, prefix < 31 {
            let hosts = allHosts(limit: limit)
            if !hosts.isEmpty { return hosts }
        }
        let effectivePrefix = max(prefix, 24)
        guard let slice = IPv4Subnet(address: address, prefix: effectivePrefix) else { return [] }
        return slice.allHosts(limit: limit)
    }

    /// A short human label such as "192.168.1.0/24".
    var cidrLabel: String { "\(networkAddress.string)/\(prefix)" }
}
