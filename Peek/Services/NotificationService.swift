import Foundation
import UserNotifications

/// Local notifications for new devices. Permission is only requested when the user turns alerts on.
@MainActor
final class NotificationService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var isAuthorized = false
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    private let center = UNUserNotificationCenter.current()
    private let enabledKey = "peek.alerts.enabled"

    var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            objectWillChange.send()
        }
    }

    override init() {
        super.init()
        center.delegate = self
    }

    func refreshStatus() async {
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
        isAuthorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    /// Turns alerts on or off. Returns the resulting on-state (false if permission was refused).
    @discardableResult
    func setEnabled(_ enabled: Bool) async -> Bool {
        if !enabled {
            isEnabled = false
            return false
        }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refreshStatus()
        isEnabled = granted
        return granted
    }

    func notifyNewDevices(_ devices: [LocalDevice]) {
        guard isEnabled, isAuthorized, !devices.isEmpty else { return }
        let names = devices.prefix(3).map(\.resolvedName)
        let title: String
        let body: String
        if devices.count == 1 {
            title = "New device on your network"
            body = "\(names[0]) just joined. Open Peek to see what it is."
        } else {
            title = "\(devices.count) new devices on your network"
            body = "\(names.joined(separator: ", "))\(devices.count > 3 ? " and others" : "") just joined. Open Peek to check them."
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: "peek.new.\(UUID().uuidString)", content: content, trigger: nil)
        center.add(request)
    }

    // Show banners even while Peek is open, so a new device is noticed during a scan.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
