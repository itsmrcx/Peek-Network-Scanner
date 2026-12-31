import Foundation
import Darwin

/// A lightweight ICMP echo sweep. iPhones don't let apps read the ARP table, so many gadgets that
/// expose no TCP ports (phones, tablets, watches, sleepy IoT gear) are only visible if they answer a
/// ping. Apple's SimplePing uses the same unprivileged `SOCK_DGRAM` / `IPPROTO_ICMP` socket on iOS.
enum ICMPProbe {
    static let payload: [UInt8] = Array("Peek".utf8)

    /// Internet checksum (RFC 1071). A packet carrying its own valid checksum sums to zero.
    static func checksum(_ bytes: [UInt8]) -> UInt16 {
        var sum: UInt32 = 0
        var index = 0
        while index < bytes.count {
            let high = UInt32(bytes[index]) << 8
            let low = index + 1 < bytes.count ? UInt32(bytes[index + 1]) : 0
            sum += high | low
            index += 2
        }
        while sum >> 16 != 0 {
            sum = (sum & 0xFFFF) + (sum >> 16)
        }
        return ~UInt16(sum & 0xFFFF)
    }

    /// Builds an ICMP echo request: type 8, code 0, checksum, identifier, sequence and a short payload.
    static func makeEchoRequest(identifier: UInt16 = 0, sequence: UInt16 = 1) -> Data {
        var bytes = [UInt8](repeating: 0, count: 8 + payload.count)
        bytes[0] = 8
        bytes[1] = 0
        bytes[4] = UInt8(identifier >> 8)
        bytes[5] = UInt8(identifier & 0xFF)
        bytes[6] = UInt8(sequence >> 8)
        bytes[7] = UInt8(sequence & 0xFF)
        for (offset, byte) in payload.enumerated() {
            bytes[8 + offset] = byte
        }
        let sum = checksum(bytes)
        bytes[2] = UInt8(sum >> 8)
        bytes[3] = UInt8(sum & 0xFF)
        return Data(bytes)
    }

    /// True when the datagram is an ICMP echo reply for our sequence. Accepts both the bare ICMP
    /// message returned by `SOCK_DGRAM` and a raw packet that still carries an IPv4 header.
    static func echoReplySequence(_ packet: Data) -> UInt16? {
        let bytes = [UInt8](packet)
        guard !bytes.isEmpty else { return nil }
        var offset = 0
        if bytes[0] >> 4 == 4 {
            guard bytes.count >= 20 else { return nil }
            offset = Int(bytes[0] & 0x0F) * 4
        }
        guard offset >= 0, bytes.count >= offset + 8 else { return nil }
        guard bytes[offset] == 0, bytes[offset + 1] == 0 else { return nil }
        return UInt16(bytes[offset + 6]) << 8 | UInt16(bytes[offset + 7])
    }

    static func isEchoReply(_ packet: Data, sequence: UInt16) -> Bool {
        echoReplySequence(packet) == sequence
    }

    /// True when the datagram really came from the address we pinged. Unprivileged ICMP sockets
    /// can receive echo replies meant for other probes running at the same time; without this check
    /// one fast responder made dozens of silent addresses look alive.
    static func isFromTarget(_ from: sockaddr_storage, target: in_addr) -> Bool {
        var storage = from
        return withUnsafeBytes(of: &storage) { raw in
            guard raw.count >= MemoryLayout<sockaddr_in>.size else { return false }
            let sin = raw.loadUnaligned(as: sockaddr_in.self)
            return sin.sin_family == sa_family_t(AF_INET) && sin.sin_addr.s_addr == target.s_addr
        }
    }

    /// Pings one address and returns the round-trip time in milliseconds, or nil on no reply/error.
    /// This blocks the calling thread for at most `timeout`; callers use a dedicated queue.
    static func pingSync(host: String, timeout: TimeInterval = 0.8) -> Double? {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { return nil }

        let sequence: UInt16 = 1
        let request = makeEchoRequest(identifier: UInt16(truncatingIfNeeded: fd), sequence: sequence)
        let sockLen = socklen_t(MemoryLayout<sockaddr_in>.size)
        let start = DispatchTime.now().uptimeNanoseconds
        let sent = request.withUnsafeBytes { raw -> Int in
            withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                    sendto(fd, raw.baseAddress, raw.count, 0, sockaddrPointer, sockLen)
                }
            }
        }
        guard sent == request.count else { return nil }

        let deadline = Date().addingTimeInterval(timeout)
        var buffer = [UInt8](repeating: 0, count: 2048)
        while true {
            let remaining = Int32(max(0, deadline.timeIntervalSinceNow * 1000))
            if remaining <= 0 { return nil }
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, remaining)
            if ready > 0, (descriptor.revents & Int16(POLLIN)) != 0 {
                var from = sockaddr_storage()
                var fromLength = socklen_t(MemoryLayout<sockaddr_storage>.size)
                let count = withUnsafeMutablePointer(to: &from) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                        recvfrom(fd, &buffer, buffer.count, 0, sockaddrPointer, &fromLength)
                    }
                }
                if count > 0 {
                    // Only a reply from the host we actually pinged counts. Replies from other
                    // addresses are ignored and we keep waiting for ours until the deadline.
                    if isFromTarget(from, target: address.sin_addr),
                       isEchoReply(Data(buffer[0..<count]), sequence: sequence) {
                        return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000.0
                    }
                } else if count < 0 && errno == EINTR {
                    continue
                } else {
                    return nil
                }
            } else if ready == 0 {
                return nil
            } else if errno != EINTR {
                return nil
            }
        }
    }

    /// Async wrapper for a single ping. The blocking socket work runs on a GCD queue, never on
    /// Swift's cooperative pool.
    static func ping(host: String, timeout: TimeInterval = 0.8) async -> Double? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: pingSync(host: host, timeout: timeout))
            }
        }
    }

    /// Dedicated queue for the ping sweep. Pings block their thread in `poll`; running dozens of
    /// them on Swift's cooperative pool starved the TCP discovery step and delayed the first
    /// results by 20+ seconds, which made the scan feel stuck.
    private static let sweepQueue = DispatchQueue(label: "peek.icmp.sweep", qos: .utility, attributes: .concurrent)

    /// Sends one echo request to every host from a single socket, each with its own sequence
    /// number, then waits up to one timeout for the replies. All pings are in flight together, so a
    /// whole /24 finishes in under a second instead of waiting on dozens of blocked threads.
    static func sweepSync(hosts: [String], timeout: TimeInterval = 0.8) -> [String: Double] {
        guard !hosts.isEmpty else { return [:] }
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)
        guard fd >= 0 else { return [:] }
        defer { close(fd) }

        struct Pending {
            let host: String
            let target: in_addr
            let sentAt: UInt64
        }
        var pending: [UInt16: Pending] = [:]
        let sockLen = socklen_t(MemoryLayout<sockaddr_in>.size)
        for (offset, host) in hosts.prefix(65_534).enumerated() {
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { continue }
            // Sequence 0 is skipped so an uninitialised reply can never match a real host.
            let sequence = UInt16(offset + 1)
            let request = makeEchoRequest(identifier: UInt16(truncatingIfNeeded: fd), sequence: sequence)
            let sentAt = DispatchTime.now().uptimeNanoseconds
            let sent = request.withUnsafeBytes { raw -> Int in
                withUnsafePointer(to: &address) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                        sendto(fd, raw.baseAddress, raw.count, 0, sockaddrPointer, sockLen)
                    }
                }
            }
            if sent == request.count {
                pending[sequence] = Pending(host: host, target: address.sin_addr, sentAt: sentAt)
            }
        }

        var results: [String: Double] = [:]
        let deadline = Date().addingTimeInterval(timeout)
        var buffer = [UInt8](repeating: 0, count: 2048)
        while !pending.isEmpty {
            let remaining = Int32(max(0, deadline.timeIntervalSinceNow * 1000))
            if remaining <= 0 { break }
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, remaining)
            if ready > 0, (descriptor.revents & Int16(POLLIN)) != 0 {
                var from = sockaddr_storage()
                var fromLength = socklen_t(MemoryLayout<sockaddr_storage>.size)
                let count = withUnsafeMutablePointer(to: &from) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                        recvfrom(fd, &buffer, buffer.count, 0, sockaddrPointer, &fromLength)
                    }
                }
                if count > 0 {
                    guard let sequence = echoReplySequence(Data(buffer[0..<count])),
                          let entry = pending[sequence],
                          isFromTarget(from, target: entry.target) else { continue }
                    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - entry.sentAt) / 1_000_000.0
                    results[entry.host] = elapsed
                    pending.removeValue(forKey: sequence)
                } else if count < 0 && errno == EINTR {
                    continue
                } else {
                    break
                }
            } else if ready == 0 {
                break
            } else if errno != EINTR {
                break
            }
        }
        return results
    }

    /// Runs the blocking sweep on a dedicated queue, never on Swift's cooperative pool.
    static func sweep(hosts: [String], timeout: TimeInterval = 0.8, concurrency: Int = 96) async -> [String: Double] {
        guard !hosts.isEmpty else { return [:] }
        return await withCheckedContinuation { continuation in
            sweepQueue.async {
                continuation.resume(returning: sweepSync(hosts: hosts, timeout: timeout))
            }
        }
    }
}
