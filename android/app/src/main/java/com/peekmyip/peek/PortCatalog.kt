package com.peekmyip.peek

enum class PortCategory(val title: String) {
    web("Web"), remoteAccess("Remote access"), fileSharing("File sharing"), media("Media"),
    printing("Printing"), mail("Mail"), database("Database"), infrastructure("Network service"),
    iot("Smart home"), apple("Apple"), other("Other")
}

data class PortInfo(val port: Int, val service: String, val risk: RiskLevel, val category: PortCategory, val note: String)

enum class BannerKind { http, rtsp, line, telnet, none }

object PortCatalog {
    val all: List<PortInfo> = listOf(
        PortInfo(21, "FTP", RiskLevel.high, PortCategory.fileSharing, "File transfers with no encryption; usernames and passwords travel in clear text.") ,
        PortInfo(22, "SSH", RiskLevel.low, PortCategory.remoteAccess, "Encrypted remote command line. Safe when it uses keys or strong passwords and is kept up to date.") ,
        PortInfo(23, "Telnet", RiskLevel.critical, PortCategory.remoteAccess, "Unencrypted remote login. Passwords can be read by anyone on the network.") ,
        PortInfo(25, "SMTP", RiskLevel.low, PortCategory.mail, "Mail transfer between servers.") ,
        PortInfo(53, "DNS", RiskLevel.info, PortCategory.infrastructure, "Resolves domain names to addresses.") ,
        PortInfo(80, "HTTP", RiskLevel.info, PortCategory.web, "Unencrypted web interface.") ,
        PortInfo(110, "POP3", RiskLevel.medium, PortCategory.mail, "Mail retrieval without encryption.") ,
        PortInfo(111, "rpcbind", RiskLevel.medium, PortCategory.infrastructure, "Helps services find each other; can expose more services than intended.") ,
        PortInfo(135, "MSRPC", RiskLevel.medium, PortCategory.remoteAccess, "Windows remote procedure calls; normally blocked at the router.") ,
        PortInfo(137, "NetBIOS Name", RiskLevel.info, PortCategory.fileSharing, "NetBIOS name service.") ,
        PortInfo(138, "NetBIOS Datagram", RiskLevel.info, PortCategory.fileSharing, "NetBIOS datagram service.") ,
        PortInfo(139, "NetBIOS Session", RiskLevel.medium, PortCategory.fileSharing, "Legacy Windows file and printer sharing.") ,
        PortInfo(143, "IMAP", RiskLevel.medium, PortCategory.mail, "Mail access without encryption.") ,
        PortInfo(161, "SNMP", RiskLevel.medium, PortCategory.infrastructure, "Device management protocol (UDP).") ,
        PortInfo(389, "LDAP", RiskLevel.medium, PortCategory.infrastructure, "Directory service without encryption.") ,
        PortInfo(443, "HTTPS", RiskLevel.low, PortCategory.web, "Encrypted web interface.") ,
        PortInfo(445, "SMB", RiskLevel.medium, PortCategory.fileSharing, "Windows file sharing. Normal on a trusted home network; keep it off the internet.") ,
        PortInfo(515, "LPD", RiskLevel.low, PortCategory.printing, "Line printer daemon for network printers.") ,
        PortInfo(548, "AFP", RiskLevel.medium, PortCategory.fileSharing, "Apple Filing Protocol for file sharing.") ,
        PortInfo(554, "RTSP", RiskLevel.high, PortCategory.media, "Streaming cameras often use this. Some camera streams can be watched without a password.") ,
        PortInfo(587, "SMTP Submission", RiskLevel.low, PortCategory.mail, "Mail sending by users.") ,
        PortInfo(631, "IPP", RiskLevel.low, PortCategory.printing, "Internet Printing Protocol, common on modern printers.") ,
        PortInfo(993, "IMAPS", RiskLevel.low, PortCategory.mail, "Encrypted mail access.") ,
        PortInfo(995, "POP3S", RiskLevel.low, PortCategory.mail, "Encrypted mail retrieval.") ,
        PortInfo(1433, "Microsoft SQL", RiskLevel.medium, PortCategory.database, "Database server reachable from the network.") ,
        PortInfo(1521, "Oracle DB", RiskLevel.medium, PortCategory.database, "Database server reachable from the network.") ,
        PortInfo(1883, "MQTT", RiskLevel.medium, PortCategory.iot, "Smart home messaging. Often allows anonymous connections unless configured.") ,
        PortInfo(1900, "SSDP", RiskLevel.info, PortCategory.media, "Universal Plug and Play discovery.") ,
        PortInfo(2049, "NFS", RiskLevel.high, PortCategory.fileSharing, "Network file system; shares are often mounted without a password.") ,
        PortInfo(3306, "MySQL", RiskLevel.medium, PortCategory.database, "Database server reachable from the network.") ,
        PortInfo(3389, "RDP", RiskLevel.high, PortCategory.remoteAccess, "Windows Remote Desktop. Should not be reachable from the internet.") ,
        PortInfo(5000, "UPnP / HTTP", RiskLevel.low, PortCategory.web, "Web interface or UPnP service.") ,
        PortInfo(5060, "SIP", RiskLevel.medium, PortCategory.media, "Internet telephony signalling.") ,
        PortInfo(5353, "mDNS", RiskLevel.info, PortCategory.infrastructure, "Bonjour service discovery.") ,
        PortInfo(5357, "WSD", RiskLevel.low, PortCategory.printing, "Web Services for Devices, used by printers and scanners.") ,
        PortInfo(5432, "PostgreSQL", RiskLevel.medium, PortCategory.database, "Database server reachable from the network.") ,
        PortInfo(5555, "ADB", RiskLevel.high, PortCategory.remoteAccess, "Android debugging bridge. Anyone on the network may control the device when enabled.") ,
        PortInfo(5900, "VNC", RiskLevel.high, PortCategory.remoteAccess, "Remote desktop. Often has weak or no authentication.") ,
        PortInfo(6379, "Redis", RiskLevel.high, PortCategory.database, "In-memory database that is unauthenticated by default.") ,
        PortInfo(7000, "AirPlay", RiskLevel.low, PortCategory.media, "AirPlay media receiver.") ,
        PortInfo(7547, "TR-069", RiskLevel.high, PortCategory.remoteAccess, "ISP remote management of routers. Should only be reachable from the ISP side.") ,
        PortInfo(8000, "HTTP-alt", RiskLevel.low, PortCategory.web, "Alternative web server port.") ,
        PortInfo(8008, "Chromecast", RiskLevel.low, PortCategory.media, "Cast device web service.") ,
        PortInfo(8009, "Chromecast", RiskLevel.low, PortCategory.media, "Cast device control channel.") ,
        PortInfo(8080, "HTTP-alt", RiskLevel.low, PortCategory.web, "Alternative web server port.") ,
        PortInfo(8443, "HTTPS-alt", RiskLevel.low, PortCategory.web, "Alternative encrypted web port.") ,
        PortInfo(8888, "HTTP-alt", RiskLevel.low, PortCategory.web, "Alternative web server port.") ,
        PortInfo(9000, "HTTP-alt", RiskLevel.low, PortCategory.web, "Alternative web server port.") ,
        PortInfo(9090, "HTTP-alt", RiskLevel.low, PortCategory.web, "Alternative web server port, often used by dashboards.") ,
        PortInfo(9100, "RAW Print", RiskLevel.low, PortCategory.printing, "Raw printing port (JetDirect).") ,
        PortInfo(9200, "Elasticsearch", RiskLevel.high, PortCategory.database, "Search database that was historically unauthenticated by default.") ,
        PortInfo(11211, "Memcached", RiskLevel.high, PortCategory.database, "Caching service with no authentication by default.") ,
        PortInfo(27017, "MongoDB", RiskLevel.high, PortCategory.database, "Database server that may accept connections without a password.") ,
        PortInfo(49152, "UPnP", RiskLevel.info, PortCategory.iot, "Universal Plug and Play control port.") ,
        PortInfo(62078, "Apple Lockdown", RiskLevel.info, PortCategory.apple, "Used by iPhone and iPad pairing and syncing.")
    )
    private val byPort = all.associateBy { it.port }
    fun info(port: Int): PortInfo = byPort[port] ?: PortInfo(port, "TCP $port", RiskLevel.low, PortCategory.other, "Open TCP port without a well-known service name.")

    val discoveryPorts: List<Int> = listOf(
        80, 443, 22, 445, 139, 53, 554, 8008, 8009, 7000, 62078, 5000, 3389,
        8080, 8443, 5357, 1883, 81, 9000
    )
    val detailedPorts: List<Int> = all.map { it.port } + listOf(3000, 4443, 5001, 8001, 8081, 8088, 8090, 8181, 8848, 9443)
    val webPorts: Set<Int> = setOf(80, 631, 8000, 8008, 8080, 8081, 8088, 8888, 9000, 9090, 5000)
    fun bannerKind(port: Int): BannerKind = when (port) {
        80, 631, 8000, 8008, 8080, 8081, 8088, 8888, 9000, 9090, 5000 -> BannerKind.http
        22, 21, 25, 587, 110, 143, 5900 -> BannerKind.line
        554 -> BannerKind.rtsp
        23 -> BannerKind.telnet
        else -> BannerKind.none
    }
}
