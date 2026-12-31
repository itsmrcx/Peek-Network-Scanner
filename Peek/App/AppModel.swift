import Foundation
import Combine
import SwiftUI

/// App-wide state: the latest scan, the result of the security audit, and the user's device store.
@MainActor
final class AppModel: ObservableObject {
    // Latest scan
    @Published private(set) var devices: [LocalDevice] = []
    @Published private(set) var scannedAt: Date?
    @Published private(set) var isScanning = false
    @Published private(set) var progress: ScanProgress?
    @Published private(set) var context: NetworkContext = NetworkInfo.context()
    @Published private(set) var respondedHostCount = 0
    @Published private(set) var newDeviceKeys: Set<String> = []

    // UI state
    @Published var toast: String?
    @Published var showSettings = false
    @Published var showSecurityInfo = false
    /// Set by pushed detail screens so the floating tab bar can step aside while they are open.
    @Published var hidesTabBar = false

    let store: DeviceStore
    let notifications: NotificationService
    private var scanTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    /// `notifications` is optional because `NotificationService()` is main-actor isolated and cannot be
    /// evaluated as a default argument; passing `nil` creates it here, on the main actor.
    init(store: DeviceStore = DeviceStore(), notifications: NotificationService? = nil) {
        self.store = store
        self.notifications = notifications ?? NotificationService()
    }

    // MARK: Derived data

    var securityReport: SecurityReport {
        SecurityAudit.evaluate(devices: devices, annotations: store.annotations, scannedAt: scannedAt)
    }

    var onlineCount: Int { devices.count }
    var trustedCount: Int { devices.filter { store.annotation(for: $0.identityKey)?.isTrusted == true }.count }
    var newCount: Int { devices.filter { newDeviceKeys.contains($0.identityKey) }.count }
    var unknownCount: Int { devices.filter { !$0.hasFriendlyName }.count }

    var progressFraction: Double { progress?.fraction ?? 0 }

    func annotation(for device: LocalDevice) -> DeviceAnnotation? {
        store.annotation(for: device.identityKey)
    }

    func displayName(for device: LocalDevice) -> String {
        if let label = store.annotation(for: device.identityKey)?.userLabel, !label.isEmpty { return label }
        return device.resolvedName
    }

    /// True when the device answered in the latest scan and its address belongs to the Wi-Fi network
    /// this iPhone is joined to right now.
    func isOnCurrentNetwork(_ device: LocalDevice) -> Bool {
        guard device.isOnline else { return false }
        guard let subnet = NetworkInfo.scanSubnet(for: context), let address = IPv4Address(device.ip) else { return true }
        return subnet.contains(address) || device.ip == context.localIP || device.ip == context.gateway
    }

    /// Devices Peek knows from earlier scans that did not answer this time: asleep phones, gadgets
    /// on another Wi-Fi, or something switched off. Shown dimmed at the end of the Wi-Fi list.
    var offlineDevices: [LocalDevice] {
        guard scannedAt != nil else { return [] }
        let onlineKeys = Set(devices.map(\.identityKey))
        let onlineIPs = Set(devices.map(\.ip))
        let onlineMACs = Set(devices.compactMap { $0.mac?.uppercased() })
        let currentKey = context.networkKey
        let subnet = NetworkInfo.scanSubnet(for: context)
        let offline: [LocalDevice] = store.knownDevices.compactMap { annotation in
            guard !annotation.key.isEmpty, !annotation.ip.isEmpty else { return nil }
            // Only devices from the Wi-Fi Peek is joined to right now. Gadgets from other networks
            // must not inflate this list; that was why a 9-device network could look like 40+.
            if let lastNetwork = annotation.lastNetwork {
                guard let currentKey, lastNetwork == currentKey else { return nil }
            } else if let subnet, let address = IPv4Address(annotation.ip) {
                // Saves from older builds have no network fingerprint: accept the current subnet.
                guard subnet.contains(address) else { return nil }
            } else {
                return nil
            }
            if onlineKeys.contains(annotation.key) { return nil }
            if onlineIPs.contains(annotation.ip) { return nil }
            if let mac = annotation.mac?.uppercased(), onlineMACs.contains(mac) { return nil }
            return LocalDevice(knownFrom: annotation)
        }
        return offline.sorted { lhs, rhs in
            if lhs.lastSeen != rhs.lastSeen { return lhs.lastSeen > rhs.lastSeen }
            return (IPv4Address(lhs.ip)?.raw ?? 0) < (IPv4Address(rhs.ip)?.raw ?? 0)
        }
    }

    // MARK: Scanning

    /// Runs a full scan. Safe to call while another scan is running: the second call is ignored.
    func startScan() {
        guard !isScanning else { return }
        isScanning = true
        newDeviceKeys = []
        progress = ScanProgress(fraction: 0.01, phase: "Starting scan", detail: nil)
        if store.hasBaseline, !notifications.isEnabled || !notifications.isAuthorized {
            // A finished scan can now raise alerts for newcomers; make sure status is fresh.
            Task { await notifications.refreshStatus() }
        }
        scanTask = Task { [weak self] in
            await self?.runScan()
        }
    }

    func cancelScan() {
        scanTask?.cancel()
    }

    private func runScan() async {
        var configuration = ScanConfiguration()
        // Show this iPhone by the name the owner gave it, not "Unknown device" or "This iPhone".
        configuration.selfName = NetworkInfo.selfDeviceName
        let summary = await ScanCoordinator.scan(configuration: configuration) { [weak self] update in
            Task { @MainActor in
                guard let self, self.isScanning else { return }
                self.progress = update
            }
        }

        if Task.isCancelled {
            isScanning = false
            progress = nil
            return
        }

        context = summary.context
        respondedHostCount = summary.probedHostCount
        devices = summary.devices
        scannedAt = Date()
        let merge = store.apply(devices: summary.devices, networkKey: summary.context.networkKey)
        newDeviceKeys = Set(merge.newDevices.map(\.identityKey))
        if !merge.newDevices.isEmpty {
            notifications.notifyNewDevices(merge.newDevices)
            let names = merge.newDevices.prefix(2).map { displayName(for: $0) }.joined(separator: ", ")
            showToast("\(merge.newDevices.count) new device\(merge.newDevices.count == 1 ? "" : "s"): \(names)")
        }
        if let error = summary.errorMessage {
            lastScanMessage = error
        } else if summary.devices.isEmpty {
            lastScanMessage = summary.probedHostCount == 0
                ? "Nothing answered on this network. Make sure Local Network access is allowed for Peek in Settings, and that you're on Wi-Fi rather than a guest or isolated network."
                : "No devices found on this network."
        } else {
            lastScanMessage = nil
        }
        isScanning = false
        progress = nil
    }

    @Published private(set) var lastScanMessage: String?

    // MARK: User actions

    func rename(_ device: LocalDevice, to name: String?) {
        store.rename(device.identityKey, to: name)
        showToast((name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) ? "Name reset" : "Device renamed")
    }

    func toggleTrust(_ device: LocalDevice) {
        let current = store.annotation(for: device.identityKey)?.isTrusted ?? false
        store.setTrusted(device.identityKey, !current)
        showToast(current ? "\(displayName(for: device)) is no longer confirmed" : "Marked \(displayName(for: device)) as known")
    }

    func toggleFavorite(_ device: LocalDevice) {
        let current = store.annotation(for: device.identityKey)?.isFavorite ?? false
        store.setFavorite(device.identityKey, !current)
    }

    func setNotes(_ device: LocalDevice, notes: String) {
        store.setNotes(device.identityKey, notes)
    }

    func forget(_ device: LocalDevice) {
        store.forget(device.identityKey)
        newDeviceKeys.remove(device.identityKey)
        showToast("Removed \(displayName(for: device)) from known devices")
    }

    func resetKnownDevices() {
        store.resetAll()
        newDeviceKeys = []
        devices = []
        scannedAt = nil
        lastScanMessage = nil
        showToast("Known devices cleared. The next scan starts a fresh baseline.")
    }

    func showToast(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    /// Refreshes the network context when the app returns to the foreground.
    func refreshContext() {
        let fresh = NetworkInfo.context()
        if fresh != context {
            context = fresh
        }
    }
}

/// Tabs of the main window, in the order they appear in the bottom bar.
/// Settings is a separate gear button beside them, not a tab.
enum PeekTab: String, CaseIterable, Identifiable {
    case wifi, bluetooth, security

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .bluetooth: return "Bluetooth"
        case .security: return "Security"
        }
    }

    var symbol: String {
        switch self {
        case .wifi: return "wifi"
        case .bluetooth: return "dot.radiowaves.left.and.right"
        case .security: return "checkmark.shield"
        }
    }
}
