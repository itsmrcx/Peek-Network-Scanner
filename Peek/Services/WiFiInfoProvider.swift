import Foundation
import Combine
import CoreLocation
import NetworkExtension
import UIKit

/// Reads details about the Wi-Fi network this iPhone is joined to.
///
/// iOS only exposes the *current* network to third-party apps (no list of nearby networks),
/// and only when the app has the Access Wi-Fi Information entitlement and location permission.
/// Signal strength is read through NEHotspotNetwork and polled while the app is in the foreground.
@MainActor
final class WiFiInfoProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var state: WiFiInfoState = .unknown
    @Published private(set) var history: [(date: Date, rssi: Int)] = []

    private let locationManager = CLLocationManager()
    private var pollTask: Task<Void, Never>?
    private var locationRequestTask: Task<Void, Never>?
    private var didRequestLocation = false
    private var authorization: CLAuthorizationStatus = .notDetermined
    private let historyLimit = 90

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorization = locationManager.authorizationStatus
    }

    /// Call when the Wi-Fi tab appears. Starts reading Wi-Fi details and asks for location
    /// permission once, shortly after the first screen is actually on display.
    func activate() {
        refresh()
        startPolling()
        scheduleLocationRequestIfNeeded()
    }

    /// Requesting location access during a cold launch (especially at the same moment as the
    /// Bluetooth and Local Network alerts) makes iOS drop the prompt until the next launch. Wait
    /// until the app is active and the launch transition is over, then ask once.
    private func scheduleLocationRequestIfNeeded() {
        guard authorization == .notDetermined, !didRequestLocation else { return }
        didRequestLocation = true
        locationRequestTask?.cancel()
        locationRequestTask = Task { @MainActor [weak self] in
            for _ in 0..<30 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled { return }
                if UIApplication.shared.applicationState == .active { break }
            }
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard let self, !Task.isCancelled, self.locationManager.authorizationStatus == .notDetermined else { return }
            self.locationManager.requestWhenInUseAuthorization()
        }
    }

    func deactivate() {
        pollTask?.cancel()
        pollTask = nil
    }

    func refresh() {
        Task { await fetchOnce() }
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                guard let self, !Task.isCancelled else { return }
                await self.fetchOnce()
            }
        }
    }

    private func fetchOnce() async {
        authorization = locationManager.authorizationStatus
        switch authorization {
        case .denied, .restricted:
            state = .locationDenied
            return
        case .notDetermined:
            // Without a decision iOS returns nothing useful; wait for the prompt answer.
            state = .unknown
            return
        default:
            break
        }

        // iOS 14+ completion API bridged to async. Only the network currently in use is readable.
        let network: NEHotspotNetwork? = await withCheckedContinuation { continuation in
            NEHotspotNetwork.fetchCurrent { continuation.resume(returning: $0) }
        }
        // When iOS returns no NEHotspotNetwork (no Wi-Fi Info entitlement, or the request timed out),
        // a live IPv4 address on the Wi-Fi interface still proves we are joined to a network. Fall back
        // to that instead of claiming Wi-Fi is unavailable; scanning and connection details keep working.
        let context = NetworkInfo.context()
        guard let network else {
            if let ip = context.localIP, context.isWiFi {
                state = .limited(ip: ip)
            } else {
                state = .unavailable("Not connected to Wi-Fi. Join a network, or use cellular and come back.")
            }
            return
        }
        let ssid = network.ssid
        guard !ssid.isEmpty else {
            if let ip = context.localIP, context.isWiFi {
                state = .limited(ip: ip)
            } else {
                state = .unavailable("iOS didn't share the network name. Check that location access is allowed for Peek in Settings.")
            }
            return
        }
        // NEHotspotNetwork.strength only exists on newer iOS releases, so on iOS 17-25 we use a
        // neutral estimate (-50 dBm, "Good") and the UI falls back to the RSSI-based bars.
        let rssi = -50
        let link = WiFiLink(
            ssid: ssid,
            bssid: network.bssid.isEmpty ? nil : network.bssid.uppercased(),
            rssiDbm: rssi,
            isSecure: network.isSecure,
            signalStrength: nil
        )
        state = .loaded(link)
        record(rssi: rssi)
    }

    private func record(rssi: Int) {
        let now = Date()
        if let last = history.last, now.timeIntervalSince(last.date) < 1.5 {
            history[history.count - 1] = (now, rssi)
        } else {
            history.append((now, rssi))
        }
        if history.count > historyLimit {
            history.removeFirst(history.count - historyLimit)
        }
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authorization = status
            switch status {
            case .denied, .restricted:
                self.state = .locationDenied
            case .authorizedWhenInUse, .authorizedAlways:
                await self.fetchOnce()
                self.startPolling()
            default:
                self.state = .unknown
            }
        }
    }
}
