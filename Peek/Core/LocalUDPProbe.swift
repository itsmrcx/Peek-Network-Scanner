import Foundation
import Darwin

/// One UDP reply together with the address that sent it (useful for multicast discovery, where
/// the sender isn't known in advance).
struct UDPDatagram: Hashable {
    let host: String
    let data: Data
}

/// UDP helpers for the two classic no-account-needed discovery protocols on home networks:
/// NetBIOS node status (names of Windows / Samba machines) and SSDP/UPnP (media devices, NAS, printers).
enum LocalUDPProbe {
    /// Sends one datagram to a host and collects reply payloads until the deadline.
    static func exchange(host: String, port: UInt16, payload: Data, timeout: TimeInterval, maxResponses: Int = 4) async -> [Data] {
        await exchangeWithSource(host: host, port: port, payload: payload, timeout: timeout, maxResponses: maxResponses).map(\.data)
    }

    /// Sends one datagram and keeps the sender address of every reply. For multicast SSDP this is
    /// how devices that answer no TCP ports are discovered and attributed to the right IP.
    static func exchangeWithSource(host: String, port: UInt16, payload: Data, timeout: TimeInterval, maxResponses: Int = 4) async -> [UDPDatagram] {
        await Task.detached(priority: .utility) { () -> [UDPDatagram] in
            let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard fd >= 0 else { return [] }
            defer { close(fd) }

            var yes: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))

            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = port.bigEndian
            guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { return [] }

            let sockLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let sent = payload.withUnsafeBytes { raw -> Int in
                withUnsafePointer(to: &address) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                        sendto(fd, raw.baseAddress, raw.count, 0, sockaddrPointer, sockLen)
                    }
                }
            }
            guard sent == payload.count else { return [] }

            let deadline = Date().addingTimeInterval(timeout)
            var responses: [UDPDatagram] = []
            var buffer = [UInt8](repeating: 0, count: 4096)
            while responses.count < maxResponses, Date() < deadline {
                let remaining = Int32(max(0, deadline.timeIntervalSinceNow * 1000))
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
                        let sender = withUnsafePointer(to: &from) { pointer -> String? in
                            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                                NetworkInfo.ipv4String(sockaddrPointer)
                            }
                        }
                        if let sender {
                            responses.append(UDPDatagram(host: sender, data: Data(buffer[0..<count])))
                        }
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
            return responses
        }.value
    }

    /// Asks a host for its NetBIOS names (workstation name, workgroup, services).
    static func netBIOSNames(host: String, timeout: TimeInterval = 0.7) async -> [NetBIOSName] {
        let replies = await exchange(host: host, port: 137, payload: NetBIOSCodec.statusQuery(), timeout: timeout, maxResponses: 1)
        guard let reply = replies.first else { return [] }
        return NetBIOSCodec.parseStatusResponse(reply)
    }

    /// Unicast SSDP search. Many UPnP devices answer directly even when multicast is restricted.
    static func ssdpSearch(host: String, timeout: TimeInterval = 1.0) async -> [Data] {
        await exchange(host: host, port: 1900, payload: SSDPProtocol.searchRequest(), timeout: timeout, maxResponses: 6)
    }

    /// Multicast SSDP search, used once per scan as a best-effort extra discovery path.
    static func ssdpMulticast(timeout: TimeInterval = 1.6) async -> [Data] {
        await ssdpMulticastWithSource(timeout: timeout).map(\.data)
    }

    /// Multicast SSDP search that also reports which host sent each reply.
    static func ssdpMulticastWithSource(timeout: TimeInterval = 1.6) async -> [UDPDatagram] {
        await exchangeWithSource(host: SSDPProtocol.multicastHost, port: SSDPProtocol.port, payload: SSDPProtocol.searchRequest(), timeout: timeout, maxResponses: 24)
    }

    /// Downloads and parses a UPnP device description from the LOCATION URL in an SSDP reply.
    static func upnpDescription(at location: String) async -> BannerParsers.UPnPDevice? {
        guard let url = URL(string: location), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 2.5
        configuration.timeoutIntervalForResource = 4
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url)
        request.setValue("Peek/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("close", forHTTPHeaderField: "Connection")
        do {
            let (data, _) = try await session.data(for: request)
            guard data.count > 0, data.count <= 256_000 else { return nil }
            let xml = String(decoding: data, as: UTF8.self)
            guard xml.lowercased().contains("root") || xml.lowercased().contains("friendlyname") else { return nil }
            return BannerParsers.parseUPnPDescription(xml)
        } catch {
            return nil
        }
    }
}
