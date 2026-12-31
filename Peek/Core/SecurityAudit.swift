import Foundation

enum AuditSeverity: String, Codable, Hashable, Comparable {
    case good, info, notice, warning, critical

    private var rank: Int {
        switch self {
        case .critical: return 4
        case .warning: return 3
        case .notice: return 2
        case .info: return 1
        case .good: return 0
        }
    }

    static func < (lhs: AuditSeverity, rhs: AuditSeverity) -> Bool { lhs.rank < rhs.rank }

    var title: String {
        switch self {
        case .good: return "Good"
        case .info: return "Info"
        case .notice: return "Notice"
        case .warning: return "Warning"
        case .critical: return "Critical"
        }
    }
}

enum SecurityRating: String, Codable, Hashable {
    case secure, fair, attention, atRisk, notScanned

    var title: String {
        switch self {
        case .secure: return "Secure"
        case .fair: return "Fair"
        case .attention: return "Needs attention"
        case .atRisk: return "At risk"
        case .notScanned: return "Not scanned yet"
        }
    }

    var summary: String {
        switch self {
        case .secure: return "Your network looks healthy. Peek found no obvious exposures in this scan."
        case .fair: return "Mostly fine, with a few things worth a look."
        case .attention: return "Some devices or services deserve a closer look."
        case .atRisk: return "Peek found exposures that are worth fixing soon."
        case .notScanned: return "Scan your network to see how it looks."
        }
    }
}

struct AuditFinding: Identifiable, Hashable {
    let id: String
    let severity: AuditSeverity
    let title: String
    let detail: String
    let deviceID: String?
    let port: UInt16?
}

struct SecurityReport {
    let score: Int
    let rating: SecurityRating
    let findings: [AuditFinding]
    let deviceCount: Int
    let unconfirmedCount: Int
    let exposedPortCount: Int
    let criticalCount: Int
    let highCount: Int
    let mediumCount: Int
    let scannedAt: Date?

    static let empty = SecurityReport(score: 0, rating: .notScanned, findings: [], deviceCount: 0, unconfirmedCount: 0, exposedPortCount: 0, criticalCount: 0, highCount: 0, mediumCount: 0, scannedAt: nil)

    /// Findings grouped by severity, worst first.
    var sortedFindings: [AuditFinding] {
        findings.sorted { lhs, rhs in
            if lhs.severity != rhs.severity { return lhs.severity > rhs.severity }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }
}

/// A transparent, heuristic check of what the latest scan observed.
/// It does not exploit anything, does not try default passwords, and cannot see inside encrypted traffic.
enum SecurityAudit {
    /// Points deducted for each unconfirmed device and the cap for that category.
    static let unconfirmedPenalty = 5
    static let unconfirmedPenaltyCap = 25
    static let mediumPenalty = 3
    static let mediumPenaltyCap = 12
    static let highPenalty = 9
    static let criticalPenalty = 14
    static let riskyPenaltyCap = 50

    static func evaluate(devices: [LocalDevice], annotations: [String: DeviceAnnotation], scannedAt: Date? = nil) -> SecurityReport {
        guard !devices.isEmpty else { return .empty }

        var findings: [AuditFinding] = []
        var unconfirmed = 0
        var criticalCount = 0
        var highCount = 0
        var mediumCount = 0
        var riskyPenalty = 0

        for device in devices {
            let annotation = annotations[device.identityKey]
            let displayName = annotation?.userLabel ?? device.resolvedName
            let isTrusted = annotation?.isTrusted ?? false
            if !isTrusted {
                unconfirmed += 1
                findings.append(AuditFinding(
                    id: "trust-\(device.identityKey)",
                    severity: .notice,
                    title: "\(displayName) isn't confirmed",
                    detail: "If you recognise this device, confirm it on its page. Then any stranger that joins later stands out.",
                    deviceID: device.identityKey,
                    port: nil
                ))
            }

            for open in device.openPorts.sorted(by: { $0.risk > $1.risk }) {
                switch open.risk {
                case .critical:
                    criticalCount += 1
                    riskyPenalty += criticalPenalty
                case .high:
                    highCount += 1
                    riskyPenalty += highPenalty
                case .medium:
                    mediumCount += 1
                    riskyPenalty += mediumPenalty
                case .low, .info:
                    continue
                }
                guard open.risk >= .medium else { continue }
                let severity: AuditSeverity
                switch open.risk {
                case .critical: severity = .critical
                case .high: severity = .warning
                default: severity = .notice
                }
                findings.append(AuditFinding(
                    id: "port-\(device.identityKey)-\(open.port)",
                    severity: severity,
                    title: "\(open.service) is open on \(displayName)",
                    detail: "Port \(open.port). \(PortCatalog.info(for: open.port).note)",
                    deviceID: device.identityKey,
                    port: open.port
                ))
            }

            if device.isGateway, let web = device.openPorts.first(where: { PortCatalog.webPorts.contains($0.port) || $0.port == 443 || $0.port == 8443 }) {
                findings.append(AuditFinding(
                    id: "router-admin-\(web.port)",
                    severity: .info,
                    title: "Router admin page is reachable",
                    detail: "That is normal at home. Make sure the router uses a strong password that isn't the factory default, on port \(web.port).",
                    deviceID: device.identityKey,
                    port: web.port
                ))
            }
        }

        riskyPenalty = min(riskyPenalty, riskyPenaltyCap)
        let trustPenalty = min(unconfirmed * unconfirmedPenalty, unconfirmedPenaltyCap)
        let score = max(0, min(100, 100 - riskyPenalty - trustPenalty))

        if unconfirmed == 0 {
            findings.append(AuditFinding(id: "trust-good", severity: .good, title: "Every device is confirmed", detail: "You've marked all \(devices.count) devices from this scan as known. A new arrival will stand out straight away.", deviceID: nil, port: nil))
        }
        if criticalCount + highCount + mediumCount == 0 {
            findings.append(AuditFinding(id: "ports-good", severity: .good, title: "No risky services found", detail: "None of the open ports Peek checked are on its watch list of remote access, file sharing and database services.", deviceID: nil, port: nil))
        } else if criticalCount + highCount == 0 {
            findings.append(AuditFinding(id: "ports-high-good", severity: .good, title: "No high-risk services found", detail: "Peek didn't find remote desktop, Telnet, VNC or unauthenticated databases. A few moderate services are listed above.", deviceID: nil, port: nil))
        }

        let rating: SecurityRating
        switch score {
        case 90...: rating = .secure
        case 75..<90: rating = .fair
        case 50..<75: rating = .attention
        default: rating = .atRisk
        }

        return SecurityReport(
            score: score,
            rating: rating,
            findings: findings,
            deviceCount: devices.count,
            unconfirmedCount: unconfirmed,
            exposedPortCount: criticalCount + highCount,
            criticalCount: criticalCount,
            highCount: highCount,
            mediumCount: mediumCount,
            scannedAt: scannedAt
        )
    }
}
