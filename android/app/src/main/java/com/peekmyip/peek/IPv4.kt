package com.peekmyip.peek

import kotlin.math.pow
import kotlin.math.roundToInt

/** A small, dependency-free IPv4 helper used for subnet maths and scanning. */
data class IPv4Address(val raw: Long) : Comparable<IPv4Address> {
    val string: String
        get() = "${(raw shr 24) and 255}.${(raw shr 16) and 255}.${(raw shr 8) and 255}.${raw and 255}"
    override fun toString(): String = string
    override fun compareTo(other: IPv4Address): Int = raw.compareTo(other.raw)

    companion object {
        fun parse(text: String): IPv4Address? {
            val parts = text.trim().split(".")
            if (parts.size != 4) return null
            var value = 0L
            for (part in parts) {
                if (part.isEmpty() || part.length > 3) return null
                if (part.length > 1 && part.startsWith("0")) return null
                val octet = part.toIntOrNull() ?: return null
                if (octet !in 0..255) return null
                value = (value shl 8) or octet.toLong()
            }
            return IPv4Address(value)
        }
        fun fromInt(value: Int): IPv4Address = IPv4Address(value.toLong() and 0xFFFFFFFFL)
    }
}

data class IPv4Subnet(val address: IPv4Address, val prefix: Int) {
    val maskRaw: Long get() = if (prefix <= 0) 0 else if (prefix >= 32) 0xFFFFFFFFL else (0xFFFFFFFFL shl (32 - prefix)) and 0xFFFFFFFFL
    val networkRaw: Long get() = address.raw and maskRaw
    val broadcastRaw: Long get() = networkRaw or (maskRaw.inv() and 0xFFFFFFFFL)
    val mask: IPv4Address get() = IPv4Address(maskRaw)
    val networkAddress: IPv4Address get() = IPv4Address(networkRaw)
    val broadcastAddress: IPv4Address get() = IPv4Address(broadcastRaw)
    val cidrLabel: String get() = "${networkAddress.string}/$prefix"
    val usableHostCount: Int get() = when (prefix) { 32 -> 1; 31 -> 2; else -> (broadcastRaw - networkRaw - 1).toInt() }
    fun contains(other: IPv4Address): Boolean = (other.raw and maskRaw) == networkRaw
    fun allHosts(limit: Int = 2048): List<IPv4Address> {
        if (prefix == 32) return listOf(address)
        if (prefix == 31) return listOf(IPv4Address(networkRaw), IPv4Address(broadcastRaw))
        val count = usableHostCount
        if (count <= 0 || count > limit) return emptyList()
        val list = ArrayList<IPv4Address>(count)
        var current = networkRaw + 1
        val last = broadcastRaw - 1
        while (current <= last) { list.add(IPv4Address(current)); current++ }
        return list
    }
    fun scanAddresses(limit: Int = 1022): List<IPv4Address> {
        if (usableHostCount <= limit && prefix < 31) { val hosts = allHosts(limit); if (hosts.isNotEmpty()) return hosts }
        val slice = IPv4Subnet(address, maxOf(prefix, 24))
        return slice.allHosts(limit)
    }
    companion object {
        fun from(address: IPv4Address, netmask: IPv4Address): IPv4Subnet? {
            val inverted = netmask.raw.inv() and 0xFFFFFFFFL
            if ((inverted and ((inverted + 1) and 0xFFFFFFFFL)) != 0L) return null
            return IPv4Subnet(address, java.lang.Long.bitCount(netmask.raw))
        }
        fun fromPrefix(address: IPv4Address, prefix: Int): IPv4Subnet? = if (prefix in 0..32) IPv4Subnet(address, prefix) else null
    }
}

object OUILookup {
    private val vendors: Map<String, String> by lazy {
        val table = HashMap<String, String>(18000)
        for (line in CatalogData.OUI_BLOB.lines()) {
            val bar = line.indexOf('|')
            if (bar <= 0) continue
            val vendor = line.substring(0, bar)
            for (prefix in line.substring(bar + 1).split(',')) if (prefix.isNotBlank()) table[prefix.trim().uppercase()] = vendor
        }
        table
    }
    fun prefix(mac: String): String? {
        val hex = mac.uppercase().filter { it.isDigit() || it.lowercaseChar() in 'a'..'f' }
        return if (hex.length >= 6) hex.take(6) else null
    }
    fun vendor(mac: String): String? = prefix(mac)?.let { vendors[it] }
}

object MakerHints {
    fun vendor(hints: List<String?>): String? {
        for (raw in hints) {
            if (raw.isNullOrEmpty()) continue
            val text = raw.lowercase()
            if (isRaspberryPi(text)) return "Raspberry Pi"
            if (isEspressif(text)) return "Espressif"
        }
        return null
    }
    private fun tokens(text: String) = text.split(Regex("[^a-z0-9]+")).filter { it.isNotEmpty() }
    private fun isRaspberryPi(text: String): Boolean {
        if (text.contains("raspberry pi") || text.contains("raspberrypi") || text.contains("raspbian")) return true
        return tokens(text).any { it.startsWith("rpi") && it.length <= 12 }
    }
    private fun isEspressif(text: String): Boolean {
        if (text.contains("espressif") || text.contains("esp32") || text.contains("esp8266") || text.contains("esphome") || text.contains("tasmota")) return true
        return tokens(text).any { t ->
            t == "esp" || (t.startsWith("esp") && t.drop(3).let { rest -> (rest.isNotEmpty() && rest.all { it.isDigit() }) || rest.startsWith("32") || rest.startsWith("8266") })
        }
    }
}

object DeviceClassifier {
    fun classify(device: LocalDevice): DeviceKind {
        if (device.isGateway) return DeviceKind.router
        if (device.isSelf) return DeviceKind.phone
        val serviceNames = device.services.map { it.name }
        val nameBlob = (listOf(device.ssdpFriendlyName, device.bonjourName, device.netbiosName, device.hostname, device.model, device.ssdpModel, device.ssdpModelNumber) + serviceNames)
            .filterNotNull().joinToString(" ").lowercase()
        val vendor = (device.vendor ?: device.ssdpManufacturer ?: "").lowercase()
        val ports = device.openPorts.map { it.port }.toSet()
        val types = device.services.map { it.type.lowercase() }
        fun hasType(needle: String) = types.any { it.contains(needle) }
        if (hasType("_ipp") || hasType("_printer") || hasType("_pdl-datastream") || hasType("_uscan") || hasType("_scanner") || ports.any { it in setOf(631, 515, 5357, 9100) }) return DeviceKind.printer
        if (hasType("_hap") || hasType("_homekit") || hasType("_home-assistant")) return DeviceKind.iot
        if (hasType("_googlecast") || hasType("_androidtvremote2") || (8008 in ports && 8009 in ports)) {
            return if (listOf("tv", "chromecast", "shield", "box", "display", "screen").any { nameBlob.contains(it) }) DeviceKind.tv else DeviceKind.speaker
        }
        if (hasType("_sonos") || hasType("_spotify-connect") || hasType("_raop") || hasType("_daap") || hasType("_amzn-wplay")) {
            if (listOf("tv", "fire", "cube", "stick", "display", "bravia", "screen").any { nameBlob.contains(it) }) return DeviceKind.tv
            if (hasType("_sonos") || hasType("_raop") || hasType("_daap") || hasType("_amzn-wplay")) return DeviceKind.speaker
        }
        if (hasType("_airplay") && !hasType("_companion-link")) return DeviceKind.tv
        if (554 in ports || hasType("_rtsp")) return DeviceKind.camera
        if (1883 in ports || (!hasType("_ssh") && ports.none { it in setOf(22, 445, 139) } && isIoT(vendor, nameBlob))) return DeviceKind.iot
        val rules = listOf(
            DeviceKind.camera to listOf("camera", "cam-", "ipcam", "doorbell", "webcam", "hikvision", "dahua", "reolink", "ezviz", "arlo", "wyze cam", "nest cam", "axis "),
            DeviceKind.printer to listOf("printer", "laserjet", "deskjet", "officejet", "envy", "pixma", "ecotank", "workforce", "laser", "imagerunner", "imageclass", "epson", "brother", "canon", "lexmark", "xerox", "kyocera", "ricoh"),
            DeviceKind.router to listOf("router", "gateway", "fritz", "openwrt", "access point", "accesspoint", "unifi", "deco", "orbi", "eero", "mesh", "mikrotik", "edgeswitch", "udm", "amplifi", "repeater", "extender"),
            DeviceKind.console to listOf("xbox", "playstation", "ps4", "ps5", "nintendo", "switch", "steam deck", "valve"),
            DeviceKind.nas to listOf("nas", "diskstation", "synology", "qnap", "readynas", "my cloud", "wd cloud", "terastation", "fileserver"),
            DeviceKind.tv to listOf("apple-tv", "appletv", "apple tv", "smart tv", "android tv", "google tv", "chromecast", "roku", "bravia", "fire tv", "firetv", "hisense", "vizio", "samsung tv", "lg tv", "电视机", "television", "projector", "shield android"),
            DeviceKind.speaker to listOf("homepod", "sonos", "speaker", "soundbar", "echo", "alexa", "airplay", "audio", "receiver", "harman", "bose", "devialet", "music"),
            DeviceKind.wearable to listOf("watch", "fitbit", "garmin", "withings", "band", "ring", "oura"),
            DeviceKind.tablet to listOf("ipad", "galaxy tab", "galaxy-tab", "pixel tablet", "tablet", "matepad", "lenovo tab", "tab-s", "tab s"),
            DeviceKind.phone to listOf("iphone", "galaxy", "pixel", "android", "oneplus", "xiaomi", "redmi", "poco", "huawei", "honor", "oppo", "vivo", "realme", "motorola", "moto ", "nothing phone", "phone"),
            DeviceKind.computer to listOf("macbook", "imac", "mac mini", "mac-mini", "macmini", "mac studio", "mac pro", "macintosh", "laptop", "desktop", "windows", "workstation", "thinkpad", "ideapad", "surface", "pc-", "linux", "ubuntu", "debian", "fedora", "raspberry", "raspberrypi", "steamdeck", "notebook")
        )
        for ((kind, words) in rules) if (words.any { nameBlob.contains(it) }) return kind
        if (listOf("hikvision", "dahua", "ezviz", "reolink", "arlo", "wyze").any { vendor.contains(it) }) return DeviceKind.camera
        if (listOf("canon", "epson", "brother", "lexmark", "xerox", "kyocera", "ricoh", "seiko epson").any { vendor.contains(it) } || vendor == "hp") return DeviceKind.printer
        if (listOf("ubiquiti", "mikrotik", "tp-link", "netgear", "avm", "sagemcom", "zyxel", "cisco", "ruckus", "aruba", "juniper", "extreme networks", "cambium", "mercusys", "tenda", "d-link", "asus").any { vendor.contains(it) }) return if (device.services.isEmpty()) DeviceKind.router else DeviceKind.iot
        if (vendor.contains("nintendo") || vendor.contains("valve")) return DeviceKind.console
        if (listOf("sonos", "bose", "harman", "bang & olufsen", "devialet", "sennheiser").any { vendor.contains(it) } || vendor == "jbl") return DeviceKind.speaker
        if (listOf("roku", "vizio", "hisense").any { vendor.contains(it) } || vendor == "tcl") return DeviceKind.tv
        if (listOf("synology", "qnap", "buffalo", "western digital", "seagate").any { vendor.contains(it) }) return DeviceKind.nas
        if (listOf("garmin", "fitbit", "withings", "peloton").any { vendor.contains(it) }) return DeviceKind.wearable
        if (vendor.contains("raspberry pi")) return DeviceKind.computer
        if (isIoT(vendor, nameBlob)) return DeviceKind.iot
        if (vendor.contains("apple")) return when { 62078 in ports -> DeviceKind.phone; 7000 in ports || hasType("_airplay") -> DeviceKind.tv; else -> DeviceKind.computer }
        if (vendor.contains("google")) return if (8008 in ports) DeviceKind.speaker else DeviceKind.iot
        if (vendor.contains("amazon")) return DeviceKind.speaker
        if (vendor.contains("ring") || vendor.contains("nest")) return DeviceKind.camera
        if (vendor.contains("tesla")) return DeviceKind.iot
        if (listOf("samsung", "xiaomi", "huawei", "oneplus", "oppo", "vivo", "realme", "motorola").any { vendor.contains(it) }) return DeviceKind.phone
        if (listOf("intel", "dell", "lenovo", "microsoft", "nvidia", "framework").any { vendor.contains(it) }) return DeviceKind.computer
        if (3389 in ports) return DeviceKind.computer
        if (62078 in ports) return DeviceKind.phone
        if (548 in ports || (445 in ports && 139 in ports && 22 in ports)) return DeviceKind.nas
        if (445 in ports && ports.any { it == 139 || it == 135 }) return DeviceKind.computer
        if (7000 in ports || 8009 in ports) return DeviceKind.tv
        if (22 in ports) return DeviceKind.computer
        return DeviceKind.unknown
    }
    private fun isIoT(vendor: String, name: String): Boolean {
        val vendorHints = listOf("espressif", "tuya", "shelly", "aqara", "signify", "philips hue", "ikea", "nanoleaf", "smartthings", "ecobee", "simplisafe", "meross", "chamberlain", "kwikset", "august", "tesla", "dji", "gopro", "dyson", "irobot", "roborock", "sharkninja", "bosch", "schneider", "siemens")
        if (vendorHints.any { vendor.contains(it) }) return true
        val nameHints = listOf("bulb", "light", "plug", "socket", "thermostat", "sensor", "hue", "shelly", "tapo", "kasa", "meross", "tuya", "homekit", "home assistant", "esphome", "tasmota", "sonoff", "vacuum", "roborock", "roomba", "smartthings", "ecobee", "myq", "august", "dyson", "tesla", "gopro", "dji")
        return nameHints.any { name.contains(it) }
    }
}

object BleSignal {
    fun bars(rssi: Double): Int = if (rssi >= -55) 4 else if (rssi >= -67) 3 else if (rssi >= -80) 2 else 1
    fun qualityLabel(rssi: Double): String = when (bars(rssi)) { 4 -> "Excellent"; 3 -> "Good"; 2 -> "Fair"; else -> "Weak" }
    fun estimatedDistance(rssi: Double, txPower: Int?): Double {
        val tx = (txPower ?: -59).toDouble()
        val clamped = rssi.coerceIn(-100.0, -30.0)
        return 10.0.pow((tx - clamped) / 20.0).coerceIn(0.1, 200.0)
    }
    fun proximityLabel(meters: Double): String = when { meters < 1 -> "Right here"; meters < 3 -> "Nearby"; meters < 10 -> "In the room"; else -> "Further away" }
    fun distanceLabel(meters: Double): String = when { meters < 1 -> "Under 1 m"; meters < 10 -> String.format(java.util.Locale.US, "About %.1f m", meters); else -> String.format(java.util.Locale.US, "About %.0f m", meters) }
    fun smoothed(previous: Double, newRssi: Int, previousSightings: Int): Double = if (previousSightings <= 0) newRssi.toDouble() else previous * 0.7 + newRssi * 0.3
    fun formattedRssi(rssi: Int): String = "$rssi dBm"

    private const val BASE_SUFFIX = "-0000-1000-8000-00805F9B34FB"
    fun canonicalUuid(raw: String): String {
        var upper = raw.trim().uppercase()
        if (upper.startsWith("0X")) upper = upper.drop(2)
        val hex = upper.filter { it.isDigit() || it.lowercaseChar() in 'a'..'f' }
        if (upper.contains("-")) return upper
        if (hex.length == 4) return "0000$hex$BASE_SUFFIX"
        if (hex.length == 8) return "$hex$BASE_SUFFIX"
        if (hex.length == 32) return "${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-${hex.substring(16,20)}-${hex.substring(20,32)}"
        return upper
    }
    fun shortUuid(raw: String): String {
        val canonical = canonicalUuid(raw)
        if (canonical.endsWith(BASE_SUFFIX) && canonical.startsWith("0000")) return canonical.substring(4, 8)
        return canonical.substringBefore("-")
    }
    private val serviceNames: Map<Long, String> by lazy { CatalogData.BLE_SERVICES.mapKeys { it.key.toLong() } }
    fun serviceName(rawUuid: String): String? {
        val canonical = canonicalUuid(rawUuid)
        val short = shortUuid(rawUuid)
        CatalogData.BLE_CUSTOM_SERVICES[short]?.let { return it }
        CatalogData.BLE_CUSTOM_SERVICES[canonical]?.let { return it }
        if (canonical.endsWith(BASE_SUFFIX)) {
            val value = short.toLongOrNull(16) ?: return null
            serviceNames[value]?.let { return it }
            if (value >= 0xFE00) return "Vendor-specific service"
        }
        return null
    }
    fun serviceDisplayName(rawUuid: String): String {
        val canonical = canonicalUuid(rawUuid)
        if (serviceName(rawUuid) != null) return serviceName(rawUuid)!!
        return if (canonical.endsWith(BASE_SUFFIX)) "Service 0x${shortUuid(rawUuid)}" else canonical
    }
    fun hexString(data: ByteArray, separator: String = " "): String = data.joinToString(separator) { String.format("%02X", it) }
    private val companyNames: Map<Int, String> by lazy {
        val map = HashMap<Int, String>(4200)
        for (line in CatalogData.BLE_COMPANY_BLOB.lines()) {
            val bar = line.indexOf('|')
            if (bar > 0) line.substring(0, bar).removePrefix("0x").toIntOrNull(16)?.let { map[it] = line.substring(bar + 1) }
        }
        map
    }
    fun companyName(data: ByteArray?): String? {
        if (data == null || data.size < 2) return null
        val id = (data[0].toInt() and 0xFF) or ((data[1].toInt() and 0xFF) shl 8)
        return companyNames[id]
    }
    fun companyId(data: ByteArray?): Int? = if (data == null || data.size < 2) null else (data[0].toInt() and 0xFF) or ((data[1].toInt() and 0xFF) shl 8)
    fun classify(name: String?, serviceUuids: List<String>): BleKind {
        val lower = (name ?: "").lowercase()
        val shorts = serviceUuids.map { shortUuid(it) }.toSet()
        if (shorts.any { it in setOf("180D", "1809", "181D", "1816", "1814", "1818", "181C", "1826") }) return BleKind.health
        if ("1812" in shorts) return BleKind.keyboard
        if (lower.isEmpty()) return BleKind.unknown
        val rules = listOf(
            BleKind.headphones to listOf("airpods", "headphone", "headset", "buds", "freebuds", "wh-1000", "wf-1000", "beats", "jabra", "soundcore", "momentum", "tws", "earbuds"),
            BleKind.speaker to listOf("speaker", "soundbar", "jbl", "bose", "sonos", "boombox", "marshall", "homepod", "echo", "partybox", "charge ", "flip "),
            BleKind.watch to listOf("watch", "amazfit", "garmin", "fitbit", "mi band", "miband", "band "),
            BleKind.tracker to listOf("airtag", "tile", "tracker", "smarttag", "chipolo", "find my", "itag"),
            BleKind.keyboard to listOf("keyboard", "mouse", "trackpad", "magic keyboard", "mx master", "logi", "stylus", "pencil"),
            BleKind.phone to listOf("iphone", "android", "pixel", "galaxy", "redmi", "xiaomi", "oneplus", "huawei", "honor", "oppo", "vivo", "realme", "moto"),
            BleKind.computer to listOf("macbook", "laptop", "thinkpad", "desktop", "computer", "pc-", "surface", "imac", "chromebook"),
            BleKind.tv to listOf("tv", "roku", "chromecast", "fire tv", "appletv", "apple tv", "shield", "bravia"),
            BleKind.car to listOf("tesla", "bmw", "audi", "volvo", "toyota", "mercedes", "ford", "kia", "hyundai", "vw", "volkswagen", "car", "polestar", "skoda", "seat", "renault", "peugeot", "opel"),
            BleKind.beacon to listOf("ibeacon", "beacon", "eddystone", "estimote", "kontakt"),
            BleKind.appliance to listOf("bulb", "lamp", "light", "plug", "sensor", "thermostat", "lock", "vacuum", "hue", "tapo", "shelly", "mqtt", "esp", "kettle", "scale", "fitness")
        )
        for ((kind, words) in rules) if (words.any { lower.contains(it) }) return kind
        return BleKind.unknown
    }
}
