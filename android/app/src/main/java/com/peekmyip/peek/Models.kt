package com.peekmyip.peek

import java.util.Date
import java.util.Locale

// MARK: - Device models (mirrors the iOS models)

enum class DeviceKind(val title: String) {
    router("Router"), phone("Phone"), tablet("Tablet"), computer("Computer"), printer("Printer"),
    tv("TV"), speaker("Speaker"), camera("Camera"), console("Console"), nas("Storage"),
    iot("Smart device"), wearable("Wearable"), unknown("Device")
}

enum class RiskLevel(val rank: Int, val title: String) {
    info(0, "Informational"), low(1, "Low"), medium(2, "Moderate"), high(3, "High"), critical(4, "Critical");
    companion object {
        fun fromName(s: String): RiskLevel = entries.firstOrNull { it.name == s } ?: info
    }
}

data class OpenPort(
    val port: Int,
    val service: String,
    val risk: RiskLevel,
    val category: PortCategory,
    val latencyMs: Double? = null,
    val banner: String? = null
)

data class AdvertisedService(val name: String, val type: String, val port: Int? = null, val txt: Map<String, String> = emptyMap()) {
    val id: String get() = "$type|$name|${port ?: 0}"
    val friendlyType: String get() = ServiceTypeNames.friendlyName(type)
}

object ServiceTypeNames {
    private val known = mapOf(
        "http" to "Web interface", "https" to "Secure web", "workstation" to "Workstation",
        "airplay" to "AirPlay", "raop" to "AirPlay audio", "googlecast" to "Google Cast",
        "ipp" to "Printer (IPP)", "printer" to "Printer", "pdl datastream" to "Printer (raw)",
        "ssh" to "SSH", "sftp ssh" to "SFTP", "smb" to "File sharing (SMB)",
        "afpovertcp" to "File sharing (AFP)", "companion link" to "Apple Continuity",
        "hap" to "HomeKit accessory", "homekit" to "HomeKit", "spotify connect" to "Spotify Connect",
        "sonos" to "Sonos", "amzn wplay" to "Amazon media", "daap" to "Music sharing",
        "rsp" to "AirPrint", "sleep proxy" to "Sleep proxy", "readable" to "Readable",
        "uscan" to "Scanner", "scanner" to "Scanner", "telnet" to "Telnet",
        "adb" to "ADB (debug bridge)", "nfs" to "NFS", "dns-sd" to "Service discovery",
        "device-info" to "Device info", "services" to "Service list", "rtsp" to "Camera (RTSP)",
        "matter" to "Matter", "esphomelib" to "ESPHome", "axis video" to "Network camera",
        "apple mobdev2" to "Apple device"
    )
    fun friendlyName(type: String): String {
        val raw = type.lowercase().replace("._tcp", "").replace("._udp", "").replace("_", " ").trim()
        if (raw.isEmpty()) return type
        return known[raw] ?: raw.split(" ").filter { it.isNotEmpty() }.joinToString(" ") { w -> w.replaceFirstChar { it.uppercase() } }
    }
    val browsedTypes: List<String> = listOf(
        "_airplay._tcp", "_raop._tcp", "_googlecast._tcp", "_spotify-connect._tcp", "_sonos._tcp",
        "_hap._tcp", "_companion-link._tcp", "_http._tcp", "_https._tcp", "_workstation._tcp",
        "_ssh._tcp", "_smb._tcp", "_afpovertcp._tcp", "_ipp._tcp", "_printer._tcp",
        "_pdl-datastream._tcp", "_scanner._tcp", "_uscan._tcp", "_amzn-wplay._tcp", "_daap._tcp",
        "_androidtvremote2._tcp", "_homekit._tcp", "_home-assistant._tcp", "_device-info._tcp",
        "_rsp._tcp", "_sftp-ssh._tcp", "_telnet._tcp", "_nfs._tcp", "_adb._tcp", "_rtsp._tcp",
        "_matter._tcp", "_esphomelib._tcp", "_axis-video._tcp", "_apple-mobdev2._tcp"
    )
}

data class LocalDevice(
    var identityKey: String,
    var ip: String,
    var mac: String? = null,
    var hostname: String? = null,
    var bonjourName: String? = null,
    var netbiosName: String? = null,
    var netbiosWorkgroup: String? = null,
    var ssdpFriendlyName: String? = null,
    var ssdpManufacturer: String? = null,
    var ssdpModel: String? = null,
    var ssdpModelNumber: String? = null,
    var ssdpUDN: String? = null,
    var ssdpServer: String? = null,
    var ssdpLocation: String? = null,
    var vendor: String? = null,
    var model: String? = null,
    var openPorts: List<OpenPort> = emptyList(),
    var services: List<AdvertisedService> = emptyList(),
    var kind: DeviceKind = DeviceKind.unknown,
    var isGateway: Boolean = false,
    var isSelf: Boolean = false,
    var isOnline: Boolean = true,
    var discoveryMethods: MutableSet<String> = mutableSetOf(),
    var rttMs: Double? = null,
    var webTitle: String? = null,
    var webServer: String? = null,
    var firstSeen: Date = Date(),
    var lastSeen: Date = Date()
) {
    val networkName: String? get() = listOf(ssdpFriendlyName, bonjourName, netbiosName, hostname, webTitle).firstNotNullOfOrNull { prettyDeviceName(it) }
    val resolvedName: String get() = networkName ?: fallbackName
    val hasFriendlyName: Boolean get() = networkName != null
    val fallbackName: String
        get() {
            if (isGateway) return "Router"
            if (isSelf) return "This Android phone"
            val typeWord = if (kind == DeviceKind.unknown) "device" else kind.title.lowercase()
            shortMakerName(makerLine)?.let { return "$it $typeWord" }
            return if (kind == DeviceKind.unknown) "Generic" else kind.title
        }
    val vendorHints: List<String?> get() = listOf(hostname, bonjourName, netbiosName, ssdpFriendlyName, ssdpServer, ssdpModel, model, webTitle, webServer)
    val makerLine: String? get() = vendor?.takeIf { it.isNotEmpty() } ?: ssdpManufacturer?.takeIf { it.isNotEmpty() } ?: MakerHints.vendor(vendorHints)
    val hostLine: String?
        get() {
            val host = prettyDeviceName(hostname) ?: return null
            val network = networkName
            if (network != null && host.equals(network, ignoreCase = true)) return null
            val bonjour = prettyDeviceName(bonjourName)
            if (bonjour != null && host.equals(bonjour, ignoreCase = true)) return null
            val ssdp = prettyDeviceName(ssdpFriendlyName)
            if (ssdp != null && host.equals(ssdp, ignoreCase = true)) return null
            return host
        }
    val modelLine: String? get() = model?.takeIf { it.isNotEmpty() } ?: ssdpModel?.takeIf { it.isNotEmpty() }
    val highestRiskPort: OpenPort? get() = openPorts.filter { it.risk.rank >= RiskLevel.medium.rank }.maxByOrNull { it.risk.rank }

    fun refreshIdentity() {
        identityKey = if (!mac.isNullOrEmpty()) "mac:${mac!!.uppercase()}" else "ip:$ip"
    }

    companion object {
        fun prettyDeviceName(raw: String?): String? {
            if (raw == null) return null
            var text = raw.trim { it.isWhitespace() }.split(Regex("\\s+")).joinToString(" ")
            text = text.trim('"', '\'', '“', '”', '‘', '’', ' ')
            if (text.isEmpty()) return null
            val lower = text.lowercase()
            val placeholders = setOf("unknown", "unknown device", "unknown host", "unnamed", "unnamed device", "none", "n/a", "null", "localhost", "login", "log in", "sign in", "web interface", "index of /")
            if (lower in placeholders) return null
            for (suffix in listOf(".localdomain", ".home.arpa", ".local", ".lan", ".home")) {
                if (lower.endsWith(suffix) && text.length > suffix.length + 1) { text = text.dropLast(suffix.length); break }
            }
            text = text.trim(' ', '.', '-', '_')
            if (text.length !in 2..64) return null
            if (IPv4Address.parse(text) != null) return null
            val compact = text.replace(":", "").replace("-", "")
            if (compact.length == 12 && compact.all { it.isDigit() || it.lowercaseChar() in 'a'..'f' }) return null
            if (text.contains(":")) {
                val parts = text.split(":")
                if (parts.size >= 4 && parts.all { it.length in 1..4 && it.all { c -> c.isDigit() || c.lowercaseChar() in 'a'..'f' } }) return null
            }
            return text
        }
        fun shortMakerName(raw: String?): String? {
            if (raw == null) return null
            val lower = raw.lowercase()
            val known = listOf(
                "hewlett" to "HP", "hp inc" to "HP", "seiko epson" to "Epson", "texas instruments" to "Texas Instruments",
                "raspberry pi" to "Raspberry Pi", "tp-link" to "TP-Link", "d-link" to "D-Link", "ubiquiti" to "Ubiquiti",
                "netgear" to "NETGEAR", "espressif" to "Espressif", "samsung" to "Samsung", "xiaomi" to "Xiaomi",
                "huawei" to "Huawei", "oneplus" to "OnePlus", "motorola" to "Motorola", "google" to "Google",
                "amazon" to "Amazon", "apple" to "Apple", "sonos" to "Sonos", "intel" to "Intel", "dell" to "Dell",
                "lenovo" to "Lenovo", "microsoft" to "Microsoft", "nintendo" to "Nintendo", "tesla" to "Tesla",
                "canon" to "Canon", "epson" to "Epson", "brother" to "Brother", "synology" to "Synology",
                "qnap" to "QNAP", "cisco" to "Cisco", "asus" to "ASUS", "philips" to "Philips", "signify" to "Philips",
                "ikea" to "IKEA", "tuya" to "Tuya", "shelly" to "Shelly", "honor" to "Honor", "oppo" to "OPPO",
                "vivo" to "vivo", "realme" to "realme", "sony" to "Sony", "lg electronics" to "LG", "tcl" to "TCL",
                "vizio" to "Vizio", "hisense" to "Hisense", "roku" to "Roku", "bose" to "Bose", "garmin" to "Garmin",
                "fitbit" to "Fitbit", "ring" to "Ring", "nest" to "Nest", "dyson" to "Dyson", "irobot" to "iRobot"
            )
            for ((needle, label) in known) if (lower.contains(needle)) return label
            val stop = setOf("inc", "inc.", "corp", "corp.", "corporation", "co", "co.", "ltd", "ltd.", "llc", "limited", "gmbh", "ag", "s.a.", "sa")
            val first = raw.split(Regex("[ ,\\t\\n]+")).firstOrNull { it.isNotEmpty() && it.lowercase() !in stop } ?: return null
            if (first.length < 2) return null
            return if (first.length > 16) first.take(15) + "…" else first
        }
    }
}

data class DeviceAnnotation(
    var key: String,
    var userLabel: String? = null,
    var isTrusted: Boolean = false,
    var isFavorite: Boolean = false,
    var notes: String = "",
    var ip: String = "",
    var mac: String? = null,
    var lastKnownName: String? = null,
    var kind: DeviceKind = DeviceKind.unknown,
    var vendor: String? = null,
    var model: String? = null,
    var firstSeen: Date = Date(),
    var lastSeen: Date = Date(),
    var timesSeen: Int = 1,
    var lastOpenPorts: List<OpenPort> = emptyList(),
    var lastNetwork: String? = null
)

data class NetworkContext(
    var interfaceName: String? = null,
    var localIP: String? = null,
    var netmask: String? = null,
    var broadcast: String? = null,
    var prefixLength: Int? = null,
    var gateway: String? = null,
    var dnsServers: List<String> = emptyList(),
    var hostname: String? = null,
    var isWiFi: Boolean = false,
    var cidr: String? = null
) {
    val isConnected: Boolean get() = localIP != null
    val networkKey: String? get() = cidr?.takeIf { it.isNotEmpty() }?.let { "$it|${gateway ?: "-"}" }
}

data class WiFiLink(var ssid: String, var bssid: String? = null, var rssiDbm: Int? = null, var isSecure: Boolean? = null, var signalStrength: Double? = null)
sealed class WiFiInfoState {
    object Unknown : WiFiInfoState()
    data class Loaded(val link: WiFiLink) : WiFiInfoState()
    data class Limited(val ip: String) : WiFiInfoState()
    object LocationDenied : WiFiInfoState()
    object Restricted : WiFiInfoState()
    data class Unavailable(val message: String) : WiFiInfoState()
}

enum class BleKind(val title: String) {
    headphones("Headphones"), speaker("Speaker"), watch("Watch"), phone("Phone"), computer("Computer"),
    tv("TV"), tracker("Tracker"), car("Car"), keyboard("Keyboard or mouse"), health("Health sensor"),
    beacon("Beacon"), appliance("Smart device"), unknown("Bluetooth device")
}

data class BleDevice(
    val id: String,
    var name: String? = null,
    var rssi: Int = 0,
    var smoothedRssi: Double = 0.0,
    var txPower: Int? = null,
    var connectable: Boolean? = null,
    var serviceUuids: List<String> = emptyList(),
    var manufacturerData: ByteArray? = null,
    var serviceData: Map<String, ByteArray> = emptyMap(),
    var firstSeen: Date = Date(),
    var lastSeen: Date = Date(),
    var sightings: Int = 0,
    var minRssi: Int = 0,
    var maxRssi: Int = 0,
    var rssiHistory: List<Int> = emptyList(),
    var kind: BleKind = BleKind.unknown,
    var isFavorite: Boolean = false
) {
    val estimatedDistanceMeters: Double get() = BleSignal.estimatedDistance(smoothedRssi, txPower)
    val proximity: String get() = BleSignal.proximityLabel(estimatedDistanceMeters)
    val signalBars: Int get() = BleSignal.bars(smoothedRssi)
    val signalQuality: String get() = BleSignal.qualityLabel(smoothedRssi)
    val displayName: String get() = name?.takeIf { it.isNotEmpty() } ?: "Unnamed device"
    val companyName: String? get() = BleSignal.companyName(manufacturerData)
}

data class ScanProgress(val fraction: Double, val phase: String, val detail: String? = null)

object Formatters {
    fun relativeTime(date: Date, now: Date = Date()): String {
        val seconds = ((now.time - date.time) / 1000).coerceAtLeast(0)
        if (seconds < 45) return "just now"
        if (seconds < 90) return "a minute ago"
        val minutes = seconds / 60
        if (minutes < 60) return "$minutes min ago"
        val hours = minutes / 60
        if (hours < 24) return if (hours == 1L) "1 hour ago" else "$hours hours ago"
        val days = hours / 24
        if (days == 1L) return "yesterday"
        if (days < 30) return "$days days ago"
        return java.text.SimpleDateFormat("d MMM yyyy", Locale.US).format(date)
    }
    fun milliseconds(value: Double?): String = when { value == null -> "Not measured"; value < 10 -> String.format(Locale.US, "%.1f ms", value); else -> String.format(Locale.US, "%.0f ms", value) }
    fun latencyShort(value: Double?): String = when { value == null -> "n/a"; value < 10 -> String.format(Locale.US, "%.1f ms", value); else -> String.format(Locale.US, "%.0f ms", value) }
    fun rssi(value: Int?): String = value?.let { "$it dBm" } ?: "Not available"
    fun mbits(value: Double): String = when { value >= 100 -> String.format(Locale.US, "%.0f", value); value >= 10 -> String.format(Locale.US, "%.1f", value); else -> String.format(Locale.US, "%.2f", value) }
    fun clockTime(date: Date?): String = date?.let { java.text.SimpleDateFormat("HH:mm", Locale.US).format(it) } ?: "Never"
    fun dayAndTime(date: Date): String = java.text.SimpleDateFormat("d MMM yyyy, HH:mm", Locale.US).format(date)
}

val DeviceKind.symbolName: String
    get() = when (this) {
        DeviceKind.router -> "wifi.router"; DeviceKind.phone -> "iphone"; DeviceKind.tablet -> "ipad"
        DeviceKind.computer -> "laptopcomputer"; DeviceKind.printer -> "printer"; DeviceKind.tv -> "tv"
        DeviceKind.speaker -> "hifispeaker"; DeviceKind.camera -> "video"; DeviceKind.console -> "gamecontroller"
        DeviceKind.nas -> "externaldrive.connected.to.line.below"; DeviceKind.iot -> "lightbulb"
        DeviceKind.wearable -> "applewatch"; DeviceKind.unknown -> "questionmark.circle"
    }

val BleKind.symbolName: String
    get() = when (this) {
        BleKind.headphones -> "headphones"; BleKind.speaker -> "hifispeaker"; BleKind.watch -> "applewatch"
        BleKind.phone -> "iphone"; BleKind.computer -> "laptopcomputer"; BleKind.tv -> "tv"
        BleKind.tracker -> "airtag"; BleKind.car -> "car"; BleKind.keyboard -> "keyboard"
        BleKind.health -> "heart"; BleKind.beacon -> "dot.radiowaves.left.and.right"
        BleKind.appliance -> "lightbulb"; BleKind.unknown -> "antenna.radiowaves.left.and.right"
    }

val PortCategory.symbolName: String
    get() = when (this) {
        PortCategory.web -> "wifi"; PortCategory.remoteAccess -> "lock.open.fill"
        PortCategory.fileSharing -> "externaldrive.connected.to.line.below"; PortCategory.media -> "hifispeaker"
        PortCategory.printing -> "printer"; PortCategory.mail -> "info.circle.fill"
        PortCategory.database -> "externaldrive.connected.to.line.below"; PortCategory.infrastructure -> "wifi.router"
        PortCategory.iot -> "lightbulb"; PortCategory.apple -> "laptopcomputer"; PortCategory.other -> "questionmark.circle"
    }
