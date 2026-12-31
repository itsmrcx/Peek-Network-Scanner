package com.peekmyip.peek

import java.util.Date

enum class AuditSeverity(val rank: Int, val title: String) {
    good(0, "Good"), info(1, "Info"), notice(2, "Notice"), warning(3, "Warning"), critical(4, "Critical")
}

enum class SecurityRating(val title: String, val summary: String) {
    secure("Secure", "Your network looks healthy. Peek found no obvious exposures in this scan."),
    fair("Fair", "Mostly fine, with a few things worth a look."),
    attention("Needs attention", "Some devices or services deserve a closer look."),
    atRisk("At risk", "Peek found exposures that are worth fixing soon."),
    notScanned("Not scanned yet", "Scan your network to see how it looks.")
}

data class AuditFinding(val id: String, val severity: AuditSeverity, val title: String, val detail: String, val deviceId: String? = null, val port: Int? = null)

data class SecurityReport(
    val score: Int, val rating: SecurityRating, val findings: List<AuditFinding>, val deviceCount: Int,
    val unconfirmedCount: Int, val exposedPortCount: Int, val criticalCount: Int, val highCount: Int,
    val mediumCount: Int, val scannedAt: Date?
) {
    val sortedFindings: List<AuditFinding> get() = findings.sortedWith(compareByDescending<AuditFinding> { it.severity.rank }.thenBy { it.title.lowercase() })
    companion object {
        val empty = SecurityReport(0, SecurityRating.notScanned, emptyList(), 0, 0, 0, 0, 0, 0, null)
    }
}

object SecurityAudit {
    fun evaluate(devices: List<LocalDevice>, annotations: Map<String, DeviceAnnotation>, scannedAt: Date?): SecurityReport {
        if (devices.isEmpty()) return SecurityReport.empty
        val findings = ArrayList<AuditFinding>()
        var unconfirmed = 0
        var critical = 0
        var high = 0
        var medium = 0
        var riskyPenalty = 0
        for (device in devices) {
            val annotation = annotations[device.identityKey]
            val name = annotation?.userLabel ?: device.resolvedName
            if (annotation?.isTrusted != true) {
                unconfirmed++
                findings.add(AuditFinding("trust-${device.identityKey}", AuditSeverity.notice, "$name isn't confirmed", "If you recognise this device, confirm it on its page. Then any stranger that joins later stands out.", device.identityKey))
            }
            for (open in device.openPorts.sortedByDescending { it.risk.rank }) {
                when (open.risk) {
                    RiskLevel.critical -> { critical++; riskyPenalty += 14 }
                    RiskLevel.high -> { high++; riskyPenalty += 9 }
                    RiskLevel.medium -> { medium++; riskyPenalty += 3 }
                    else -> continue
                }
                val severity = when (open.risk) { RiskLevel.critical -> AuditSeverity.critical; RiskLevel.high -> AuditSeverity.warning; else -> AuditSeverity.notice }
                findings.add(AuditFinding("port-${device.identityKey}-${open.port}", severity, "${open.service} is open on $name", "Port ${open.port}. ${PortCatalog.info(open.port).note}", device.identityKey, open.port))
            }
            if (device.isGateway) {
                val web = device.openPorts.firstOrNull { it.port in PortCatalog.webPorts || it.port == 443 || it.port == 8443 }
                if (web != null) findings.add(AuditFinding("router-admin-${web.port}", AuditSeverity.info, "Router admin page is reachable", "That is normal at home. Make sure the router uses a strong password that isn't the factory default, on port ${web.port}.", device.identityKey, web.port))
            }
        }
        riskyPenalty = minOf(riskyPenalty, 50)
        val trustPenalty = minOf(unconfirmed * 5, 25)
        val score = (100 - riskyPenalty - trustPenalty).coerceIn(0, 100)
        if (unconfirmed == 0) findings.add(AuditFinding("trust-good", AuditSeverity.good, "Every device is confirmed", "You've marked all ${devices.size} devices from this scan as known. A new arrival will stand out straight away."))
        if (critical + high + medium == 0) findings.add(AuditFinding("ports-good", AuditSeverity.good, "No risky services found", "None of the open ports Peek checked are on its watch list of remote access, file sharing and database services."))
        else if (critical + high == 0) findings.add(AuditFinding("ports-high-good", AuditSeverity.good, "No high-risk services found", "Peek didn't find remote desktop, Telnet, VNC or unauthenticated databases. A few moderate services are listed above."))
        val rating = when { score >= 90 -> SecurityRating.secure; score >= 75 -> SecurityRating.fair; score >= 50 -> SecurityRating.attention; else -> SecurityRating.atRisk }
        return SecurityReport(score, rating, findings, devices.size, unconfirmed, critical + high, critical, high, medium, scannedAt)
    }
}
