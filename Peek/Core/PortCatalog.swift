import Foundation

enum PortCategory: String, Codable, Hashable {
    case web, remoteAccess, fileSharing, media, printing, mail, database, infrastructure, iot, apple, other

    var title: String {
        switch self {
        case .web: return "Web"
        case .remoteAccess: return "Remote access"
        case .fileSharing: return "File sharing"
        case .media: return "Media"
        case .printing: return "Printing"
        case .mail: return "Mail"
        case .database: return "Database"
        case .infrastructure: return "Network service"
        case .iot: return "Smart home"
        case .apple: return "Apple"
        case .other: return "Other"
        }
    }

    var symbolName: String {
        switch self {
        case .web: return "globe"
        case .remoteAccess: return "key.horizontal"
        case .fileSharing: return "folder"
        case .media: return "play.rectangle"
        case .printing: return "printer"
        case .mail: return "envelope"
        case .database: return "cylinder.split.1x2"
        case .infrastructure: return "network"
        case .iot: return "house"
        case .apple: return "apple.logo"
        case .other: return "puzzlepiece"
        }
    }
}

struct PortInfo: Hashable {
    let port: UInt16
    let service: String
    let risk: RiskLevel
    let category: PortCategory
    let note: String
}

/// Well-known TCP services Peek looks for, with a plain-language risk rating.
/// Ratings describe how a service is normally exposed, not a confirmed vulnerability.
enum PortCatalog {
    static let all: [PortInfo] = [
        PortInfo(port: 21, service: "FTP", risk: .high, category: .fileSharing, note: "File transfers with no encryption; usernames and passwords travel in clear text."),
        PortInfo(port: 22, service: "SSH", risk: .low, category: .remoteAccess, note: "Encrypted remote command line. Safe when it uses keys or strong passwords and is kept up to date."),
        PortInfo(port: 23, service: "Telnet", risk: .critical, category: .remoteAccess, note: "Unencrypted remote login. Passwords can be read by anyone on the network."),
        PortInfo(port: 25, service: "SMTP", risk: .low, category: .mail, note: "Mail transfer between servers."),
        PortInfo(port: 53, service: "DNS", risk: .info, category: .infrastructure, note: "Resolves domain names to addresses."),
        PortInfo(port: 80, service: "HTTP", risk: .info, category: .web, note: "Unencrypted web interface."),
        PortInfo(port: 110, service: "POP3", risk: .medium, category: .mail, note: "Mail retrieval without encryption."),
        PortInfo(port: 111, service: "rpcbind", risk: .medium, category: .infrastructure, note: "Helps services find each other; can expose more services than intended."),
        PortInfo(port: 135, service: "MSRPC", risk: .medium, category: .remoteAccess, note: "Windows remote procedure calls; normally blocked at the router."),
        PortInfo(port: 137, service: "NetBIOS Name", risk: .info, category: .fileSharing, note: "NetBIOS name service."),
        PortInfo(port: 138, service: "NetBIOS Datagram", risk: .info, category: .fileSharing, note: "NetBIOS datagram service."),
        PortInfo(port: 139, service: "NetBIOS Session", risk: .medium, category: .fileSharing, note: "Legacy Windows file and printer sharing."),
        PortInfo(port: 143, service: "IMAP", risk: .medium, category: .mail, note: "Mail access without encryption."),
        PortInfo(port: 161, service: "SNMP", risk: .medium, category: .infrastructure, note: "Device management protocol (UDP)."),
        PortInfo(port: 389, service: "LDAP", risk: .medium, category: .infrastructure, note: "Directory service without encryption."),
        PortInfo(port: 443, service: "HTTPS", risk: .low, category: .web, note: "Encrypted web interface."),
        PortInfo(port: 445, service: "SMB", risk: .medium, category: .fileSharing, note: "Windows file sharing. Normal on a trusted home network; keep it off the internet."),
        PortInfo(port: 515, service: "LPD", risk: .low, category: .printing, note: "Line printer daemon for network printers."),
        PortInfo(port: 548, service: "AFP", risk: .medium, category: .fileSharing, note: "Apple Filing Protocol for file sharing."),
        PortInfo(port: 554, service: "RTSP", risk: .high, category: .media, note: "Streaming cameras often use this. Some camera streams can be watched without a password."),
        PortInfo(port: 587, service: "SMTP Submission", risk: .low, category: .mail, note: "Mail sending by users."),
        PortInfo(port: 631, service: "IPP", risk: .low, category: .printing, note: "Internet Printing Protocol, common on modern printers."),
        PortInfo(port: 993, service: "IMAPS", risk: .low, category: .mail, note: "Encrypted mail access."),
        PortInfo(port: 995, service: "POP3S", risk: .low, category: .mail, note: "Encrypted mail retrieval."),
        PortInfo(port: 1433, service: "Microsoft SQL", risk: .medium, category: .database, note: "Database server reachable from the network."),
        PortInfo(port: 1521, service: "Oracle DB", risk: .medium, category: .database, note: "Database server reachable from the network."),
        PortInfo(port: 1883, service: "MQTT", risk: .medium, category: .iot, note: "Smart home messaging. Often allows anonymous connections unless configured."),
        PortInfo(port: 1900, service: "SSDP", risk: .info, category: .media, note: "Universal Plug and Play discovery."),
        PortInfo(port: 2049, service: "NFS", risk: .high, category: .fileSharing, note: "Network file system; shares are often mounted without a password."),
        PortInfo(port: 3306, service: "MySQL", risk: .medium, category: .database, note: "Database server reachable from the network."),
        PortInfo(port: 3389, service: "RDP", risk: .high, category: .remoteAccess, note: "Windows Remote Desktop. Should not be reachable from the internet."),
        PortInfo(port: 5000, service: "UPnP / HTTP", risk: .low, category: .web, note: "Web interface or UPnP service."),
        PortInfo(port: 5060, service: "SIP", risk: .medium, category: .media, note: "Internet telephony signalling."),
        PortInfo(port: 5353, service: "mDNS", risk: .info, category: .infrastructure, note: "Bonjour service discovery."),
        PortInfo(port: 5357, service: "WSD", risk: .low, category: .printing, note: "Web Services for Devices, used by printers and scanners."),
        PortInfo(port: 5432, service: "PostgreSQL", risk: .medium, category: .database, note: "Database server reachable from the network."),
        PortInfo(port: 5555, service: "ADB", risk: .high, category: .remoteAccess, note: "Android debugging bridge. Anyone on the network may control the device when enabled."),
        PortInfo(port: 5900, service: "VNC", risk: .high, category: .remoteAccess, note: "Remote desktop. Often has weak or no authentication."),
        PortInfo(port: 6379, service: "Redis", risk: .high, category: .database, note: "In-memory database that is unauthenticated by default."),
        PortInfo(port: 7000, service: "AirPlay", risk: .low, category: .media, note: "AirPlay media receiver."),
        PortInfo(port: 7547, service: "TR-069", risk: .high, category: .remoteAccess, note: "ISP remote management of routers. Should only be reachable from the ISP side."),
        PortInfo(port: 8000, service: "HTTP-alt", risk: .low, category: .web, note: "Alternative web server port."),
        PortInfo(port: 8008, service: "Chromecast", risk: .low, category: .media, note: "Cast device web service."),
        PortInfo(port: 8009, service: "Chromecast", risk: .low, category: .media, note: "Cast device control channel."),
        PortInfo(port: 8080, service: "HTTP-alt", risk: .low, category: .web, note: "Alternative web server port."),
        PortInfo(port: 8443, service: "HTTPS-alt", risk: .low, category: .web, note: "Alternative encrypted web port."),
        PortInfo(port: 8888, service: "HTTP-alt", risk: .low, category: .web, note: "Alternative web server port."),
        PortInfo(port: 9000, service: "HTTP-alt", risk: .low, category: .web, note: "Alternative web server port."),
        PortInfo(port: 9090, service: "HTTP-alt", risk: .low, category: .web, note: "Alternative web server port, often used by dashboards."),
        PortInfo(port: 9100, service: "RAW Print", risk: .low, category: .printing, note: "Raw printing port (JetDirect)."),
        PortInfo(port: 9200, service: "Elasticsearch", risk: .high, category: .database, note: "Search database that was historically unauthenticated by default."),
        PortInfo(port: 11211, service: "Memcached", risk: .high, category: .database, note: "Caching service with no authentication by default."),
        PortInfo(port: 27017, service: "MongoDB", risk: .high, category: .database, note: "Database server that may accept connections without a password."),
        PortInfo(port: 49152, service: "UPnP", risk: .info, category: .iot, note: "Universal Plug and Play control port."),
        PortInfo(port: 62078, service: "Apple Lockdown", risk: .info, category: .apple, note: "Used by iPhone and iPad pairing and syncing.")
    ]

    private static let byPort: [UInt16: PortInfo] = {
        Dictionary(uniqueKeysWithValues: all.map { ($0.port, $0) })
    }()

    static func info(for port: UInt16) -> PortInfo {
        if let known = byPort[port] { return known }
        return PortInfo(port: port, service: "TCP \(port)", risk: .low, category: .other, note: "Open TCP port without a well-known service name.")
    }

    /// Ports raced across the whole subnet to find live hosts quickly. Beyond the classic
    /// web/file-sharing ports, these cover printers and scanners (631, 5357, 9100), smart-home
    /// hubs (1883), NAS and media boxes (8080, 8443, 9000), cameras (554) and Apple devices.
    static let discoveryPorts: [UInt16] = [
        80, 443, 22, 445, 139, 53, 554, 8008, 8009, 7000, 62078, 5000, 3389,
        8080, 8443, 5357, 1883, 81, 9000
    ]

    /// Ports checked on hosts that answered during discovery.
    static let detailedPorts: [UInt16] = all.map(\.port) + [3000, 4443, 5001, 8001, 8081, 8088, 8090, 8181, 8848, 9443]

    static let webPorts: Set<UInt16> = [80, 631, 8000, 8008, 8080, 8081, 8088, 8888, 9000, 9090, 5000]

    /// Returns the probe style for ports that greet a client with useful text.
    static func bannerKind(for port: UInt16) -> BannerKind {
        switch port {
        case 80, 631, 8000, 8008, 8080, 8081, 8088, 8888, 9000, 9090, 5000:
            return .http
        case 22:
            return .line
        case 21, 25, 587, 110, 143, 5900:
            return .line
        case 554:
            return .rtsp
        case 23:
            return .telnet
        default:
            return .none
        }
    }
}
