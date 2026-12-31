import Foundation

/// Signal maths and lookup helpers for Bluetooth Low Energy advertisements.
enum BLESignal {
    /// 1 (weak) to 4 (excellent) bars. BLE RSSI is negative; closer to zero is stronger.
    static func bars(rssi: Double) -> Int {
        if rssi >= -55 { return 4 }
        if rssi >= -67 { return 3 }
        if rssi >= -80 { return 2 }
        return 1
    }

    static func qualityLabel(rssi: Double) -> String {
        switch bars(rssi: rssi) {
        case 4: return "Excellent"
        case 3: return "Good"
        case 2: return "Fair"
        default: return "Weak"
        }
    }

    /// Rough distance estimate using the log-distance path loss model.
    /// Advertised TX power is measured at one metre; when missing we assume a typical -59 dBm.
    static func estimatedDistance(rssi: Double, txPowerAtOneMeter: Int?) -> Double {
        let tx = Double(txPowerAtOneMeter ?? -59)
        let clamped = min(max(rssi, -100.0), -30.0)
        let exponent = (tx - clamped) / 20.0
        return min(max(pow(10.0, exponent), 0.1), 200.0)
    }

    static func proximityLabel(distanceMeters: Double) -> String {
        if distanceMeters < 1 { return "Right here" }
        if distanceMeters < 3 { return "Nearby" }
        if distanceMeters < 10 { return "In the room" }
        return "Further away"
    }

    static func distanceLabel(_ meters: Double) -> String {
        if meters < 1 { return "Under 1 m" }
        if meters < 10 { return String(format: "About %.1f m", meters) }
        return String(format: "About %.0f m", meters)
    }

    /// New smoothed RSSI after one advertisement (exponential moving average).
    static func smoothed(previous: Double, newRSSI: Int, previousSightings: Int) -> Double {
        if previousSightings <= 0 { return Double(newRSSI) }
        return previous * 0.7 + Double(newRSSI) * 0.3
    }

    static func formattedRSSI(_ rssi: Int) -> String { "\(rssi) dBm" }

    // MARK: Service UUIDs

    static let standardBaseSuffix = "-0000-1000-8000-00805F9B34FB"

    /// Expands short SIG UUIDs ("180D", "0000180D") to the canonical 128-bit form.
    static func canonicalUUID(_ raw: String) -> String {
        var upper = raw.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if upper.hasPrefix("0X") { upper.removeFirst(2) }
        let hex = upper.filter { $0.isHexDigit }
        if upper.contains("-") { return upper }
        if hex.count == 4 { return "0000\(hex)\(standardBaseSuffix)" }
        if hex.count == 8 { return "\(hex)\(standardBaseSuffix)" }
        if hex.count == 32 {
            let h = hex
            func part(_ range: Range<Int>) -> String { String(h[h.index(h.startIndex, offsetBy: range.lowerBound)..<h.index(h.startIndex, offsetBy: range.upperBound)]) }
            return "\(part(0..<8))-\(part(8..<12))-\(part(12..<16))-\(part(16..<20))-\(part(20..<32))"
        }
        return upper
    }

    /// Returns the 16-bit SIG alias when the UUID uses the standard base, plus a short form for display.
    static func shortUUID(_ raw: String) -> String {
        let canonical = canonicalUUID(raw)
        if canonical.hasSuffix(standardBaseSuffix) && canonical.hasPrefix("0000") {
            // 0000xxxx-0000-1000-8000-00805F9B34FB: the 16-bit alias sits in characters 4..<8.
            let start = canonical.index(canonical.startIndex, offsetBy: 4)
            let end = canonical.index(start, offsetBy: 4)
            return String(canonical[start..<end])
        }
        if let dash = canonical.firstIndex(of: "-") {
            return String(canonical[..<dash])
        }
        return canonical
    }

    /// Friendly service name from the Bluetooth SIG registry, or nil for vendor-specific UUIDs.
    static func serviceName(for rawUUID: String) -> String? {
        let canonical = canonicalUUID(rawUUID)
        let short = shortUUID(rawUUID)
        if let custom = BLEServiceLookup.custom[short] ?? BLEServiceLookup.custom[canonical] {
            return custom
        }
        if canonical.hasSuffix(standardBaseSuffix), let value = UInt16(short, radix: 16) {
            if let name = BLEServiceLookup.standard[value] { return name }
            if value >= 0xFE00 { return "Vendor-specific service" }
        }
        return nil
    }

    static func serviceDisplayName(for rawUUID: String) -> String {
        let canonical = canonicalUUID(rawUUID)
        if let name = serviceName(for: rawUUID) { return name }
        // Short SIG-style UUIDs without a registry name show their 16-bit alias; vendor 128-bit UUIDs are shown in full.
        if canonical.hasSuffix(standardBaseSuffix) {
            return "Service 0x\(shortUUID(rawUUID))"
        }
        return canonical
    }

    // MARK: Manufacturer data

    struct ManufacturerInfo: Hashable {
        let companyID: UInt16
        let companyName: String?
        let payload: Data
    }

    /// Company ID is the first two bytes, little-endian, per the Bluetooth Core Specification.
    static func manufacturerInfo(from data: Data?) -> ManufacturerInfo? {
        guard let data, data.count >= 2 else { return nil }
        let start = data.startIndex
        let id = UInt16(data[start]) | (UInt16(data[start + 1]) << 8)
        let payload = data.subdata(in: (start + 2)..<data.endIndex)
        return ManufacturerInfo(companyID: id, companyName: BLECompanyLookup.name(for: id), payload: payload)
    }

    static func hexString(_ data: Data, separator: String = " ") -> String {
        data.map { String(format: "%02X", $0) }.joined(separator: separator)
    }

    // MARK: Kind heuristic

    static func classify(name: String?, serviceUUIDs: [String], manufacturerData: Data?) -> BLEKind {
        let lowerName = (name ?? "").lowercased()
        let shorts = Set(serviceUUIDs.map { shortUUID($0) })

        if !shorts.isDisjoint(with: ["180D", "1809", "181D", "1816", "1814", "1818", "181C", "1826"]) { return .health }
        if shorts.contains("1812") { return .keyboard }

        if lowerName.isEmpty { return .unknown }
        let rules: [(BLEKind, [String])] = [
            (.headphones, ["airpods", "headphone", "headset", "buds", "freebuds", "wh-1000", "wf-1000", "beats", "jabra", "soundcore", "momentum", "tws", "earbuds"]),
            (.speaker, ["speaker", "soundbar", "jbl", "bose", "sonos", "boombox", "marshall", "homepod", "echo", "partybox", "charge ", "flip "]),
            (.watch, ["watch", "amazfit", "garmin", "fitbit", "mi band", "miband", "band "]),
            (.tracker, ["airtag", "tile", "tracker", "smarttag", "chipolo", "find my", "itag"]),
            (.keyboard, ["keyboard", "mouse", "trackpad", "magic keyboard", "mx master", "logi", "stylus", "pencil"]),
            (.phone, ["iphone", "android", "pixel", "galaxy", "redmi", "xiaomi", "oneplus", "huawei", "honor", "oppo", "vivo", "realme", "moto"]),
            (.computer, ["macbook", "laptop", "thinkpad", "desktop", "computer", "pc-", "surface", "imac", "chromebook"]),
            (.tv, ["tv", "roku", "chromecast", "fire tv", "appletv", "apple tv", "shield", "bravia"]),
            (.car, ["tesla", "bmw", "audi", "volvo", "toyota", "mercedes", "ford", "kia", "hyundai", "vw", "volkswagen", "car", "polestar", "skoda", "seat", "renault", "peugeot", "opel"]),
            (.beacon, ["ibeacon", "beacon", "eddystone", "estimote", "kontakt"]),
            (.appliance, ["bulb", "lamp", "light", "plug", "sensor", "thermostat", "lock", "vacuum", "hue", "tapo", "shelly", "mqtt", "esp", "kettle", "scale", "fitness"])
        ]
        for (kind, keywords) in rules where keywords.contains(where: { lowerName.contains($0) }) {
            return kind
        }
        return .unknown
    }
}
