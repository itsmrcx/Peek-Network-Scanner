import Foundation
import Network
import Darwin

struct TCPProbeResult {
    let open: Bool
    let latencyMs: Double?
}

/// TCP connect probes and greeting readers built on Network.framework.
enum TCPProbe {
    private static let queue = DispatchQueue(label: "peek.tcp", qos: .utility, attributes: .concurrent)

    /// Attempts a TCP connection. Resolves to open when the three-way handshake succeeds.
    static func connect(host: String, port: UInt16, timeout: TimeInterval) async -> TCPProbeResult {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return TCPProbeResult(open: false, latencyMs: nil) }
        return await withCheckedContinuation { continuation in
            let box = ProbeOnce(continuation)
            let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
            let start = DispatchTime.now().uptimeNanoseconds
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000.0
                    if box.finish(TCPProbeResult(open: true, latencyMs: elapsed)) { connection.cancel() }
                case .failed, .waiting, .cancelled:
                    if box.finish(TCPProbeResult(open: false, latencyMs: nil)) { connection.cancel() }
                default:
                    break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                if box.finish(TCPProbeResult(open: false, latencyMs: nil)) { connection.cancel() }
            }
        }
    }

    /// Opens a connection and reads the first greeting from text protocols such as HTTP, SSH, FTP or RTSP.
    static func fetchBanner(host: String, port: UInt16, kind: BannerKind, timeout: TimeInterval) async -> String? {
        guard kind != .none, let nwPort = NWEndpoint.Port(rawValue: port) else { return nil }
        return await withCheckedContinuation { continuation in
            let session = BannerSession(host: host, port: port, nwPort: nwPort, kind: kind, timeout: timeout, continuation: continuation, queue: queue)
            session.start()
        }
    }

    /// Reverse DNS lookup with a short deadline. Returns nil when no name is published.
    static func reverseDNS(ip: String, timeout: TimeInterval = 1.2) async -> String? {
        let lookup = Task.detached(priority: .utility) { () -> String? in
            var hints = addrinfo()
            hints.ai_flags = AI_NUMERICHOST
            hints.ai_family = AF_INET
            hints.ai_socktype = SOCK_STREAM
            var info: UnsafeMutablePointer<addrinfo>?
            guard getaddrinfo(ip, nil, &hints, &info) == 0, let first = info else { return nil }
            defer { freeaddrinfo(info) }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let status = getnameinfo(first.pointee.ai_addr, first.pointee.ai_addrlen, &buffer, socklen_t(buffer.count), nil, 0, NI_NAMEREQD)
            guard status == 0 else { return nil }
            let name = String(cString: buffer).trimmingCharacters(in: CharacterSet(charactersIn: "."))
            guard !name.isEmpty, name.lowercased() != ip else { return nil }
            return name
        }
        let timeoutTask = Task { try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000)) }
        let result = await withTaskGroup(of: String?.self, returning: String?.self) { group in
            group.addTask { await lookup.value }
            group.addTask { _ = await timeoutTask.value; return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        if result == nil { lookup.cancel() }
        return result
    }
}

private final class ProbeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<TCPProbeResult, Never>?
    private var finished = false

    init(_ continuation: CheckedContinuation<TCPProbeResult, Never>) {
        self.continuation = continuation
    }

    /// Returns true only for the first caller.
    func finish(_ value: TCPProbeResult) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !finished else { return false }
        finished = true
        let continuation = self.continuation
        self.continuation = nil
        continuation?.resume(returning: value)
        return true
    }
}

private final class BannerSession: @unchecked Sendable {
    private let host: String
    private let port: UInt16
    private let nwPort: NWEndpoint.Port
    private let kind: BannerKind
    private let timeout: TimeInterval
    private let queue: DispatchQueue
    private let connection: NWConnection
    private let lock = NSLock()
    private var buffer = Data()
    private var continuation: CheckedContinuation<String?, Never>?
    private var finished = false
    private let maxBytes = 12_000

    init(host: String, port: UInt16, nwPort: NWEndpoint.Port, kind: BannerKind, timeout: TimeInterval, continuation: CheckedContinuation<String?, Never>, queue: DispatchQueue) {
        self.host = host
        self.port = port
        self.nwPort = nwPort
        self.kind = kind
        self.timeout = timeout
        self.continuation = continuation
        self.queue = queue
        self.connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
    }

    func start() {
        // Keep this session alive until finish(): the closures below intentionally capture self
        // strongly (the [self] capture lists below). With [weak self] the session was released as soon as fetchBanner returned, so
        // a slow greeting could leave the continuation suspended and stall the whole scan.
        connection.stateUpdateHandler = { [self] state in
            switch state {
            case .ready:
                self.afterConnect()
            case .failed, .waiting, .cancelled:
                self.finish()
            default:
                break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + timeout) { self.finish() }
    }

    private func afterConnect() {
        switch kind {
        case .http:
            send(request())
        case .rtsp:
            send(request())
        case .line, .telnet:
            receiveNext()
        case .none:
            finish()
        }
    }

    private func request() -> Data {
        switch kind {
        case .http:
            return Data("GET / HTTP/1.1\r\nHost: \(host)\r\nUser-Agent: Peek/1.0 (iOS)\r\nAccept: text/html,application/xhtml+xml,*/*;q=0.8\r\nAccept-Language: en\r\nConnection: close\r\n\r\n".utf8)
        case .rtsp:
            return Data("OPTIONS rtsp://\(host):\(port)/ RTSP/1.0\r\nCSeq: 1\r\nUser-Agent: Peek/1.0\r\n\r\n".utf8)
        default:
            return Data()
        }
    }

    private func send(_ data: Data) {
        connection.send(content: data, completion: .contentProcessed { [self] error in
            if error != nil { self.finish() } else { self.receiveNext() }
        })
    }

    private func receiveNext() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [self] data, _, isComplete, error in
            if let data, !data.isEmpty { self.buffer.append(data) }
            let total = self.buffer.count
            if isComplete || error != nil || total >= self.maxBytes || self.looksComplete() {
                self.finish()
            } else {
                self.receiveNext()
            }
        }
        // Some text services send a greeting without waiting for the client to speak.
        queue.asyncAfter(deadline: .now() + timeout) { self.finish() }
    }

    private func looksComplete() -> Bool {
        switch kind {
        case .line:
            return buffer.contains(0x0A) || buffer.count >= 512
        case .telnet:
            return buffer.count >= 256
        case .rtsp:
            return buffer.range(of: Data("\r\n\r\n".utf8)) != nil || buffer.count >= 1024
        case .http:
            let text = String(decoding: buffer, as: UTF8.self)
            guard text.contains("\r\n\r\n") else {
                return buffer.count >= 400 && !text.uppercased().hasPrefix("HTTP/")
            }
            if let title = BannerParsers.title(fromHTML: text), !title.isEmpty { return true }
            // No title yet: wait for a little body, or stop early if there is clearly no HTML title tag.
            if buffer.count > 1800 { return true }
            if text.lowercased().contains("<head") && text.lowercased().contains("</head>") && !text.lowercased().contains("<title") { return true }
            return false
        case .none:
            return true
        }
    }

    private func finish() {
        lock.lock()
        if finished {
            lock.unlock()
            return
        }
        finished = true
        let data = buffer
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()

        connection.stateUpdateHandler = nil
        connection.cancel()
        let summary = BannerParsers.summarize(kind: kind, data: data, port: port)
        continuation?.resume(returning: summary)
    }
}
