import Foundation

// MARK: - Banner parsing

enum BannerKind {
    case http, rtsp, line, telnet, none
}

struct HTTPInfo: Hashable {
    var statusCode: Int?
    var statusLine: String
    var headers: [String: String]
    var title: String?
}

enum BannerParsers {
    // MARK: HTTP

    static func parseHTTP(_ data: Data) -> HTTPInfo? {
        guard !data.isEmpty else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        let separatorRange = text.range(of: "\r\n\r\n") ?? text.range(of: "\n\n")
        let head: String
        let body: String
        if let separatorRange {
            head = String(text[..<separatorRange.lowerBound])
            body = String(text[separatorRange.upperBound...])
        } else {
            head = text
            body = ""
        }
        let lines = head.components(separatedBy: CharacterSet.newlines)
        guard let first = lines.first, first.uppercased().hasPrefix("HTTP/") else { return nil }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if !key.isEmpty, headers[key] == nil { headers[key] = value }
        }
        let parts = first.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        let code = parts.count >= 2 ? Int(parts[1]) : nil
        var info = HTTPInfo(statusCode: code, statusLine: first, headers: headers, title: nil)
        if !body.isEmpty {
            info.title = title(fromHTML: body)
        }
        return info
    }

    static func title(fromHTML html: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: "<title[^>]*>(.*?)</title>", options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return nil }
        let ns = html as NSString
        guard let match = regex.firstMatch(in: html, options: [], range: NSRange(location: 0, length: ns.length)), match.numberOfRanges > 1 else { return nil }
        let raw = ns.substring(with: match.range(at: 1))
        let cleaned = collapseWhitespace(decodeHTMLEntities(raw))
        return cleaned.isEmpty ? nil : cleaned
    }

    static func decodeHTMLEntities(_ input: String) -> String {
        guard input.contains("&") else { return input }
        var result = ""
        result.reserveCapacity(input.count)
        var index = input.startIndex
        while index < input.endIndex {
            let ch = input[index]
            if ch == "&", let semi = input[index...].firstIndex(of: ";"), input.distance(from: index, to: semi) <= 10 {
                let entity = String(input[input.index(after: index)..<semi])
                if let decoded = decodeEntity(entity) {
                    result += decoded
                    index = input.index(after: semi)
                    continue
                }
            }
            result.append(ch)
            index = input.index(after: index)
        }
        return result
    }

    private static func decodeEntity(_ entity: String) -> String? {
        switch entity.lowercased() {
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos": return "'"
        case "nbsp": return " "
        case "ndash": return "–"
        case "mdash": return "—"
        case "middot": return "·"
        default: break
        }
        if entity.hasPrefix("#x") || entity.hasPrefix("#X") {
            let hex = String(entity.dropFirst(2))
            if let value = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(value) { return String(Character(scalar)) }
        } else if entity.hasPrefix("#") {
            let digits = String(entity.dropFirst())
            if let value = UInt32(digits), let scalar = Unicode.Scalar(value) { return String(Character(scalar)) }
        }
        return nil
    }

    // MARK: Generic text

    /// Collapses runs of whitespace into single spaces and trims.
    static func collapseWhitespace(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Removes control characters and limits length so arbitrary service output is safe to display.
    static func sanitize(_ text: String, limit: Int = 160) -> String {
        let scalars = text.unicodeScalars.filter { scalar in
            scalar == " " || scalar == "\t" || (scalar.value >= 0x20 && scalar.value != 0x7F && scalar.value < 0xFFFD)
        }
        let cleaned = collapseWhitespace(String(String.UnicodeScalarView(scalars)))
        if cleaned.count <= limit { return cleaned }
        return String(cleaned.prefix(limit - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// Extracts readable runs from binary-ish greetings such as Telnet negotiations.
    static func printableRuns(from data: Data, minimumLength: Int = 4) -> [String] {
        var runs: [String] = []
        var current = ""
        for byte in data {
            if byte >= 0x20 && byte <= 0x7E {
                current.append(Character(UnicodeScalar(byte)))
            } else {
                if current.count >= minimumLength { runs.append(current) }
                current = ""
            }
        }
        if current.count >= minimumLength { runs.append(current) }
        return runs
    }

    static func summarizeSSH(banner: String) -> String? {
        let trimmed = banner.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.uppercased().hasPrefix("SSH-") else { return sanitize(trimmed, limit: 100) }
        // Typical greeting: "SSH-2.0-OpenSSH_9.6p1 Ubuntu-3ubuntu13".
        // Keep the software token (everything after the protocol version) plus any comment that follows.
        let pieces = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let protocolAndSoftware = String(pieces.first ?? "")
        let comment = pieces.count > 1 ? String(pieces[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        var software = protocolAndSoftware
        if let firstDash = software.firstIndex(of: "-") {
            let afterFirst = software.index(after: firstDash)
            if let secondDash = software[afterFirst...].firstIndex(of: "-") {
                software = String(software[software.index(after: secondDash)...])
            }
        }
        software = software.replacingOccurrences(of: "_", with: " ")
        let combined = comment.isEmpty ? software : software + " " + comment
        return sanitize(combined, limit: 100)
    }

    static func summarizeRTSP(_ data: Data) -> String? {
        let text = String(decoding: data, as: UTF8.self)
        let lines = text.components(separatedBy: CharacterSet.newlines).filter { !$0.isEmpty }
        guard let first = lines.first, first.uppercased().hasPrefix("RTSP/") else { return nil }
        var parts = [first]
        for line in lines.dropFirst() {
            let lower = line.lowercased()
            if lower.hasPrefix("server:") {
                let value = line.dropFirst("server:".count).trimmingCharacters(in: .whitespaces)
                if !value.isEmpty { parts.append(value) }
                break
            }
        }
        return sanitize(parts.joined(separator: " · "), limit: 120)
    }

    /// Turns raw bytes read from a service into a short line for the device page.
    static func summarize(kind: BannerKind, data: Data, port: UInt16) -> String? {
        switch kind {
        case .http:
            guard let info = parseHTTP(data) else {
                let fallback = printableRuns(from: data, minimumLength: 3).joined(separator: " ")
                return fallback.isEmpty ? nil : sanitize(fallback, limit: 120)
            }
            var parts: [String] = []
            if let title = info.title, !title.isEmpty { parts.append(title) }
            if let server = info.headers["server"], !server.isEmpty, !parts.contains(server) { parts.append(server) }
            if parts.isEmpty {
                parts.append(info.statusLine)
            } else if let code = info.statusCode, let title = info.title, code >= 400 {
                parts[0] = "\(title) (\(code))"
            }
            return sanitize(parts.joined(separator: " · "), limit: 120)
        case .rtsp:
            return summarizeRTSP(data)
        case .line:
            let text = String(decoding: data, as: UTF8.self)
            let firstLine = text.components(separatedBy: CharacterSet.newlines).first ?? text
            if port == 22 { return summarizeSSH(banner: firstLine) }
            if port == 21, let response = summarizeFTP(firstLine) { return response }
            let cleaned = sanitize(firstLine, limit: 120)
            return cleaned.isEmpty ? nil : cleaned
        case .telnet:
            let runs = printableRuns(from: data)
            let joined = runs.joined(separator: " ")
            return joined.isEmpty ? nil : sanitize(joined, limit: 120)
        case .none:
            return nil
        }
    }

    /// Derives a device name from an HTTP page banner, for gadgets whose web page names them
    /// ("FRITZ!Box 7530", "DiskStation", "HP LaserJet"). Generic login pages and error pages are ignored.
    static func deviceName(fromHTTPBanner banner: String?) -> String? {
        guard let banner, !banner.isEmpty else { return nil }
        var title = banner.components(separatedBy: " · ").first ?? banner
        if let range = title.range(of: #"\s*\(\d{3}\)\s*$"#, options: .regularExpression) {
            title.removeSubrange(range)
        }
        title = sanitize(title, limit: 64)
        guard title.count >= 3 else { return nil }
        func isGeneric(_ value: String) -> Bool {
            let lower = value.lowercased()
            if lower.hasPrefix("http/") { return true }
            let generic: Set<String> = [
                "login", "log in", "sign in", "sign in to your account", "router login", "web interface", "welcome", "home",
                "admin", "administration", "401 unauthorized", "403 forbidden", "404 not found", "not found", "it works!",
                "apache2 ubuntu default page: it works", "apache2 default page: it works", "index of /", "redirecting...",
                "document moved", "moved permanently", "site not found", "default web site page", "iis windows server",
                "welcome to nginx!", "welcome to centos", "test page for the apache http server"
            ]
            if generic.contains(lower) { return true }
            if lower.contains("404") && lower.contains("not found") { return true }
            return false
        }
        if isGeneric(title) { return nil }
        let suffixes = [" - login", " | login", " - sign in", " | sign in", " - router login", " | router login"]
        let lower = title.lowercased()
        for suffix in suffixes where lower.hasSuffix(suffix) && title.count > suffix.count + 2 {
            title = String(title.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
            break
        }
        guard title.count >= 3, !isGeneric(title) else { return nil }
        return title
    }

    static func summarizeFTP(_ line: String) -> String? {
        let cleaned = sanitize(line, limit: 110)
        guard !cleaned.isEmpty else { return nil }
        // Many FTP servers advertise themselves in the welcome line ("220 (vsFTPd 3.0.5)").
        return cleaned
    }

    // MARK: UPnP device description

    struct UPnPDevice: Hashable {
        var friendlyName: String?
        var manufacturer: String?
        var modelName: String?
        var modelNumber: String?
        var modelDescription: String?
        var udn: String?
    }

    /// Pulls the handful of fields Peek shows out of a UPnP / SSDP device description XML.
    static func parseUPnPDescription(_ xml: String) -> UPnPDevice {
        func value(_ tag: String) -> String? {
            let pattern = "<(?:[A-Za-z0-9_-]+:)?\(tag)(?:\\s[^>]*)?>(.*?)</(?:[A-Za-z0-9_-]+:)?\(tag)>"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return nil }
            let ns = xml as NSString
            guard let match = regex.firstMatch(in: xml, options: [], range: NSRange(location: 0, length: ns.length)), match.numberOfRanges > 1 else { return nil }
            let decoded = decodeHTMLEntities(ns.substring(with: match.range(at: 1)))
            let cleaned = collapseWhitespace(decoded)
            return cleaned.isEmpty ? nil : cleaned
        }
        return UPnPDevice(
            friendlyName: value("friendlyName"),
            manufacturer: value("manufacturer"),
            modelName: value("modelName"),
            modelNumber: value("modelNumber"),
            modelDescription: value("modelDescription"),
            udn: value("UDN")
        )
    }
}

// MARK: - NetBIOS name service

struct NetBIOSName: Hashable {
    let name: String
    let suffix: UInt8
    let isGroup: Bool
}

enum NetBIOSCodec {
    /// Node status request (NBSTAT) for the wildcard name "*".
    static func statusQuery() -> Data {
        var name = [UInt8](repeating: 0x20, count: 16)
        name[0] = UInt8(ascii: "*")
        name[15] = 0x00
        var data = Data([0x50, 0x45, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x20])
        for byte in name {
            data.append(UInt8(ascii: "A") + (byte >> 4))
            data.append(UInt8(ascii: "A") + (byte & 0x0F))
        }
        data.append(contentsOf: [0x00, 0x00, 0x21, 0x00, 0x01])
        return data
    }

    /// Parses a node status response and returns the names it advertises.
    static func parseStatusResponse(_ data: Data) -> [NetBIOSName] {
        let bytes = [UInt8](data)
        guard bytes.count >= 12 else { return [] }
        let answerCount = Int(bytes[6]) << 8 | Int(bytes[7])
        guard answerCount > 0 else { return [] }
        let questionCount = Int(bytes[4]) << 8 | Int(bytes[5])
        var offset = 12
        for _ in 0..<questionCount {
            guard let next = skipName(bytes, offset) else { return [] }
            offset = next + 4
            guard offset <= bytes.count else { return [] }
        }
        var names: [NetBIOSName] = []
        for _ in 0..<answerCount {
            guard let afterName = skipName(bytes, offset) else { break }
            offset = afterName
            guard offset + 10 <= bytes.count else { break }
            let type = UInt16(bytes[offset]) << 8 | UInt16(bytes[offset + 1])
            let rdLength = Int(bytes[offset + 8]) << 8 | Int(bytes[offset + 9])
            offset += 10
            guard offset + rdLength <= bytes.count else { break }
            if type == 0x0021, rdLength >= 1 {
                let count = Int(bytes[offset])
                var cursor = offset + 1
                for _ in 0..<count {
                    guard cursor + 18 <= offset + rdLength else { break }
                    let rawName = bytes[cursor..<(cursor + 15)]
                    let decoded = String(bytes: rawName, encoding: .ascii) ?? ""
                    let cleaned = decoded.replacingOccurrences(of: "\0", with: "").trimmingCharacters(in: .whitespaces)
                    let suffix = bytes[cursor + 15]
                    let flags = UInt16(bytes[cursor + 16]) << 8 | UInt16(bytes[cursor + 17])
                    if !cleaned.isEmpty, cleaned != "*" {
                        names.append(NetBIOSName(name: cleaned, suffix: suffix, isGroup: (flags & 0x8000) != 0))
                    }
                    cursor += 18
                }
            }
            offset += rdLength
        }
        return names
    }

    /// Picks the workstation name and workgroup from a decoded NBSTAT list.
    static func workstation(from names: [NetBIOSName]) -> (name: String?, workgroup: String?) {
        let workstation = names.first { $0.suffix == 0x00 && !$0.isGroup }?.name
        let workgroup = names.first { ($0.suffix == 0x00 && $0.isGroup) || $0.suffix == 0x1C }?.name
        return (workstation, workgroup == workstation ? nil : workgroup)
    }

    private static func skipName(_ bytes: [UInt8], _ start: Int) -> Int? {
        var offset = start
        while offset < bytes.count {
            let length = Int(bytes[offset])
            if length == 0 { return offset + 1 }
            if length & 0xC0 == 0xC0 { return offset + 2 <= bytes.count ? offset + 2 : nil }
            offset += 1 + length
        }
        return nil
    }
}

// MARK: - SSDP

enum SSDPProtocol {
    static let multicastHost = "239.255.255.250"
    static let port: UInt16 = 1900

    static func searchRequest(st: String = "ssdp:all", mx: Int = 1) -> Data {
        let message = "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: \(mx)\r\nST: \(st)\r\nUSER-AGENT: Peek/1.0 UPnP/1.1\r\n\r\n"
        return Data(message.utf8)
    }

    /// Extracts the LOCATION header from a search response.
    static func location(from data: Data) -> String? {
        let text = String(decoding: data, as: UTF8.self)
        for line in text.components(separatedBy: CharacterSet.newlines) {
            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "location" {
                let value = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if value.lowercased().hasPrefix("http://") { return value }
            }
        }
        return nil
    }

    static func server(from data: Data) -> String? {
        let text = String(decoding: data, as: UTF8.self)
        for line in text.components(separatedBy: CharacterSet.newlines) {
            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "server" {
                let value = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                return value.isEmpty ? nil : String(value.prefix(120))
            }
        }
        return nil
    }
}
