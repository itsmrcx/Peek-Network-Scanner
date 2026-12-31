import Foundation

/// Reads the maker out of the names and descriptions a device shares, for the cases where iOS
/// hides its hardware MAC address and the OUI table cannot be used. Default hostnames and service
/// names are the strongest clue: `raspberrypi`, `esp32-1A2B3C`, an mDNS model of
/// "Raspberry Pi 4 Model B", or an SNMP description starting with "Linux raspberrypi".
enum MakerHints {
    /// Returns a short maker name ("Raspberry Pi", "Espressif") when any hint clearly points to it.
    static func vendor(from hints: [String?]) -> String? {
        for raw in hints {
            guard let raw, !raw.isEmpty else { continue }
            let text = raw.lowercased()
            if isRaspberryPi(text) { return "Raspberry Pi" }
            if isEspressif(text) { return "Espressif" }
        }
        return nil
    }

    private static func tokens(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    private static func isRaspberryPi(_ text: String) -> Bool {
        if text.contains("raspberry pi") || text.contains("raspberrypi") || text.contains("raspbian") { return true }
        for token in tokens(text) {
            // "rpi", "rpi4", "rpi-zero" and similar default hostnames. Kept short so an unrelated
            // long word that happens to start with "rpi" does not count.
            if token.hasPrefix("rpi"), token.count <= 12 { return true }
        }
        return false
    }

    private static func isEspressif(_ text: String) -> Bool {
        if text.contains("espressif") || text.contains("esp32") || text.contains("esp8266") { return true }
        if text.contains("esphome") || text.contains("tasmota") { return true }
        for token in tokens(text) {
            if token == "esp" { return true }
            // ESP01, ESP12, ESP32S3 and friends: "esp" followed only by digits and a short suffix
            // such as "s3", "c3" or "c6". "espresso" and similar words are left alone.
            if token.hasPrefix("esp") {
                let rest = token.dropFirst(3)
                if !rest.isEmpty, rest.allSatisfy(\.isNumber) { return true }
                if rest.hasPrefix("32") || rest.hasPrefix("8266") { return true }
            }
        }
        return false
    }
}
