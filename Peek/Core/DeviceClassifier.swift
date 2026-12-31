import Foundation

/// Guesses what a device is from its name, maker, model, advertised services and open ports.
/// It is a best-effort heuristic: Peek shows the guess as a friendly label, never as a certainty.
enum DeviceClassifier {
    static func classify(_ device: LocalDevice) -> DeviceKind {
        if device.isGateway { return .router }
        if device.isSelf { return .phone }

        // Device names come from several protocols; Bonjour services also carry a human name in their instance name.
        let serviceNames: [String?] = device.services.map { $0.name }
        let nameBlob = ([device.ssdpFriendlyName, device.bonjourName, device.netbiosName, device.hostname, device.model, device.ssdpModel, device.ssdpModelNumber] + serviceNames)
            .compactMap { $0 }
            .joined(separator: " ")
            .lowercased()
        let vendor = (device.vendor ?? device.ssdpManufacturer ?? "").lowercased()
        let ports = Set(device.openPorts.map(\.port))
        let types = device.services.map { $0.type.lowercased() }
        let hasType: (String) -> Bool = { needle in types.contains { $0.contains(needle) } }

        // Strong protocol evidence first.
        if hasType("_ipp") || hasType("_printer") || hasType("_pdl-datastream") || hasType("_uscan") || hasType("_scanner") || !ports.isDisjoint(with: [631, 515, 5357, 9100]) {
            return .printer
        }
        if hasType("_hap") || hasType("_homekit") || hasType("_home-assistant") {
            return .iot
        }
        if hasType("_googlecast") || hasType("_androidtvremote2") || (ports.contains(8008) && ports.contains(8009)) {
            let tvWords = ["tv", "chromecast", "shield", "box", "display", "screen"]
            return tvWords.contains { nameBlob.contains($0) } ? .tv : .speaker
        }
        if hasType("_sonos") || hasType("_spotify-connect") || hasType("_raop") || hasType("_daap") || hasType("_amzn-wplay") {
            let tvWords = ["tv", "fire", "cube", "stick", "display", "bravia", "screen"]
            if tvWords.contains(where: { nameBlob.contains($0) }) { return .tv }
            if hasType("_sonos") || hasType("_raop") || hasType("_daap") || hasType("_amzn-wplay") { return .speaker }
        }
        if hasType("_airplay") && !hasType("_companion-link") {
            if nameBlob.contains("tv") || nameBlob.contains("display") || nameBlob.contains("projector") || nameBlob.contains("receiver") { return .tv }
            if vendor.contains("apple") { return .tv }
            return .tv
        }
        if ports.contains(554) || hasType("_rtsp") {
            return .camera
        }
        if ports.contains(1883) || hasType("_ssh") == false && ports.isDisjoint(with: [22, 445, 139]) && isIoT(vendor: vendor, name: nameBlob) {
            return .iot
        }

        // Name and model keywords.
        let keywordRules: [(DeviceKind, [String])] = [
            (.camera, ["camera", "cam-", "ipcam", "doorbell", "webcam", "hikvision", "dahua", "reolink", "ezviz", "arlo", "wyze cam", "nest cam", "axis "]),
            (.printer, ["printer", "laserjet", "deskjet", "officejet", "envy", "pixma", "ecotank", "workforce", "laser", "imagerunner", "imageclass", "epson", "brother", "canon", "lexmark", "xerox", "kyocera", "ricoh"]),
            (.router, ["router", "gateway", "fritz", "openwrt", "access point", "accesspoint", "unifi", "deco", "orbi", "eero", "mesh", "mikrotik", "edgeswitch", "udm", "amplifi", "repeater", "extender"]),
            (.console, ["xbox", "playstation", "ps4", "ps5", "nintendo", "switch", "steam deck", "valve"]),
            (.nas, ["nas", "diskstation", "synology", "qnap", "readynas", "my cloud", "wd cloud", "terastation", "fileserver"]),
            (.tv, ["apple-tv", "appletv", "apple tv", "smart tv", "android tv", "google tv", "chromecast", "roku", "bravia", "fire tv", "firetv", "hisense", "vizio", "samsung tv", "lg tv", "电视机", "television", "projector", "shield android"]),
            (.speaker, ["homepod", "sonos", "speaker", "soundbar", "echo", "alexa", "airplay", "audio", "receiver", "harman", "bose", "devialet", "music"]),
            (.wearable, ["watch", "fitbit", "garmin", "withings", "band", "ring", "oura"]),
            (.tablet, ["ipad", "galaxy tab", "galaxy-tab", "pixel tablet", "tablet", "matepad", "lenovo tab", "tab-s", "tab s"]),
            (.phone, ["iphone", "galaxy", "pixel", "android", "oneplus", "xiaomi", "redmi", "poco", "huawei", "honor", "oppo", "vivo", "realme", "motorola", "moto ", "nothing phone", "phone"]),
            (.computer, ["macbook", "imac", "mac mini", "mac-mini", "macmini", "mac studio", "mac pro", "macintosh", "laptop", "desktop", "windows", "workstation", "thinkpad", "ideapad", "surface", "pc-", "linux", "ubuntu", "debian", "fedora", "raspberry", "raspberrypi", "steamdeck", "notebook"]),
            (.iot, ["bulb", "light", "plug", "socket", "switch", "thermostat", "sensor", "hue", "aqara", "shelly", "tapo", "kasa", "meross", "tuya", "homekit", "home assistant", "esphome", "tasmota", "tizen", "tv box", "door lock", "vacuum", "roborock", "roomba", "espressif", "esp_", "esp-", "sonoff", "nest", "ring doorbell", "chamberlain", "myq", "ecobee", "smartthings", "shelly"])
        ]
        // More specific kinds before broader ones: look for iot only when no stronger match, so we run it last.
        for (kind, keywords) in keywordRules {
            if kind == .iot { continue }
            if keywords.contains(where: { nameBlob.contains($0) }) { return kind }
        }

        // Vendor-only hints.
        if vendor.contains("hikvision") || vendor.contains("dahua") || vendor.contains("ezviz") || vendor.contains("reolink") || vendor.contains("arlo") || vendor.contains("wyze") { return .camera }
        if vendor.contains("canon") || vendor.contains("epson") || vendor.contains("brother") || vendor.contains("lexmark") || vendor.contains("xerox") || vendor.contains("kyocera") || vendor.contains("ricoh") || vendor.contains("seiko epson") || vendor == "hp" { return .printer }
        if vendor.contains("ubiquiti") || vendor.contains("mikrotik") || vendor.contains("tp-link") || vendor.contains("netgear") || vendor.contains("avm") || vendor.contains("sagemcom") || vendor.contains("zyxel") || vendor.contains("cisco") || vendor.contains("ruckus") || vendor.contains("aruba") || vendor.contains("juniper") || vendor.contains("extreme networks") || vendor.contains("cambium") || vendor.contains("mercusys") || vendor.contains("tenda") || vendor.contains("d-link") || vendor.contains("asus") { return device.services.isEmpty ? .router : .iot }
        if vendor.contains("nintendo") || vendor.contains("valve") { return .console }
        if vendor.contains("sonos") || vendor.contains("bose") || vendor == "jbl" || vendor.contains("harman") || vendor.contains("bang & olufsen") || vendor.contains("devialet") || vendor.contains("sennheiser") { return .speaker }
        if vendor.contains("roku") || vendor.contains("vizio") || vendor.contains("hisense") || vendor == "tcl" { return .tv }
        if vendor.contains("synology") || vendor.contains("qnap") || vendor.contains("buffalo") || vendor.contains("western digital") || vendor.contains("seagate") { return .nas }
        if vendor.contains("garmin") || vendor.contains("fitbit") || vendor.contains("withings") || vendor.contains("peloton") { return .wearable }
        if vendor.contains("raspberry pi") { return .computer }
        if isIoT(vendor: vendor, name: nameBlob) { return .iot }
        if vendor.contains("apple") {
            if ports.contains(62078) { return .phone }
            if ports.contains(7000) || hasType("_airplay") { return .tv }
            return .computer
        }
        if vendor.contains("google") { return ports.contains(8008) ? .speaker : .iot }
        if vendor.contains("amazon") { return .speaker }
        if vendor.contains("ring") || vendor.contains("nest") { return .camera }
        if vendor.contains("tesla") { return .iot }
        if vendor.contains("samsung") || vendor.contains("xiaomi") || vendor.contains("huawei") || vendor.contains("oneplus") || vendor.contains("oppo") || vendor.contains("vivo") || vendor.contains("realme") || vendor.contains("motorola") { return ports.contains(62078) ? .phone : .phone }
        if vendor.contains("intel") || vendor.contains("dell") || vendor.contains("lenovo") || vendor.contains("microsoft") || vendor.contains("nvidia") || vendor.contains("framework") { return .computer }

        // Port-only hints.
        if ports.contains(3389) { return .computer }
        if ports.contains(62078) { return .phone }
        if ports.contains(548) || (ports.contains(445) && ports.contains(139) && ports.contains(22)) { return .nas }
        if ports.contains(445) && !ports.isDisjoint(with: [139, 135]) { return .computer }
        if ports.contains(7000) || ports.contains(8009) { return .tv }
        if ports.contains(22) { return .computer }
        return .unknown
    }

    private static func isIoT(vendor: String, name: String) -> Bool {
        let vendorHints = ["espressif", "tuya", "shelly", "aqara", "signify", "philips hue", "ikea", "nanoleaf", "smartthings", "ecobee", "simplisafe", "meross", "chamberlain", "kwikset", "august", "tesla", "dji", "gopro", "dyson", "irobot", "roborock", "sharkninja", "bosch", "schneider", "siemens"]
        if vendorHints.contains(where: { vendor.contains($0) }) { return true }
        let nameHints = ["bulb", "light", "plug", "socket", "thermostat", "sensor", "hue", "shelly", "tapo", "kasa", "meross", "tuya", "homekit", "home assistant", "esphome", "tasmota", "sonoff", "vacuum", "roborock", "roomba", "smartthings", "ecobee", "myq", "august", "dyson", "tesla", "gopro", "dji"]
        return nameHints.contains(where: { name.contains($0) })
    }
}
