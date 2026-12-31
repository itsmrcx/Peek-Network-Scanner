import SwiftUI
import UIKit
import UserNotifications

/// Settings and honest notes about what an iPhone lets Peek do.
struct SettingsView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var speed: SpeedTester
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var alertsOn = false
    @State private var alertsBusy = false
    @State private var alertsMessage: String?
    @State private var showResetConfirm = false
    @State private var didLoad = false

    private var store: DeviceStore { app.store }
    private var notifications: NotificationService { app.notifications }

    var body: some View {
        ZStack {
            PeekBackground()
            ScrollView {
                VStack(spacing: 14) {
                    header
                    appearanceCard
                    alertsCard
                    knownDevicesCard
                    aboutCard
                    limitsCard
                    sourcesCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
        }
        .task {
            if !didLoad {
                didLoad = true
                alertsOn = notifications.isEnabled
                await notifications.refreshStatus()
            }
        }
        .confirmationDialog("Clear known devices?", isPresented: $showResetConfirm, titleVisibility: .visible) {
            Button("Clear everything", role: .destructive) {
                app.resetKnownDevices()
                speed.resetHistory()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This forgets every label, note, favourite and confirmation, empties the current device list and deletes all saved speed tests. Your next scan becomes a fresh baseline, so nothing counts as new on that first scan.")
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            PeekEyeMark(size: 36, tint: PeekColors.ink)
            VStack(alignment: .leading, spacing: 1) {
                Text("Settings")
                    .font(.peek(21, .bold))
                    .foregroundStyle(PeekColors.ink)
                Text("Version \(appVersion) · made for iPhone")
                    .font(.peek(11.5, .medium))
                    .foregroundStyle(PeekColors.inkTertiary)
            }
            Spacer()
            Button("Done") { dismiss() }
                .buttonStyle(PeekPrimaryButtonStyle(compact: true))
        }
        .padding(.bottom, 2)
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    // MARK: Appearance

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Appearance")
            VStack(alignment: .leading, spacing: 10) {
                PeekAppearancePicker()
                Text("White keeps the soft sage-grey look with black pill buttons. Dark swaps the backdrop to deep charcoal and flips the buttons and icon tiles to paper-white. Peek remembers your choice.")
                    .font(.peek(12.5, .regular))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard()
        }
    }

    // MARK: Alerts

    private var alertsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Alerts")
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: Binding(get: { alertsOn }, set: { newValue in Task { await changeAlerts(newValue) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("New device alerts")
                            .font(.peek(15, .semibold))
                            .foregroundStyle(PeekColors.ink)
                        Text("A notification when a scan finds a device Peek hasn't seen before.")
                            .font(.peek(12.5, .regular))
                            .foregroundStyle(PeekColors.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(PeekColors.accent)
                .disabled(alertsBusy)

                HStack(spacing: 6) {
                    Image(systemName: alertsOn ? "bell.badge.fill" : "bell.slash")
                        .font(.system(size: 11, weight: .semibold))
                    Text(permissionLine)
                        .font(.peek(12, .medium))
                }
                .foregroundStyle(alertsOn ? PeekColors.accent : PeekColors.inkTertiary)

                if let alertsMessage {
                    Text(alertsMessage)
                        .font(.peek(12, .medium))
                        .foregroundStyle(PeekColors.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if notifications.authorizationStatus == .denied {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Label("Open iOS Settings", systemImage: "gearshape")
                    }
                    .buttonStyle(PeekGlassButtonStyle(tint: PeekColors.ink, compact: true))
                }

                Text("Alerts appear when a finished Wi-Fi scan spots a newcomer. iOS pauses scans in the background, so Peek can't watch your Wi-Fi while it's closed.")
                    .font(.peek(11.5, .regular))
                    .foregroundStyle(PeekColors.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard()
        }
    }

    private var permissionLine: String {
        if alertsOn { return "Notifications are allowed" }
        switch notifications.authorizationStatus {
        case .denied: return "Notifications are turned off for Peek in iOS Settings"
        case .notDetermined: return "Off. Peek asks for permission when you turn alerts on."
        default: return "Off"
        }
    }

    private func changeAlerts(_ enabled: Bool) async {
        alertsBusy = true
        alertsMessage = nil
        if enabled {
            let previous = notifications.authorizationStatus
            let result = await notifications.setEnabled(true)
            alertsOn = result
            if !result {
                alertsMessage = previous == .denied
                    ? "iOS has notifications switched off for Peek. Turn them on in Settings › Notifications › Peek, then try again."
                    : "Peek needs notification permission to alert you about new devices."
            }
        } else {
            notifications.isEnabled = false
            alertsOn = false
        }
        alertsBusy = false
    }

    // MARK: Known devices

    private var knownDevicesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Known devices")
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    StatTile(value: "\(store.knownCount)", label: "Remembered")
                    StatTile(value: "\(store.trustedCount)", label: "Confirmed", tint: PeekColors.accent)
                    StatTile(value: "\(store.favoriteCount)", label: "Favourites", tint: PeekColors.warning)
                }
                Text(store.hasBaseline
                     ? "Your first scan set the baseline. From then on, any gadget Peek hasn't met before is marked New and can raise an alert."
                     : "No baseline yet. The first scan with at least one device becomes the baseline and raises no alerts.")
                    .font(.peek(12.5, .regular))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button(role: .destructive) {
                    showResetConfirm = true
                } label: {
                    Label("Clear known devices & reset", systemImage: "trash")
                }
                .buttonStyle(PeekGlassButtonStyle(tint: PeekColors.danger, compact: true))
                .disabled(store.knownCount == 0 && !store.hasBaseline && speed.history.isEmpty)

                Text("Labels, notes, favourites, confirmations and speed-test results are saved only on this iPhone. Resetting removes all of them; deleting the app removes them too.")
                    .font(.peek(11.5, .regular))
                    .foregroundStyle(PeekColors.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard()
        }
    }

    // MARK: About

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "About Peek")
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    PeekMarkTile(size: 62)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Peek")
                            .font(.peek(22, .extrabold))
                            .foregroundStyle(PeekColors.ink)
                        Text("See who's on your Wi-Fi and what's broadcasting around you.")
                            .font(.peek(13, .medium))
                            .foregroundStyle(PeekColors.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("Peek is a local network scanner and Bluetooth Low Energy scanner in one. It finds devices, reads the names and services they share, checks common open ports for risky services and shows how crowded the air around you is. Its palette, glass-card look and the eye mark in the header come from peekmyip.com, the owner's own site; the app icon is the owner's radar artwork.")
                    .font(.peek(13, .regular))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Pill(text: "No account", color: PeekColors.accent, background: PeekColors.accentSoft, symbol: "person.crop.circle.badge.checkmark")
                    Pill(text: "No ads or tracking", color: PeekColors.accent, background: PeekColors.accentSoft, symbol: "hand.raised.fill")
                }
                Text("Results are heuristic. Peek doesn't crack passwords, change settings or touch other devices beyond short, standard network requests.")
                    .font(.peek(11.5, .regular))
                    .foregroundStyle(PeekColors.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard()
        }
    }

    // MARK: Limits

    private var limitsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "What an iPhone lets Peek see")
            VStack(alignment: .leading, spacing: 11) {
                limitRow("wifi", "Current Wi-Fi only", "iOS hides nearby networks from apps. Peek can show the SSID, BSSID and signal of the network this iPhone is joined to, and only with location permission.")
                limitRow("number", "MAC addresses are mostly hidden", "Apps can't read the ARP table on iOS. Peek shows a MAC only when a device shares it through Bonjour, and then maps it to a maker using the IEEE registry.")
                limitRow("antenna.radiowaves.left.and.right", "Bluetooth Low Energy only", "CoreBluetooth exposes BLE advertisers while the app is open. Classic Bluetooth, pairing details and background scanning aren't available.")
                limitRow("lock.shield", "Only common ports", "Peek checks a curated list of well-known TCP ports and a few UDP discovery protocols. Other ports stay invisible unless you know to look for them.")
                limitRow("eye.slash", "Silent devices stay hidden", "Gadgets with client isolation, a firewall or a sleep mode won't answer, and guest or public Wi-Fi often blocks device-to-device traffic.")
            }
            .glassCard()
        }
    }

    private func limitRow(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            KindIcon(symbol: symbol, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.peek(14, .semibold))
                    .foregroundStyle(PeekColors.ink)
                Text(detail)
                    .font(.peek(12.5, .regular))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Sources

    private var sourcesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Data sources & credits")
            VStack(alignment: .leading, spacing: 9) {
                creditRow("Inter typeface by Rasmus Andersson, SIL Open Font License.")
                creditRow("Bluetooth SIG company identifiers and service UUIDs (Assigned Numbers).")
                creditRow("IEEE MA-L (OUI) public registry for the maker lookup.")
                creditRow("Speed test: Cloudflare speed endpoints (speed.cloudflare.com).")
                creditRow("Public IP address: ipify.org.")
                creditRow("Discovery uses open protocols: ICMP ping, Bonjour/mDNS, SSDP/UPnP, NetBIOS, read-only SNMP and reverse DNS.")
            }
            .glassCard()
        }
    }

    private func creditRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(PeekColors.accent).frame(width: 5, height: 5).padding(.top, 6)
            Text(text)
                .font(.peek(12.5, .regular))
                .foregroundStyle(PeekColors.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
