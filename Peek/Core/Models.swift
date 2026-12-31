import Foundation

// MARK: - Device kinds

enum DeviceKind: String, Codable, CaseIterable, Hashable {
    case router, phone, tablet, computer, printer, tv, speaker, camera, console, nas, iot, wearable, unknown

    var title: String {
        switch self {
        case .router: return "Router"
        case .phone: return "Phone"
        case .tablet: return "Tablet"
        case .computer: return "Computer"
        case .printer: return "Printer"
        case .tv: return "TV"
        case .speaker: return "Speaker"
        case .camera: return "Camera"
        case .console: return "Console"
        case .nas: return "Storage"
        case .iot: return "Smart device"
        case .wearable: return "Wearable"
        case .unknown: return "Device"
        }
    }

    /// SF Symbol shown next to this kind of device.
    var symbolName: String {
        switch self {
        case .router: return "wifi.router"
        case .phone: return "iphone"
        case .tablet: return "ipad"
        case .computer: return "laptopcomputer"
        case .printer: return "printer"
        case .tv: return "tv"
        case .speaker: return "hifispeaker"
        case .camera: return "video"
        case .console: return "gamecontroller"
        case .nas: return "externaldrive.connected.to.line.below"
        case .iot: return "lightbulb"
        case .wearable: return "applewatch"
        case .unknown: return "questionmark.circle"
        }
    }
}

// MARK: - Ports

enum RiskLevel: String, Codable, Hashable, Comparable {
    case info, low, medium, high, critical

    private var order: Int {
        switch self {
        case .info: return 0
        case .low: return 1
        case .medium: return 2
        case .high: return 3
        case .critical: return 4
        }
    }

    static func < (lhs: RiskLevel, rhs: RiskLevel) -> Bool { lhs.order < rhs.order }

    var title: String {
        switch self {
        case .info: return "Informational"
        case .low: return "Low"
        case .medium: return "Moderate"
        case .high: return "High"
        case .critical: return "Critical"
        }
    }
}

struct OpenPort: Codable, Hashable, Identifiable {
    let port: UInt16
    let service: String
    let risk: RiskLevel
    let category: PortCategory
    /// Handshake time in milliseconds, when it could be measured.
    var latencyMs: Double?
    /// Short, human-readable summary of what the service said (banner, HTTP title, ...).
    var banner: String?

    var id: UInt16 { port }
}

// MARK: - Bonjour / mDNS services

struct AdvertisedService: Codable, Hashable, Identifiable {
    var name: String
    var type: String
    var port: UInt16?
    var txt: [String: String]

    var id: String { "\(type)|\(name)|\(port ?? 0)" }

    /// Friendly service label, for example "_airplay._tcp" -> "AirPlay".
    var friendlyType: String {
        ServiceTypeNames.friendlyName(for: type)
    }
}

enum ServiceTypeNames {
    static func friendlyName(for type: String) -> String {
        let raw = type.lowercased()
            .replacingOccurrences(of: "._tcp", with: "")
            .replacingOccurrences(of: "._udp", with: "")
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespaces)
        if raw.isEmpty { return type }
        let known: [String: String] = [
            "http": "Web interface",
            "https": "Secure web",
            "workstation": "Workstation",
            "airplay": "AirPlay",
            "raop": "AirPlay audio",
            "googlecast": "Google Cast",
            "ipp": "Printer (IPP)",
            "printer": "Printer",
            "pdl datastream": "Printer (raw)",
            "ssh": "SSH",
            "sftp ssh": "SFTP",
            "smb": "File sharing (SMB)",
            "afpovertcp": "File sharing (AFP)",
            "companion link": "Apple Continuity",
            "hap": "HomeKit accessory",
            "homekit": "HomeKit",
            "spotify connect": "Spotify Connect",
            "sonos": "Sonos",
            "amzn wplay": "Amazon media",
            "daap": "Music sharing",
            "rsp": "AirPrint",
            "sleep proxy": "Sleep proxy",
            "readable": "Readable",
            "uscan": "Scanner",
            "scanner": "Scanner",
            "telnet": "Telnet",
            "adb": "ADB (debug bridge)",
            "nfs": "NFS",
            "dns-sd": "Service discovery",
            "device-info": "Device info",
            "services": "Service list",
            "rtsp": "Camera (RTSP)",
            "matter": "Matter",
            "esphomelib": "ESPHome",
            "axis video": "Network camera",
            "apple mobdev2": "Apple device"
        ]
        return known[raw] ?? raw.capitalized
    }

    /// Common Bonjour service types browsed on a home or office network.
    static let browsedTypes: [String] = [
        "_airplay._tcp",
        "_raop._tcp",
        "_googlecast._tcp",
        "_spotify-connect._tcp",
        "_sonos._tcp",
        "_hap._tcp",
        "_companion-link._tcp",
        "_http._tcp",
        "_https._tcp",
        "_workstation._tcp",
        "_ssh._tcp",
        "_smb._tcp",
        "_afpovertcp._tcp",
        "_ipp._tcp",
        "_printer._tcp",
        "_pdl-datastream._tcp",
        "_scanner._tcp",
        "_uscan._tcp",
        "_amzn-wplay._tcp",
        "_daap._tcp",
        "_androidtvremote2._tcp",
        "_homekit._tcp",
        "_home-assistant._tcp",
        "_device-info._tcp",
        "_rsp._tcp",
        "_sftp-ssh._tcp",
        "_telnet._tcp",
        "_nfs._tcp",
        "_adb._tcp",
        "_rtsp._tcp",
        "_matter._tcp",
        "_esphomelib._tcp",
        "_axis-video._tcp",
        "_apple-mobdev2._tcp"
    ]
}

// MARK: - LAN device

/// A device as seen during one scan. User choices (label, trusted, notes) live in `DeviceAnnotation`.
struct LocalDevice: Codable, Hashable, Identifiable {
    var id: String { identityKey }
    var identityKey: String
    var ip: String
    var mac: String?
    var hostname: String?
    var bonjourName: String?
    var netbiosName: String?
    var netbiosWorkgroup: String?
    var ssdpFriendlyName: String?
    var ssdpManufacturer: String?
    var ssdpModel: String?
    var ssdpModelNumber: String?
    var ssdpUDN: String?
    var ssdpServer: String?
    var ssdpLocation: String?
    var vendor: String?
    var model: String?
    var openPorts: [OpenPort] = []
    var services: [AdvertisedService] = []
    var kind: DeviceKind = .unknown
    var isGateway: Bool = false
    var isSelf: Bool = false
    var isOnline: Bool = true
    var discoveryMethods: Set<String> = []
    var rttMs: Double?
    var webTitle: String?
    var webServer: String?
    var firstSeen: Date = Date()
    var lastSeen: Date = Date()

    /// Best network-provided name, cleaned for display (no `.local` suffix, MAC strings or empty labels).
    /// Never the user's custom label.
    var networkName: String? {
        let candidates: [String?] = [ssdpFriendlyName, bonjourName, netbiosName, hostname, webTitle]
        for candidate in candidates {
            if let name = Self.prettyDeviceName(candidate) { return name }
        }
        return nil
    }

    /// Primary label in lists, like Fing: a real name from the network when one is shared, otherwise
    /// a readable description such as "Samsung phone", "Router" or "Generic".
    var resolvedName: String {
        networkName ?? fallbackName
    }

    var hasFriendlyName: Bool { networkName != nil }

    var fallbackName: String {
        if isGateway { return "Router" }
        if isSelf { return "This iPhone" }
        let typeWord: String = kind == .unknown ? "device" : kind.title.lowercased()
        if let maker = Self.shortMakerName(makerLine) { return "\(maker) \(typeWord)" }
        switch kind {
        case .unknown: return "Generic"
        case .router: return "Router"
        default: return kind.title
        }
    }

    /// Trims a name shared by a device and rejects values that are really addresses or placeholders.
    static func prettyDeviceName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var text = raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”‘’ "))
        guard !text.isEmpty else { return nil }
        let lower = text.lowercased()
        let placeholders: Set<String> = ["unknown", "unknown device", "unknown host", "unnamed", "unnamed device", "none", "n/a", "null", "localhost", "login", "log in", "sign in", "web interface", "index of /"]
        if placeholders.contains(lower) { return nil }
        for suffix in [".localdomain", ".home.arpa", ".local", ".lan", ".home"] {
            if lower.hasSuffix(suffix), text.count > suffix.count + 1 {
                text.removeLast(suffix.count)
                break
            }
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " .-_"))
        guard text.count >= 2, text.count <= 64 else { return nil }
        if IPv4Address(text) != nil { return nil }
        let compact = text.replacingOccurrences(of: ":", with: "").replacingOccurrences(of: "-", with: "")
        if compact.count == 12, compact.allSatisfy({ $0.isHexDigit }) { return nil }
        if text.contains(":") {
            let parts = text.split(separator: ":")
            if parts.count >= 4, parts.allSatisfy({ $0.count <= 4 && $0.allSatisfy(\.isHexDigit) }) { return nil }
        }
        return text
    }

    /// Keeps maker labels short in fallback names: "Samsung Electronics Co., Ltd." becomes "Samsung".
    static func shortMakerName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let lower = raw.lowercased()
        let known: [(needle: String, label: String)] = [
            ("hewlett", "HP"), ("hp inc", "HP"), ("seiko epson", "Epson"), ("texas instruments", "Texas Instruments"),
            ("raspberry pi", "Raspberry Pi"), ("tp-link", "TP-Link"), ("d-link", "D-Link"), ("ubiquiti", "Ubiquiti"),
            ("netgear", "NETGEAR"), ("espressif", "Espressif"), ("samsung", "Samsung"), ("xiaomi", "Xiaomi"),
            ("huawei", "Huawei"), ("oneplus", "OnePlus"), ("motorola", "Motorola"), ("google", "Google"),
            ("amazon", "Amazon"), ("apple", "Apple"), ("sonos", "Sonos"), ("intel", "Intel"), ("dell", "Dell"),
            ("lenovo", "Lenovo"), ("microsoft", "Microsoft"), ("nintendo", "Nintendo"), ("tesla", "Tesla"),
            ("canon", "Canon"), ("epson", "Epson"), ("brother", "Brother"), ("synology", "Synology"),
            ("qnap", "QNAP"), ("cisco", "Cisco"), ("asus", "ASUS"), ("philips", "Philips"), ("signify", "Philips"),
            ("ikea", "IKEA"), ("tuya", "Tuya"), ("shelly", "Shelly"), ("honor", "Honor"), ("oppo", "OPPO"),
            ("vivo", "vivo"), ("realme", "realme"), ("sony", "Sony"), ("lg electronics", "LG"), ("tcl", "TCL"),
            ("vizio", "Vizio"), ("hisense", "Hisense"), ("roku", "Roku"), ("bose", "Bose"), ("garmin", "Garmin"),
            ("fitbit", "Fitbit"), ("ring", "Ring"), ("nest", "Nest"), ("dyson", "Dyson"), ("irobot", "iRobot")
        ]
        for entry in known where lower.contains(entry.needle) { return entry.label }
        let stop: Set<String> = ["inc", "inc.", "corp", "corp.", "corporation", "co", "co.", "ltd", "ltd.", "llc", "limited", "gmbh", "ag", "s.a.", "sa"]
        let words = raw.components(separatedBy: CharacterSet(charactersIn: " ,\t\n")).filter { !$0.isEmpty && !stop.contains($0.lowercased()) }
        guard let first = words.first, first.count >= 2 else { return nil }
        return first.count > 16 ? String(first.prefix(15)) + "…" : first
    }

    /// Names and descriptions that can reveal the maker when no MAC address is available.
    var vendorHints: [String?] {
        [hostname, bonjourName, netbiosName, ssdpFriendlyName, ssdpServer, ssdpModel, model, webTitle, webServer]
    }

    /// Vendor line for lists, for example "Apple" or "Espressif".
    var makerLine: String? {
        if let vendor, !vendor.isEmpty { return vendor }
        if let m = ssdpManufacturer, !m.isEmpty { return m }
        if let inferred = MakerHints.vendor(from: vendorHints) { return inferred }
        return nil
    }

    /// Hostname to show as an extra line when the title came from a friendlier Bonjour/SSDP name.
    /// When the hostname is already the title there is nothing extra to repeat.
    var hostLine: String? {
        guard let host = Self.prettyDeviceName(hostname) else { return nil }
        if let network = networkName, host.caseInsensitiveCompare(network) == .orderedSame { return nil }
        if let bonjour = Self.prettyDeviceName(bonjourName), host.caseInsensitiveCompare(bonjour) == .orderedSame { return nil }
        if let ssdp = Self.prettyDeviceName(ssdpFriendlyName), host.caseInsensitiveCompare(ssdp) == .orderedSame { return nil }
        return host
    }

    /// Model line for lists.
    var modelLine: String? {
        if let model, !model.isEmpty { return model }
        if let m = ssdpModel, !m.isEmpty { return m }
        return nil
    }

    var highestRiskPort: OpenPort? {
        openPorts.filter { $0.risk >= .medium }.max { $0.risk < $1.risk }
    }

    /// Recomputes the identity key from the strongest identifiers available.
    mutating func refreshIdentity() {
        if let mac, !mac.isEmpty {
            identityKey = "mac:\(mac.uppercased())"
        } else {
            identityKey = "ip:\(ip)"
        }
    }
}

extension LocalDevice {
    /// Rebuilds a known device that did not answer in the latest scan, so the list can show it dimmed.
    init(knownFrom annotation: DeviceAnnotation) {
        self.init(identityKey: annotation.key, ip: annotation.ip)
        mac = annotation.mac
        hostname = annotation.lastKnownName
        kind = annotation.kind
        vendor = annotation.vendor
        model = annotation.model
        openPorts = annotation.lastOpenPorts
        isOnline = false
        firstSeen = annotation.firstSeen
        lastSeen = annotation.lastSeen
    }
}

// MARK: - Persisted annotation

struct DeviceAnnotation: Codable, Hashable {
    var key: String
    var userLabel: String?
    var isTrusted: Bool = false
    var isFavorite: Bool = false
    var notes: String = ""
    var ip: String = ""
    var mac: String?
    var lastKnownName: String?
    var kind: DeviceKind = .unknown
    var vendor: String?
    var model: String?
    var firstSeen: Date
    var lastSeen: Date
    var timesSeen: Int = 1
    /// Open ports from the latest scan, kept so Security can be reviewed after relaunch.
    var lastOpenPorts: [OpenPort] = []
    /// Fingerprint of the Wi-Fi network where this device was last seen (`subnet|gateway`).
    /// Older saves have no value here, so the list falls back to checking the current subnet.
    var lastNetwork: String? = nil
}

struct ScanMergeResult {
    let newDevices: [LocalDevice]
    let annotations: [String: DeviceAnnotation]
}

// MARK: - Network context

struct NetworkContext: Codable, Hashable {
    var interfaceName: String?
    var localIP: String?
    var netmask: String?
    var broadcast: String?
    var prefixLength: Int?
    var gateway: String?
    var dnsServers: [String] = []
    var hostname: String?
    var isWiFi: Bool = false
    var cidr: String?

    var isConnectedToLocalNetwork: Bool { localIP != nil }

    /// Stable fingerprint of the network Peek is joined to, without needing the SSID (which iOS
    /// hides from sideloaded builds): subnet plus gateway address.
    var networkKey: String? {
        guard let cidr, !cidr.isEmpty else { return nil }
        return "\(cidr)|\(gateway ?? "-")"
    }

    static let empty = NetworkContext()
}

// MARK: - Wi-Fi link

struct WiFiLink: Equatable, Hashable {
    var ssid: String
    var bssid: String?
    var rssiDbm: Int?
    var isSecure: Bool?
    /// Normalised 0...1 value supplied by iOS.
    var signalStrength: Double?
}

enum WiFiInfoState: Equatable {
    case unknown
    case loaded(WiFiLink)
    /// The iPhone is on Wi-Fi (we have a local address) but iOS withheld the SSID/BSSID,
    /// typically because this sideloaded build lacks the Access Wi-Fi Information entitlement.
    case limited(ip: String)
    case locationDenied
    case restricted
    case unavailable(String)
}

// MARK: - Bluetooth

enum BLEScanState: Equatable {
    case unknown
    case resetting
    case unsupported
    case unauthorized
    case poweredOff
    case poweredOn

    var title: String {
        switch self {
        case .unknown: return "Checking Bluetooth"
        case .resetting: return "Bluetooth is resetting"
        case .unsupported: return "Bluetooth is not available"
        case .unauthorized: return "Bluetooth access is off"
        case .poweredOff: return "Bluetooth is off"
        case .poweredOn: return "Bluetooth is ready"
        }
    }

    var detail: String {
        switch self {
        case .unknown: return "Peek is waiting for the Bluetooth radio to report in."
        case .resetting: return "The system is restarting Bluetooth. This usually takes a moment."
        case .unsupported: return "This device has no Bluetooth Low Energy radio Peek can use."
        case .unauthorized: return "Allow Bluetooth for Peek in Settings so it can look for nearby devices."
        case .poweredOff: return "Turn Bluetooth on in Settings or Control Centre to scan for nearby devices."
        case .poweredOn: return "Peek is listening for Bluetooth Low Energy advertisements."
        }
    }
}

enum BLEKind: String, Codable, Hashable {
    case headphones, speaker, watch, phone, computer, tv, tracker, car, keyboard, health, beacon, appliance, unknown

    var title: String {
        switch self {
        case .headphones: return "Headphones"
        case .speaker: return "Speaker"
        case .watch: return "Watch"
        case .phone: return "Phone"
        case .computer: return "Computer"
        case .tv: return "TV"
        case .tracker: return "Tracker"
        case .car: return "Car"
        case .keyboard: return "Keyboard or mouse"
        case .health: return "Health sensor"
        case .beacon: return "Beacon"
        case .appliance: return "Smart device"
        case .unknown: return "Bluetooth device"
        }
    }

    var symbolName: String {
        switch self {
        case .headphones: return "headphones"
        case .speaker: return "hifispeaker"
        case .watch: return "applewatch"
        case .phone: return "iphone"
        case .computer: return "laptopcomputer"
        case .tv: return "tv"
        case .tracker: return "airtag"
        case .car: return "car"
        case .keyboard: return "keyboard"
        case .health: return "heart"
        case .beacon: return "dot.radiowaves.left.and.right"
        case .appliance: return "lightbulb"
        case .unknown: return "antenna.radiowaves.left.and.right"
        }
    }
}

struct BLEDevice: Identifiable, Hashable {
    var id: UUID
    var name: String?
    var rssi: Int
    var smoothedRSSI: Double
    var txPower: Int?
    var connectable: Bool?
    var serviceUUIDs: [String] = []
    var manufacturerData: Data?
    var serviceData: [String: Data] = [:]
    var firstSeen: Date
    var lastSeen: Date
    var sightings: Int
    var minRSSI: Int
    var maxRSSI: Int
    var rssiHistory: [Int] = []
    var kind: BLEKind = .unknown
    var isFavorite: Bool = false

    var estimatedDistanceMeters: Double {
        BLESignal.estimatedDistance(rssi: smoothedRSSI, txPowerAtOneMeter: txPower)
    }

    var proximity: String {
        BLESignal.proximityLabel(distanceMeters: estimatedDistanceMeters)
    }

    var signalBars: Int { BLESignal.bars(rssi: smoothedRSSI) }

    var signalQuality: String { BLESignal.qualityLabel(rssi: smoothedRSSI) }

    var displayName: String { (name?.isEmpty == false ? name : nil) ?? "Unnamed device" }

    var companyName: String? {
        guard let data = manufacturerData, data.count >= 2 else { return nil }
        let id = UInt16(data[data.startIndex]) | (UInt16(data[data.startIndex + 1]) << 8)
        return BLECompanyLookup.name(for: id)
    }
}
