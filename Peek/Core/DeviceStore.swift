import Foundation
import Combine

/// Remembers devices Peek has seen, together with the user's labels, trust choices and notes.
/// Everything is stored in a single small JSON file on the device; nothing leaves the phone.
final class DeviceStore: ObservableObject {
    @Published private(set) var annotations: [String: DeviceAnnotation] = [:]
    @Published private(set) var hasBaseline: Bool = false

    private let fileURL: URL
    private let queue = DispatchQueue(label: "peek.device-store", qos: .utility)

    private struct Payload: Codable {
        var version: Int = 1
        var hasBaseline: Bool
        var annotations: [String: DeviceAnnotation]
    }

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        load()
    }

    static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Peek", isDirectory: true).appendingPathComponent("devices.json")
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        if let payload = try? decoder.decode(Payload.self, from: data) {
            annotations = payload.annotations
            hasBaseline = payload.hasBaseline
        }
    }

    private func save() {
        let payload = Payload(hasBaseline: hasBaseline, annotations: annotations)
        let url = fileURL
        queue.async {
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                let data = try encoder.encode(payload)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
            } catch {
                // Persistence is best-effort; the in-memory state stays usable for this session.
            }
        }
    }

    /// Blocks until pending writes are on disk. Used by tests.
    func flushForTesting() {
        queue.sync {}
    }

    // MARK: Scan merge

    /// Merges one finished scan. The very first successful scan becomes the baseline and raises no alerts.
    @discardableResult
    func apply(devices: [LocalDevice], networkKey: String? = nil) -> ScanMergeResult {
        guard !devices.isEmpty else { return ScanMergeResult(newDevices: [], annotations: annotations) }
        let now = Date()
        let wasBaseline = hasBaseline
        var newDevices: [LocalDevice] = []

        for device in devices {
            var matchedKey: String?

            if annotations[device.identityKey] != nil {
                matchedKey = device.identityKey
            } else if device.mac != nil, let candidate = annotations.first(where: { $0.value.ip == device.ip && $0.value.mac == nil }) {
                // A device first known only by IP now told us its MAC: keep its history under the new key.
                annotations.removeValue(forKey: candidate.key)
                var migrated = candidate.value
                migrated.key = device.identityKey
                migrated.mac = device.mac
                annotations[migrated.key] = migrated
                matchedKey = migrated.key
            }

            if let key = matchedKey, var annotation = annotations[key] {
                annotation.ip = device.ip
                annotation.mac = device.mac ?? annotation.mac
                annotation.lastKnownName = device.hasFriendlyName ? device.resolvedName : annotation.lastKnownName
                annotation.kind = device.kind
                annotation.vendor = device.makerLine ?? annotation.vendor
                annotation.model = device.modelLine ?? annotation.model
                annotation.lastSeen = now
                annotation.timesSeen += 1
                annotation.lastOpenPorts = device.openPorts
                if let networkKey { annotation.lastNetwork = networkKey }
                annotations[key] = annotation
            } else {
                let annotation = DeviceAnnotation(
                    key: device.identityKey,
                    userLabel: nil,
                    isTrusted: false,
                    isFavorite: false,
                    notes: "",
                    ip: device.ip,
                    mac: device.mac,
                    lastKnownName: device.hasFriendlyName ? device.resolvedName : nil,
                    kind: device.kind,
                    vendor: device.makerLine,
                    model: device.modelLine,
                    firstSeen: now,
                    lastSeen: now,
                    timesSeen: 1,
                    lastOpenPorts: device.openPorts,
                    lastNetwork: networkKey
                )
                annotations[annotation.key] = annotation
                if wasBaseline { newDevices.append(device) }
            }
        }

        if !wasBaseline { hasBaseline = true }
        save()
        return ScanMergeResult(newDevices: newDevices, annotations: annotations)
    }

    // MARK: Annotation edits

    func annotation(for key: String) -> DeviceAnnotation? { annotations[key] }

    func rename(_ key: String, to label: String?) {
        guard var annotation = annotations[key] else { return }
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        annotation.userLabel = trimmed.isEmpty ? nil : String(trimmed.prefix(40))
        annotations[key] = annotation
        save()
    }

    func setTrusted(_ key: String, _ trusted: Bool) {
        guard var annotation = annotations[key], annotation.isTrusted != trusted else { return }
        annotation.isTrusted = trusted
        annotations[key] = annotation
        save()
    }

    func setFavorite(_ key: String, _ favorite: Bool) {
        guard var annotation = annotations[key], annotation.isFavorite != favorite else { return }
        annotation.isFavorite = favorite
        annotations[key] = annotation
        save()
    }

    func setNotes(_ key: String, _ notes: String) {
        guard var annotation = annotations[key] else { return }
        let trimmed = String(notes.prefix(500))
        guard annotation.notes != trimmed else { return }
        annotation.notes = trimmed
        annotations[key] = annotation
        save()
    }

    func forget(_ key: String) {
        annotations.removeValue(forKey: key)
        save()
    }

    /// Clears the trusted list and learned history, so the next scan becomes a fresh baseline.
    func resetAll() {
        annotations.removeAll()
        hasBaseline = false
        save()
    }

    // MARK: Counts

    var knownCount: Int { annotations.count }
    var trustedCount: Int { annotations.values.filter(\.isTrusted).count }
    var unconfirmedCount: Int { annotations.values.filter { !$0.isTrusted }.count }
    var favoriteCount: Int { annotations.values.filter(\.isFavorite).count }

    var knownDevices: [DeviceAnnotation] {
        annotations.values.sorted { $0.lastSeen > $1.lastSeen }
    }
}
