import Foundation
import Combine

struct SpeedTestResult: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var date: Date
    var downloadMbps: Double
    var uploadMbps: Double
    var latencyMs: Double
    var server: String = "Cloudflare"
}

enum SpeedTestPhase: Equatable {
    case idle
    case latency
    case download(progress: Double)
    case upload(progress: Double)
    case finished
    case failed(String)

    var title: String {
        switch self {
        case .idle: return "Ready to test"
        case .latency: return "Measuring latency"
        case .download: return "Measuring download"
        case .upload: return "Measuring upload"
        case .finished: return "Test complete"
        case .failed: return "Test failed"
        }
    }

    var isRunning: Bool {
        switch self {
        case .latency, .download, .upload: return true
        default: return false
        }
    }
}

/// A small, transparent speed test using Cloudflare's public speed endpoints.
/// Nothing is installed or signed up for; the phone simply moves data to and from the nearest Cloudflare point of presence.
@MainActor
final class SpeedTester: ObservableObject {
    @Published private(set) var phase: SpeedTestPhase = .idle
    @Published private(set) var downloadMbps: Double?
    @Published private(set) var uploadMbps: Double?
    @Published private(set) var latencyMs: Double?
    @Published private(set) var liveMbps: Double?
    @Published private(set) var history: [SpeedTestResult] = []

    private let historyKey = "peek.speed.history"
    private let defaults = UserDefaults.standard
    private var runTask: Task<Void, Never>?
    private let downloadBytes = 40_000_000
    private let uploadBytes = 8_000_000
    private let maxDownloadSeconds: TimeInterval = 10
    private let maxUploadSeconds: TimeInterval = 10

    var isRunning: Bool { phase.isRunning }

    init() {
        if let data = defaults.data(forKey: historyKey), let saved = try? JSONDecoder().decode([SpeedTestResult].self, from: data) {
            history = saved
        }
    }

    func cancel() {
        runTask?.cancel()
        runTask = nil
        if phase.isRunning { phase = .idle }
        liveMbps = nil
    }

    /// Stops any test in progress and deletes every saved result, including from UserDefaults.
    func resetHistory() {
        cancel()
        history = []
        downloadMbps = nil
        uploadMbps = nil
        latencyMs = nil
        liveMbps = nil
        phase = .idle
        defaults.removeObject(forKey: historyKey)
    }

    func start() {
        guard !isRunning else { return }
        downloadMbps = nil
        uploadMbps = nil
        latencyMs = nil
        liveMbps = nil
        runTask = Task { [weak self] in
            guard let self else { return }
            await self.run()
        }
    }

    private func run() async {
        phase = .latency
        let latency = await measureLatency()
        guard !Task.isCancelled else { return }
        guard let latency else {
            phase = .failed("Couldn't reach the speed test server. Check your internet connection and try again.")
            return
        }
        latencyMs = latency

        phase = .download(progress: 0)
        let download = await measureDownload { [weak self] fraction, mbps in
            Task { @MainActor in
                self?.phase = .download(progress: fraction)
                self?.liveMbps = mbps
            }
        }
        guard !Task.isCancelled else { return }
        guard let download, download > 0 else {
            phase = .failed("The download test didn't complete. Try again when the connection is less busy.")
            return
        }
        downloadMbps = download

        phase = .upload(progress: 0)
        liveMbps = nil
        let upload = await measureUpload { [weak self] fraction, mbps in
            Task { @MainActor in
                self?.phase = .upload(progress: fraction)
                self?.liveMbps = mbps
            }
        }
        guard !Task.isCancelled else { return }
        let uploadValue = upload ?? 0
        uploadMbps = uploadValue
        liveMbps = nil

        let result = SpeedTestResult(date: Date(), downloadMbps: download, uploadMbps: uploadValue, latencyMs: latency)
        history.insert(result, at: 0)
        if history.count > 12 { history.removeLast(history.count - 12) }
        if let data = try? JSONEncoder().encode(history) { defaults.set(data, forKey: historyKey) }
        phase = .finished
    }

    // MARK: Individual phases

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = max(maxDownloadSeconds, maxUploadSeconds) + 11
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }

    private func measureLatency() async -> Double? {
        let session = makeSession()
        defer { session.finishTasksAndInvalidate() }
        var samples: [Double] = []
        for attempt in 0..<5 {
            guard !Task.isCancelled else { break }
            guard let url = URL(string: "https://speed.cloudflare.com/__down?bytes=0&r=\(UUID().uuidString)") else { break }
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
            let start = DispatchTime.now().uptimeNanoseconds
            do {
                let (_, response) = try await session.data(for: request)
                let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
                if let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode) {
                    // Drop the first sample: it includes DNS and TLS setup.
                    if attempt > 0 { samples.append(elapsed) }
                }
            } catch {
                if attempt == 0 { return nil }
            }
        }
        guard !samples.isEmpty else { return nil }
        samples.sort()
        return samples[samples.count / 2]
    }

    private func measureDownload(progress: @escaping @MainActor @Sendable (Double, Double?) -> Void) async -> Double? {
        guard let url = URL(string: "https://speed.cloudflare.com/__down?bytes=\(downloadBytes)&r=\(UUID().uuidString)") else { return nil }
        let session = makeSession()
        defer { session.finishTasksAndInvalidate() }
        let delegate = TransferDelegate()
        let start = DispatchTime.now().uptimeNanoseconds
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        delegate.onProgress = { [weak self] bytes, _ in
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
            guard elapsed > 0.25 else { return }
            let mbps = Double(bytes) * 8 / elapsed / 1_000_000
            let fraction = min(1, elapsed / (self?.maxDownloadSeconds ?? 10))
            Task { @MainActor in progress(fraction, mbps) }
            if elapsed > (self?.maxDownloadSeconds ?? 10) { delegate.cancel() }
        }
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        let task = session.dataTask(with: request)
        task.delegate = delegate
        task.resume()
        let outcome = await delegate.wait()
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
        guard let outcome, outcome.statusCode == 200, elapsed > 0.05 else { return nil }
        // Use the time actually spent receiving, minus a short setup allowance, for a fair number.
        let measuredSeconds = max(0.05, elapsed - 0.15)
        return Double(outcome.bytes) * 8 / measuredSeconds / 1_000_000
    }

    private func measureUpload(progress: @escaping @MainActor @Sendable (Double, Double?) -> Void) async -> Double? {
        guard let url = URL(string: "https://speed.cloudflare.com/__up?r=\(UUID().uuidString)") else { return nil }
        let session = makeSession()
        defer { session.finishTasksAndInvalidate() }
        let payload = Data(count: uploadBytes)
        let delegate = TransferDelegate()
        let start = DispatchTime.now().uptimeNanoseconds
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = payload
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        delegate.onProgress = { [weak self] bytes, _ in
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
            guard elapsed > 0.25 else { return }
            let mbps = Double(bytes) * 8 / elapsed / 1_000_000
            let fraction = min(1, elapsed / (self?.maxUploadSeconds ?? 10))
            Task { @MainActor in progress(fraction, mbps) }
            if elapsed > (self?.maxUploadSeconds ?? 10) { delegate.cancel() }
        }
        let task = session.uploadTask(with: request, from: payload)
        task.delegate = delegate
        task.resume()
        let outcome = await delegate.wait()
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
        guard let outcome, (200..<300).contains(outcome.statusCode), outcome.bytes > 0, elapsed > 0.05 else { return nil }
        return Double(outcome.bytes) * 8 / elapsed / 1_000_000
    }
}

/// Bridges URLSession delegate callbacks (bytes moved, completion) into one awaitable result.
private final class TransferDelegate: NSObject, URLSessionDataDelegate, URLSessionTaskDelegate, @unchecked Sendable {
    struct Outcome {
        var bytes: Int64
        var statusCode: Int
    }

    var onProgress: (@Sendable (Int64, Int64) -> Void)?

    private let lock = NSLock()
    private var continuation: CheckedContinuation<Outcome?, Never>?
    private var bufferedResult: Outcome??
    private var bytes: Int64 = 0
    private var statusCode: Int = 0
    private var completed = false

    func wait() async -> Outcome? {
        await withCheckedContinuation { continuation in
            lock.lock()
            if let buffered = bufferedResult {
                lock.unlock()
                continuation.resume(returning: buffered)
            } else {
                self.continuation = continuation
                lock.unlock()
            }
        }
    }

    func cancel() {
        lock.lock()
        let alreadyDone = completed
        lock.unlock()
        if !alreadyDone { finish(nil) }
    }

    private func finish(_ outcome: Outcome?) {
        lock.lock()
        if completed {
            lock.unlock()
            return
        }
        completed = true
        let continuation = self.continuation
        self.continuation = nil
        if continuation == nil { bufferedResult = outcome }
        lock.unlock()
        continuation?.resume(returning: outcome)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let http = response as? HTTPURLResponse {
            lock.lock(); statusCode = http.statusCode; lock.unlock()
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock(); bytes += Int64(data.count); lock.unlock()
        onProgress?(bytes, 0)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        lock.lock(); bytes = totalBytesSent; let code = statusCode; lock.unlock()
        _ = code
        onProgress?(totalBytesSent, totalBytesExpectedToSend)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let status = task.response as? HTTPURLResponse
        lock.lock()
        let moved = bytes
        let code = status?.statusCode ?? statusCode
        lock.unlock()
        if error != nil {
            // A cancelled transfer still has usable byte counts when the caller stopped it on purpose.
            if (error as NSError?)?.code == NSURLErrorCancelled, moved > 0 {
                finish(Outcome(bytes: moved, statusCode: code == 0 ? 200 : code))
            } else {
                finish(nil)
            }
        } else {
            finish(Outcome(bytes: moved, statusCode: code))
        }
    }
}
