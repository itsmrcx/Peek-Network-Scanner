import SwiftUI
import Charts
import UIKit

/// The Wi-Fi tab: the network this iPhone is joined to, everyone on it, connection details and a speed test.
struct WiFiView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: DeviceStore
    @EnvironmentObject private var wifi: WiFiInfoProvider
    @EnvironmentObject private var speed: SpeedTester

    @State private var searchText = ""
    @State private var filter: DeviceFilter = .all
    @State private var publicIP: String?
    @State private var publicIPFailed = false

    private enum DeviceFilter: String, CaseIterable, Identifiable {
        case all, new, confirmed, unconfirmed, favorites

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "All"
            case .new: return "New"
            case .confirmed: return "Confirmed"
            case .unconfirmed: return "To check"
            case .favorites: return "Favourites"
            }
        }
    }

    /// One row in the Wi-Fi list. Devices that answered on this Wi-Fi right now come first and stay
    /// bright; saved devices that didn't answer this time are shown dimmed at the end.
    private struct ListedDevice: Identifiable {
        let device: LocalDevice
        let isOnThisWiFi: Bool
        var id: String { device.identityKey }
    }

    /// Devices that answered in the latest scan on this Wi-Fi. This is the main list and the number
    /// shown in the header, so it matches what WiFiMan/Fing see on the same network.
    private var listedDevices: [ListedDevice] {
        app.devices
            .map { ListedDevice(device: $0, isOnThisWiFi: app.isOnCurrentNetwork($0)) }
            .filter(matchesListQuery)
    }

    /// Saved devices from this Wi-Fi that did not answer the latest scan. Kept apart from the main
    /// list and never counted there; shown dimmed in their own section.
    private var offlineListedDevices: [ListedDevice] {
        app.offlineDevices
            .map { ListedDevice(device: $0, isOnThisWiFi: false) }
            .filter(matchesListQuery)
    }

    private func matchesListQuery(_ item: ListedDevice) -> Bool {
        let device = item.device
        let annotation = store.annotation(for: device.identityKey)
        switch filter {
        case .all: break
        case .new: if !app.newDeviceKeys.contains(device.identityKey) { return false }
        case .confirmed: if annotation?.isTrusted != true { return false }
        case .unconfirmed: if annotation?.isTrusted == true { return false }
        case .favorites: if annotation?.isFavorite != true { return false }
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return true }
        let haystack = [
            app.displayName(for: device),
            device.ip,
            device.mac ?? "",
            device.makerLine ?? "",
            device.modelLine ?? "",
            device.hostname ?? "",
            device.netbiosName ?? "",
            device.bonjourName ?? "",
            device.webTitle ?? "",
            device.kind.title
        ].joined(separator: " ").lowercased()
        return haystack.contains(query)
    }

    private var onlineListedCount: Int { listedDevices.count }
    private var offlineListedCount: Int { offlineListedDevices.count }

    private var listSummary: String {
        "\(onlineListedCount) on this Wi-Fi"
    }

    private func count(for filter: DeviceFilter) -> Int {
        switch filter {
        case .all: return listedDevices.count
        case .new: return app.newCount
        case .confirmed: return listedDevices.filter { store.annotation(for: $0.device.identityKey)?.isTrusted == true }.count
        case .unconfirmed: return listedDevices.count - listedDevices.filter { store.annotation(for: $0.device.identityKey)?.isTrusted == true }.count
        case .favorites: return listedDevices.filter { store.annotation(for: $0.device.identityKey)?.isFavorite == true }.count
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    PeekHeader(title: "Wi-Fi", subtitle: headerSubtitle) {
                        PeekThemeToggle()
                    }

                    wifiCard
                    scanCard

                    if !app.devices.isEmpty {
                        SectionTitle(text: "On this Wi-Fi", trailing: listSummary)
                        HStack(spacing: 8) {
                            StatTile(value: "\(app.onlineCount)", label: "Online")
                            StatTile(value: "\(app.trustedCount)", label: "Confirmed", tint: PeekColors.accent)
                            StatTile(value: "\(app.newCount)", label: "New", tint: app.newCount > 0 ? PeekColors.info : PeekColors.ink)
                        }
                        searchField
                        filterBar
                        if listedDevices.isEmpty {
                            EmptyStateView(
                                symbol: "magnifyingglass",
                                title: "No matching devices",
                                message: filter == .all ? "Try a different name, IP address or maker." : "No device fits this filter right now."
                            )
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(listedDevices) { item in
                                    NavigationLink(value: item.device) {
                                        DeviceRow(device: item.device, isOnThisWiFi: item.isOnThisWiFi)
                                    }
                                    .buttonStyle(PeekPressableStyle())
                                }
                            }
                        }
                        if !offlineListedDevices.isEmpty {
                            // Saved history stays visible, in a quieter shade, but outside the count
                            // above so the main number reflects only devices that are here now.
                            SectionTitle(text: "Not answering now", trailing: "\(offlineListedCount) saved from before")
                            Text("Remembered from earlier scans of this Wi-Fi. They did not answer this time, so they are not counted above.")
                                .font(.peek(11.5, .regular))
                                .foregroundStyle(PeekColors.inkTertiary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                            LazyVStack(spacing: 10) {
                                ForEach(offlineListedDevices) { item in
                                    NavigationLink(value: item.device) {
                                        DeviceRow(device: item.device, isOnThisWiFi: false)
                                    }
                                    .buttonStyle(PeekPressableStyle())
                                }
                            }
                        }
                        Text(footnote)
                            .font(.peek(11.5, .regular))
                            .foregroundStyle(PeekColors.inkTertiary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .padding(.top, 2)
                    }

                    connectionCard
                    speedCard
                    if !speed.history.isEmpty { speedHistoryCard }

                    Text("Peek pings every address in your subnet and listens for TCP, Bonjour, SSDP/UPnP, NetBIOS, SNMP and DNS answers. It never changes your router, and iOS hides hardware addresses for most gadgets.")
                        .font(.peek(11.5, .regular))
                        .foregroundStyle(PeekColors.inkTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 112)
            }
            .scrollDismissesKeyboard(.immediately)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: LocalDevice.self) { device in
                DeviceDetailView(device: device)
            }
        }
        .task {
            wifi.activate()
            // No automatic scan on first open: starting hundreds of probes made the first screen
            // stutter and go black. The user taps Scan when they want the list refreshed.
            if publicIP == nil && !publicIPFailed {
                await loadPublicIP()
            }
        }
        .onDisappear {
            // The Wi-Fi poller is cheap; keep it only while this screen is visible.
            wifi.deactivate()
        }
    }

    private var headerSubtitle: String {
        if app.isScanning { return app.progress?.phase ?? "Scanning" }
        if case let .loaded(link) = wifi.state { return link.ssid }
        if case let .limited(ip) = wifi.state { return "Connected · \(ip)" }
        if let ip = app.context.localIP { return "Connected · \(ip)" }
        return "Not connected to Wi-Fi"
    }

    private var footnote: String {
        "Bright rows answered on this Wi-Fi just now. Dimmed rows are devices Peek saved earlier that didn't answer this time: they may be asleep, switched off or on another Wi-Fi. Phones in deep sleep and networks with client isolation can stay quiet; iOS also hides hardware addresses for most of them."
    }

    private func loadPublicIP() async {
        if let ip = await PublicIP.fetch() {
            publicIP = ip
            publicIPFailed = false
        } else {
            publicIPFailed = true
        }
    }

    // MARK: Wi-Fi card

    private var wifiCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch wifi.state {
            case .unknown:
                HStack(spacing: 12) {
                    ProgressView().tint(PeekColors.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Reading Wi-Fi details")
                            .font(.peek(15.5, .bold))
                            .foregroundStyle(PeekColors.ink)
                        Text("Allow location access when iOS asks. Peek needs it only to show the network name and signal.")
                            .font(.peek(12.5, .medium))
                            .foregroundStyle(PeekColors.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            case .loaded(let link):
                HStack(alignment: .top, spacing: 12) {
                    KindIcon(symbol: "wifi", size: 46)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(link.ssid)
                            .font(.peek(20, .extrabold))
                            .foregroundStyle(PeekColors.ink)
                            .lineLimit(2)
                        HStack(spacing: 6) {
                            if let secure = link.isSecure {
                                Pill(text: secure ? "Password protected" : "Open network", color: secure ? PeekColors.accent : PeekColors.warning, background: secure ? PeekColors.accentSoft : PeekColors.warningSoft, symbol: secure ? "lock.fill" : "lock.open.fill")
                            }
                            if let strength = link.signalStrength {
                                Pill(text: WiFiQuality.label(strength: strength, rssi: link.rssiDbm), color: PeekColors.inkSecondary, background: PeekColors.neutralSoft)
                            }
                        }
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 4) {
                        SignalBars(bars: WiFiQuality.bars(strength: link.signalStrength, rssi: link.rssiDbm), height: 20)
                        Text(Formatters.rssi(link.rssiDbm))
                            .font(.peek(12, .semibold))
                            .foregroundStyle(PeekColors.inkSecondary)
                    }
                }

                if wifi.history.count >= 2 {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Signal over the last few minutes")
                            .font(.peek(11.5, .semibold))
                            .foregroundStyle(PeekColors.inkTertiary)
                        RSSIChart(samples: wifi.history.map { (date: $0.date, rssi: $0.rssi) })
                            .frame(height: 92)
                    }
                    .padding(.top, 2)
                }

                VStack(spacing: 0) {
                    InfoRow(label: "BSSID (router)", value: link.bssid ?? "Not shared by iOS", mono: true, valueColor: link.bssid == nil ? PeekColors.inkTertiary : PeekColors.ink)
                    ThinDivider()
                    InfoRow(label: "Signal", value: "\(Formatters.rssi(link.rssiDbm)) · \(wifi.history.isEmpty ? "measured now" : "\(wifi.history.count) samples")")
                }
                Text("iOS only shows the Wi-Fi network you're connected to, not other networks nearby. RSSI is estimated from the signal strength iOS reports.")
                    .font(.peek(11.5, .regular))
                    .foregroundStyle(PeekColors.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            case .limited(let ip):
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 12) {
                        KindIcon(symbol: "wifi", size: 46)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Connected to Wi-Fi")
                                .font(.peek(17, .extrabold))
                                .foregroundStyle(PeekColors.ink)
                            Pill(text: "IP \(ip) · name hidden", color: PeekColors.inkSecondary, background: PeekColors.neutralSoft)
                        }
                    }
                    Text("You're online on Wi-Fi, and Peek can scan this network. iOS didn't share the network name, router address or signal with this build, so those details stay blank. Your local IP and subnet come straight from the iPhone, so discovery below works normally.")
                        .font(.peek(12.5, .medium))
                        .foregroundStyle(PeekColors.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            case .locationDenied:
                permissionBlock(
                    symbol: "location.slash.fill",
                    title: "Location access is off",
                    message: "iOS only reveals the Wi-Fi name, BSSID and signal to apps with location permission. Peek never stores your location, and scanning still works from your IP address alone.",
                    showSettings: true
                )
            case .restricted:
                permissionBlock(symbol: "lock.fill", title: "Wi-Fi details are restricted", message: "This device doesn't allow apps to read Wi-Fi details (for example because of a device management profile).", showSettings: false)
            case .unavailable(let message):
                permissionBlock(symbol: "wifi.slash", title: "Wi-Fi details unavailable", message: message, showSettings: false)
            }
        }
        .glassCard()
    }

    private func permissionBlock(symbol: String, title: String, message: String, showSettings: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                KindIcon(symbol: symbol, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.peek(15.5, .bold))
                        .foregroundStyle(PeekColors.ink)
                    Text(message)
                        .font(.peek(12.5, .medium))
                        .foregroundStyle(PeekColors.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if showSettings {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("Open Settings", systemImage: "gearshape")
                }
                .buttonStyle(PeekPrimaryButtonStyle(compact: true))
            }
        }
    }

    // MARK: Connection card

    private var connectionCard: some View {
        let context = app.context
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "This connection")
            VStack(spacing: 0) {
                InfoRow(label: "Local IP", value: context.localIP ?? "Not connected", mono: true)
                ThinDivider()
                InfoRow(label: "Subnet", value: context.cidr ?? "Not available", mono: true)
                ThinDivider()
                InfoRow(label: "Netmask", value: context.netmask ?? "Not available", mono: true)
                ThinDivider()
                InfoRow(label: "Gateway", value: context.gateway ?? "Not found", mono: true, valueColor: context.gateway == nil ? PeekColors.inkTertiary : PeekColors.ink)
                ThinDivider()
                InfoRow(label: "DNS servers", value: context.dnsServers.isEmpty ? "Not available" : context.dnsServers.joined(separator: ", "), mono: true)
                ThinDivider()
                InfoRow(label: "Interface", value: context.interfaceName.map { "\($0)\(context.isWiFi ? " (Wi-Fi)" : "")" } ?? "Not connected")
                ThinDivider()
                InfoRow(label: "This iPhone", value: NetworkInfo.selfDeviceName)
                ThinDivider()
                publicIPRow
            }
            .glassCard()
        }
    }

    private var publicIPRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("Public IP")
                .font(.peek(13.5, .semibold))
                .foregroundStyle(PeekColors.inkSecondary)
                .frame(width: 108, alignment: .leading)
            if let publicIP {
                Text(publicIP)
                    .font(.system(size: 13.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(PeekColors.ink)
                    .textSelection(.enabled)
                Spacer(minLength: 4)
                Button {
                    Task {
                        publicIPFailed = false
                        await loadPublicIP()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .bold)).foregroundStyle(PeekColors.accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Refresh public IP")
            } else if publicIPFailed {
                Text("Couldn't check right now")
                    .font(.peek(14, .medium))
                    .foregroundStyle(PeekColors.inkTertiary)
                Spacer(minLength: 4)
                Button("Retry") {
                    Task {
                        publicIPFailed = false
                        await loadPublicIP()
                    }
                }
                .font(.peek(13, .semibold))
                .foregroundStyle(PeekColors.accent)
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Checking…").font(.peek(14, .medium)).foregroundStyle(PeekColors.inkTertiary)
                }
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: Scan card

    private var scanCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    if app.isScanning {
                        ScanRadarView(progress: app.progressFraction)
                    } else {
                        KindIcon(symbol: app.devices.isEmpty ? "wifi" : "checkmark.seal.fill", size: 46)
                    }
                }
                .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 2) {
                    Text(scanTitle)
                        .font(.peek(15.5, .bold))
                        .foregroundStyle(PeekColors.ink)
                    Text(scanSubtitle)
                        .font(.peek(12.5, .medium))
                        .foregroundStyle(PeekColors.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                if app.isScanning {
                    Button("Stop") { app.cancelScan() }
                        .buttonStyle(PeekGlassButtonStyle(tint: PeekColors.ink, compact: true))
                } else {
                    Button {
                        app.startScan()
                    } label: {
                        Label(app.scannedAt == nil ? "Scan" : "Scan again", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(PeekPrimaryButtonStyle(compact: true))
                    .accessibilityIdentifier("scanButton")
                }
            }

            if app.isScanning {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(PeekColors.ink.opacity(0.08))
                        Capsule()
                            .fill(LinearGradient(colors: [PeekColors.accentBright, PeekColors.accent], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(12, proxy.size.width * app.progressFraction))
                            .animation(.easeInOut(duration: 0.35), value: app.progressFraction)
                    }
                }
                .frame(height: 7)
                if let detail = app.progress?.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.peek(11.5, .medium))
                        .foregroundStyle(PeekColors.inkTertiary)
                }
            }
        }
        .glassCard()
    }

    private var scanTitle: String {
        if app.isScanning { return app.progress?.phase ?? "Scanning" }
        if app.scannedAt == nil { return "Ready to scan" }
        return "\(app.devices.count) device\(app.devices.count == 1 ? "" : "s") on your network"
    }

    private var scanSubtitle: String {
        if app.isScanning { return "Looking for devices on your Wi-Fi. Keep Peek open for the best results." }
        if let message = app.lastScanMessage { return message }
        if let scannedAt = app.scannedAt { return "Last scan \(Formatters.relativeTime(scannedAt))." }
        return "See every phone, laptop, TV and smart gadget on your Wi-Fi."
    }

    // MARK: Filters

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DeviceFilter.allCases) { item in
                    let isSelected = item == filter
                    let count = count(for: item)
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) { filter = item }
                    } label: {
                        HStack(spacing: 5) {
                            Text(item.title)
                            if count > 0 && item != .all {
                                Text("\(count)")
                                    .font(.peek(11, .bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(isSelected ? PeekColors.buttonInk.opacity(0.2) : PeekColors.ink.opacity(0.08)))
                            }
                        }
                        .font(.peek(13, .semibold))
                        .foregroundStyle(isSelected ? PeekColors.buttonInk : PeekColors.inkSecondary)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(Capsule(style: .continuous).fill(isSelected ? PeekColors.buttonFill : PeekColors.glassFillSoft))
                        .overlay(Capsule(style: .continuous).strokeBorder(isSelected ? Color.clear : PeekColors.glassStroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(PeekColors.inkTertiary)
            TextField("Search name, IP or maker", text: $searchText)
                .font(.peek(14, .medium))
                .foregroundStyle(PeekColors.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(PeekColors.inkFaint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .glassTile(radius: 20)
    }

    // MARK: Empty states

    @ViewBuilder
    // MARK: Speed test

    private var speedCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionTitle(text: "Speed test", trailing: "Cloudflare")
            }
            HStack(spacing: 8) {
                speedMetric(title: "Download", value: speed.downloadMbps ?? speed.history.first?.downloadMbps, unit: "Mbps", symbol: "arrow.down", tint: PeekColors.accent)
                speedMetric(title: "Upload", value: speed.uploadMbps ?? speed.history.first?.uploadMbps, unit: "Mbps", symbol: "arrow.up", tint: PeekColors.info)
                speedMetric(title: "Latency", value: speed.latencyMs ?? speed.history.first?.latencyMs, unit: "ms", symbol: "timer", tint: PeekColors.warning, digits: 0)
            }

            statusLine

            if speed.isRunning {
                Button("Stop test") { speed.cancel() }
                    .buttonStyle(PeekGlassButtonStyle(tint: PeekColors.ink))
                    .frame(maxWidth: .infinity)
            } else {
                Button {
                    speed.start()
                } label: {
                    Label(speed.history.isEmpty ? "Start test" : "Test again", systemImage: "speedometer")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PeekPrimaryButtonStyle())
            }

            Text("Downloads 40 MB and uploads 8 MB to Cloudflare's nearest server (speed.cloudflare.com), for up to 10 seconds each way. Results depend on Wi-Fi, distance and how busy the line is.")
                .font(.peek(11.5, .regular))
                .foregroundStyle(PeekColors.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard()
    }

    private func speedMetric(title: String, value: Double?, unit: String, symbol: String, tint: Color, digits: Int = 1) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(tint)
                Text(title.uppercased())
                    .font(.peek(10.5, .bold))
                    .tracking(0.5)
                    .foregroundStyle(PeekColors.inkTertiary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(valueText(value, digits: digits))
                    .font(.peek(24, .extrabold))
                    .foregroundStyle(PeekColors.ink)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(unit)
                    .font(.peek(11, .semibold))
                    .foregroundStyle(PeekColors.inkTertiary)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassTile(radius: 18)
    }

    private func valueText(_ value: Double?, digits: Int) -> String {
        guard let value else { return "–" }
        if value >= 100 { return String(format: "%.0f", value) }
        return String(format: "%.\(digits)f", value)
    }

    @ViewBuilder
    private var statusLine: some View {
        switch speed.phase {
        case .idle:
            EmptyView()
        case .latency:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Checking how quickly the test server answers…")
                    .font(.peek(13, .medium))
                    .foregroundStyle(PeekColors.inkSecondary)
            }
        case .download(let progress):
            progressBlock(progress: progress, label: "Downloading", live: speed.liveMbps, tint: PeekColors.accent)
        case .upload(let progress):
            progressBlock(progress: progress, label: "Uploading", live: speed.liveMbps, tint: PeekColors.info)
        case .finished:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(PeekColors.accent)
                Text("Test complete. Tap Test again to compare at another time of day.")
                    .font(.peek(13, .medium))
                    .foregroundStyle(PeekColors.inkSecondary)
            }
        case .failed(let message):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(PeekColors.warning)
                Text(message)
                    .font(.peek(13, .medium))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func progressBlock(progress: Double, label: String, live: Double?, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(.peek(13, .semibold))
                    .foregroundStyle(PeekColors.inkSecondary)
                Spacer()
                if let live {
                    Text("\(Formatters.mbits(live)) Mbps")
                        .font(.peek(13, .bold))
                        .foregroundStyle(tint)
                        .contentTransition(.numericText())
                }
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(PeekColors.ink.opacity(0.08))
                    Capsule().fill(tint).frame(width: max(10, proxy.size.width * max(0.03, min(1, progress))))
                        .animation(.easeInOut(duration: 0.3), value: progress)
                }
            }
            .frame(height: 7)
        }
    }

    private var speedHistoryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Recent tests", trailing: "\(speed.history.count) saved")
            VStack(spacing: 0) {
                ForEach(Array(speed.history.prefix(5).enumerated()), id: \.element.id) { index, item in
                    if index > 0 { ThinDivider() }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Formatters.relativeTime(item.date))
                                .font(.peek(13.5, .semibold))
                                .foregroundStyle(PeekColors.ink)
                            Text(Formatters.dayAndTime(item.date))
                                .font(.peek(11, .medium))
                                .foregroundStyle(PeekColors.inkTertiary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("↓ \(Formatters.mbits(item.downloadMbps)) Mbps")
                                .font(.peek(13, .bold))
                                .foregroundStyle(PeekColors.accent)
                            Text("↑ \(Formatters.mbits(item.uploadMbps)) Mbps · \(Formatters.latencyShort(item.latencyMs))")
                                .font(.peek(11.5, .medium))
                                .foregroundStyle(PeekColors.inkTertiary)
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            .glassCard()
        }
    }
}

/// Compact device row used in the Wi-Fi device list.
struct DeviceRow: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: DeviceStore
    let device: LocalDevice
    /// False for saved devices that did not answer in the latest scan; those rows are dimmed.
    var isOnThisWiFi: Bool = true

    var body: some View {
        let annotation = store.annotation(for: device.identityKey)
        let name = app.displayName(for: device)
        let isNew = app.newDeviceKeys.contains(device.identityKey)
        let trusted = annotation?.isTrusted == true
        let risky = device.highestRiskPort

        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                KindIcon(symbol: device.kind.symbolName, size: 46)
                if annotation?.isFavorite == true {
                    Image(systemName: "star.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color(hex: 0xF2A900))
                        .background(Circle().fill(Color.white).frame(width: 11, height: 11))
                        .offset(x: 3, y: 3)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.peek(15, .semibold))
                        .foregroundStyle(PeekColors.ink)
                        .lineLimit(1)
                    if !device.isSelf {
                        if isNew {
                            Pill(text: "New", color: PeekColors.info, background: PeekColors.infoSoft)
                        } else if trusted {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(PeekColors.accent)
                                .accessibilityLabel("Confirmed")
                        }
                    }
                }
                HStack(spacing: 5) {
                    Text(device.ip)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(PeekColors.inkSecondary)
                    if device.isGateway && isOnThisWiFi {
                        BadgeDot(text: "Router", color: PeekColors.inkSecondary, background: PeekColors.neutralSoft)
                    }
                    if let risky, isOnThisWiFi {
                        BadgeDot(text: risky.risk == .critical ? "\(risky.service) open" : "Check \(risky.service)", color: PeekColors.risk(risky.risk), background: PeekColors.riskSoft(risky.risk))
                    }
                }
                Text(subtitle)
                    .font(.peek(12.5, .regular))
                    .foregroundStyle(PeekColors.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 4) {
                if device.isSelf {
                    Pill(text: "You", color: PeekColors.accent, background: PeekColors.accentSoft)
                } else if !isOnThisWiFi {
                    Pill(text: "Offline", color: PeekColors.inkSecondary, background: PeekColors.neutralSoft)
                } else if let rtt = device.rttMs {
                    Text(Formatters.latencyShort(rtt))
                        .font(.peek(11.5, .semibold))
                        .foregroundStyle(PeekColors.inkTertiary)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(PeekColors.inkFaint)
            }
        }
        .glassCard(radius: 22, padding: 12)
        .opacity(isOnThisWiFi ? 1 : 0.55)
        .overlay(alignment: .leading) {
            if isNew && !device.isSelf && isOnThisWiFi {
                Capsule().fill(PeekColors.info).frame(width: 3.5, height: 30).padding(.leading, 3)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(device.isSelf ? "You, on this Wi-Fi" : (isOnThisWiFi ? "On this Wi-Fi now" : "Offline, not seen in the latest scan"))
    }

    private var subtitle: String {
        var parts: [String] = []
        if !isOnThisWiFi { parts.append("Not on this Wi-Fi now") }
        if device.hasFriendlyName {
            // Fing-style order: name first, then what it is and who made it.
            if !device.isSelf { parts.append(device.kind.title) }
            if let maker = device.makerLine { parts.append(maker) }
            if let model = device.modelLine, model != device.makerLine, model.count <= 28 { parts.append(model) }
        } else {
            // The title is already a fallback such as "Samsung phone", so don't repeat the type.
            if let maker = device.makerLine { parts.append(maker) }
            if let model = device.modelLine, model != device.makerLine, model.count <= 28 { parts.append(model) }
        }
        // Show the hostname too when the title is a friendlier name and the hostname adds detail.
        if let host = device.hostLine, host.count <= 28, host != device.makerLine, host != device.modelLine {
            parts.append(host)
        }
        if parts.isEmpty { parts.append(device.isSelf ? "On this Wi-Fi" : "No name shared yet") }
        return parts.joined(separator: " · ")
    }
}

/// Tiny inline label used inside device rows.
struct BadgeDot: View {
    let text: String
    let color: Color
    let background: Color

    var body: some View {
        Text(text)
            .font(.peek(10.5, .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(Capsule(style: .continuous).fill(background))
            .lineLimit(1)
    }
}

/// Pulsing radar rings drawn around the icon while a scan runs.
struct ScanRadarView: View {
    let progress: Double
    @State private var animate = false

    var body: some View {
        ZStack {
            Circle().fill(PeekColors.accentSoft)
            Circle()
                .stroke(PeekColors.accent.opacity(0.55), lineWidth: 2)
                .scaleEffect(animate ? 1.0 : 0.45)
                .opacity(animate ? 0 : 1)
                .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false), value: animate)
            Circle()
                .stroke(PeekColors.accent.opacity(0.35), lineWidth: 2)
                .scaleEffect(animate ? 1.0 : 0.45)
                .opacity(animate ? 0 : 1)
                .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false).delay(0.5), value: animate)
            Image(systemName: "wifi")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(PeekColors.accent)
        }
        .frame(width: 46, height: 46)
        .onAppear { animate = true }
    }
}

/// Signal helpers for Wi-Fi derived from NEHotspotNetwork.strength (0...1) or the RSSI estimate.
enum WiFiQuality {
    static func bars(strength: Double?, rssi: Int?) -> Int {
        if let strength {
            switch strength {
            case 0.75...: return 4
            case 0.5..<0.75: return 3
            case 0.25..<0.5: return 2
            default: return 1
            }
        }
        if let rssi { return Int(BLESignal.bars(rssi: Double(rssi) - 15)) }
        return 1
    }

    static func label(strength: Double?, rssi: Int?) -> String {
        switch bars(strength: strength, rssi: rssi) {
        case 4: return "Excellent signal"
        case 3: return "Good signal"
        case 2: return "Fair signal"
        default: return "Weak signal"
        }
    }
}

/// Live line chart of Wi-Fi RSSI samples.
struct RSSIChart: View {
    let samples: [(date: Date, rssi: Int)]

    private var bounds: (low: Double, high: Double) {
        let values = samples.map { Double($0.rssi) }
        let low = min(values.min() ?? -90, -55) - 3
        let high = max(values.max() ?? -40, -35) + 3
        return (max(-100, low), min(-20, high))
    }

    var body: some View {
        let range = bounds
        Chart {
            ForEach(Array(samples.enumerated()), id: \.offset) { index, sample in
                AreaMark(
                    x: .value("Time", index),
                    yStart: .value("Floor", range.low),
                    yEnd: .value("Signal", Double(sample.rssi))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(LinearGradient(colors: [PeekColors.accent.opacity(0.35), PeekColors.accent.opacity(0.02)], startPoint: .top, endPoint: .bottom))

                LineMark(
                    x: .value("Time", index),
                    y: .value("Signal", Double(sample.rssi))
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(PeekColors.accent)
                .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
        }
        .chartYScale(domain: range.low...range.high)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: [range.low, (range.low + range.high) / 2, range.high]) { value in
                AxisGridLine().foregroundStyle(PeekColors.ink.opacity(0.08))
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text("\(Int(number))")
                            .font(.peek(10, .medium))
                            .foregroundStyle(PeekColors.inkTertiary)
                    }
                }
            }
        }
        .accessibilityLabel("Wi-Fi signal history")
    }
}
