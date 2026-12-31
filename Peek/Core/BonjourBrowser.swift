import Foundation
import Network

/// One Bonjour (mDNS) service found on the local network.
struct BonjourResult: Hashable {
    var name: String
    var type: String
    var domain: String
    var ip: String?
    var port: UInt16?
    var txt: [String: String]
}

extension BonjourResult {
    /// Friendly device name from common TXT record keys (AirPlay, Google Cast, IPP, HomeKit).
    var advertisedFriendlyName: String? {
        for key in ["fn", "name", "ty", "model", "md", "usb_MDL"] {
            if let value = txt[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty, key != "md", key != "usb_MDL" {
                return value
            }
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Model string from TXT keys, when the device advertises one.
    var advertisedModel: String? {
        for key in ["md", "model", "ty", "usb_MDL", "am"] {
            if let value = txt[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                return value
            }
        }
        return nil
    }

    /// Manufacturer from TXT keys.
    var advertisedManufacturer: String? {
        for key in ["manufacturer", "mf", "usb_MFG", "mfg", "vendor"] {
            if let value = txt[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                return value
            }
        }
        return nil
    }

    /// Some Apple services advertise the device's MAC address in their TXT records.
    var advertisedMAC: String? {
        for key in ["deviceid", "id", "btaddr", "mac"] {
            guard let value = txt[key] else { continue }
            let candidate = value.uppercased()
            let pattern = "^([0-9A-F]{2}:){5}[0-9A-F]{2}$"
            if candidate.range(of: pattern, options: .regularExpression) != nil { return candidate }
        }
        return nil
    }
}

/// Browses common Bonjour service types for a few seconds and resolves them to IP addresses.
final class BonjourBrowser: @unchecked Sendable {
    private let queue = DispatchQueue(label: "peek.bonjour", qos: .utility)

    func browse(duration: TimeInterval = 3.5, types: [String] = ServiceTypeNames.browsedTypes) async -> [BonjourResult] {
        await withCheckedContinuation { continuation in
            let collector = Collector(continuation: continuation, queue: queue)
            let workQueue = queue
            workQueue.async {
                for type in types { collector.start(type: type) }
                workQueue.asyncAfter(deadline: .now() + duration) { collector.finish() }
            }
        }
    }

    private final class Collector: @unchecked Sendable {
        private let continuation: CheckedContinuation<[BonjourResult], Never>
        private let queue: DispatchQueue
        private var browsers: [NWBrowser] = []
        private var connections: [String: NWConnection] = [:]
        private var pending: Set<String> = []
        private var results: [String: BonjourResult] = [:]
        private var finished = false

        init(continuation: CheckedContinuation<[BonjourResult], Never>, queue: DispatchQueue) {
            self.continuation = continuation
            self.queue = queue
        }

        func start(type: String) {
            let parameters = NWParameters.tcp
            parameters.includePeerToPeer = false
            // bonjourWithTXTRecord delivers the TXT dictionary straight in the browse result, so we only
            // need to resolve the address separately.
            let browser = NWBrowser(for: .bonjourWithTXTRecord(type: type, domain: nil), using: parameters)
            browser.browseResultsChangedHandler = { [weak self] newResults, _ in
                guard let self else { return }
                for result in newResults {
                    if case let .service(name: name, type: serviceType, domain: domain, interface: _) = result.endpoint {
                        var txt: [String: String] = [:]
                        if case let .bonjour(record) = result.metadata {
                            txt = record.dictionary
                        }
                        let key = "\(serviceType)|\(name)|\(domain)"
                        if self.pending.insert(key).inserted {
                            self.results[key] = BonjourResult(name: name, type: serviceType, domain: domain, ip: nil, port: nil, txt: txt)
                            self.resolve(key: key, name: name, type: serviceType, domain: domain)
                        } else if !txt.isEmpty, var existing = self.results[key], existing.txt != txt {
                            existing.txt = txt
                            self.results[key] = existing
                        }
                    }
                }
            }
            browser.stateUpdateHandler = { _ in }
            browser.start(queue: queue)
            browsers.append(browser)
        }

        private func resolve(key: String, name: String, type: String, domain: String) {
            guard !finished else { return }
            let connection = NWConnection(to: .service(name: name, type: type, domain: domain, interface: nil), using: .tcp)
            connections[key] = connection
            connection.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    var ip: String?
                    var port: UInt16?
                    if let endpoint = connection.currentPath?.remoteEndpoint, case let .hostPort(host, remotePort) = endpoint {
                        let hostString = "\(host)"
                        if IPv4Address(hostString) != nil { ip = hostString }
                        port = remotePort.rawValue
                    }
                    self.complete(key: key, ip: ip, port: port, txt: [:])
                    connection.cancel()
                case .failed, .waiting, .cancelled:
                    self.complete(key: key, ip: nil, port: nil, txt: [:])
                    connection.cancel()
                default:
                    break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 1.8) { [weak self] in
                self?.complete(key: key, ip: nil, port: nil, txt: [:])
                connection.cancel()
            }
        }

        private func complete(key: String, ip: String?, port: UInt16?, txt: [String: String]) {
            guard var entry = results[key] else { return }
            if entry.ip == nil, let ip { entry.ip = ip }
            if entry.port == nil, let port { entry.port = port }
            if !txt.isEmpty { entry.txt.merge(txt) { _, new in new } }
            results[key] = entry
            if let existing = connections[key] {
                connections.removeValue(forKey: key)
                existing.stateUpdateHandler = nil
                existing.cancel()
            }
        }

        func finish() {
            guard !finished else { return }
            finished = true
            for browser in browsers { browser.cancel() }
            for connection in connections.values { connection.cancel() }
            browsers.removeAll()
            connections.removeAll()
            let output = results.values.filter { $0.ip != nil }
            continuation.resume(returning: Array(output))
        }
    }
}
