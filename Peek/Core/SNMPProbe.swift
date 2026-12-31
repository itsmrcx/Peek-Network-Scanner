import Foundation
import Darwin

/// Minimal SNMPv1/v2c read-only probe (community "public"). Many routers, NAS boxes, printers and
/// TVs publish their configured name in `sysName`; asking for it gives Peek a real device name even
/// when the gadget shares no hostname, Bonjour service or web page. Peek never writes anything.
enum SNMPProbe {
    /// sysDescr.0 (1.3.6.1.2.1.1.1.0) and sysName.0 (1.3.6.1.2.1.1.5.0) from MIB-II system group.
    static let sysDescrOID: [UInt64] = [1, 3, 6, 1, 2, 1, 1, 1, 0]
    static let sysNameOID: [UInt64] = [1, 3, 6, 1, 2, 1, 1, 5, 0]

    // MARK: Packet building

    static func getRequest(community: String = "public", requestID: Int = 1) -> Data {
        let varbinds = varbind(oid: sysDescrOID) + varbind(oid: sysNameOID)
        let pdu = tlv(0xA0, integer(requestID) + integer(0) + integer(0) + tlv(0x30, varbinds))
        return Data(tlv(0x30, integer(0) + octetString(Array(community.utf8)) + pdu))
    }

    private static func varbind(oid: [UInt64]) -> [UInt8] {
        tlv(0x30, encodeOID(oid) + tlv(0x05, []))
    }

    private static func tlv(_ tag: UInt8, _ content: [UInt8]) -> [UInt8] {
        var bytes: [UInt8] = [tag]
        bytes += encodeLength(content.count)
        bytes += content
        return bytes
    }

    private static func encodeLength(_ length: Int) -> [UInt8] {
        if length < 0x80 { return [UInt8(length)] }
        var value = length
        var parts: [UInt8] = []
        while value > 0 {
            parts.insert(UInt8(value & 0xFF), at: 0)
            value >>= 8
        }
        return [0x80 | UInt8(parts.count)] + parts
    }

    private static func integer(_ value: Int) -> [UInt8] {
        var number = value
        var parts: [UInt8] = []
        repeat {
            parts.insert(UInt8(number & 0xFF), at: 0)
            number >>= 8
        } while number > 0
        if let first = parts.first, first & 0x80 != 0 { parts.insert(0, at: 0) }
        return [0x02] + encodeLength(parts.count) + parts
    }

    private static func octetString(_ bytes: [UInt8]) -> [UInt8] {
        [0x04] + encodeLength(bytes.count) + bytes
    }

    private static func encodeOID(_ arcs: [UInt64]) -> [UInt8] {
        guard let first = arcs.first else { return [0x06, 0x00] }
        let second = arcs.count > 1 ? arcs[1] : 0
        var body: [UInt8] = [UInt8(first * 40 + second)]
        for arc in arcs.dropFirst(2) {
            var value = arc
            var chunk: [UInt8] = [UInt8(value & 0x7F)]
            value >>= 7
            while value > 0 {
                chunk.insert(UInt8(value & 0x7F) | 0x80, at: 0)
                value >>= 7
            }
            body += chunk
        }
        return [0x06] + encodeLength(body.count) + body
    }

    // MARK: Packet parsing

    /// Returns the string values from a GetResponse keyed by dotted OID. Non-string values and
    /// error responses are skipped.
    static func parseResponse(_ data: Data) -> [String: String] {
        let bytes = [UInt8](data)
        var reader = BERReader(bytes: bytes)
        guard let message = reader.readTLV(), message.tag == 0x30 else { return [:] }
        var body = BERReader(bytes: Array(message.value))
        guard let version = body.readTLV(), version.tag == 0x02, let versionNumber = integerValue(version.value), versionNumber == 0 || versionNumber == 1 else { return [:] }
        guard let community = body.readTLV(), community.tag == 0x04 else { return [:] }
        guard let pdu = body.readTLV(), pdu.tag == 0xA2 else { return [:] }
        var pduReader = BERReader(bytes: Array(pdu.value))
        guard let requestID = pduReader.readTLV(), requestID.tag == 0x02 else { return [:] }
        guard let errorStatus = pduReader.readTLV(), errorStatus.tag == 0x02, let status = integerValue(errorStatus.value), status == 0 else { return [:] }
        guard let errorIndex = pduReader.readTLV(), errorIndex.tag == 0x02 else { return [:] }
        guard let list = pduReader.readTLV(), list.tag == 0x30 else { return [:] }
        var listReader = BERReader(bytes: Array(list.value))
        var values: [String: String] = [:]
        while let binding = listReader.readTLV(), binding.tag == 0x30 {
            var bindingReader = BERReader(bytes: Array(binding.value))
            guard let oid = bindingReader.readTLV(), oid.tag == 0x06, let oidText = decodeOID(oid.value) else { continue }
            guard let value = bindingReader.readTLV() else { continue }
            if value.tag == 0x04, let text = clean(String(bytes: value.value, encoding: .utf8)) {
                values[oidText] = text
            }
        }
        return values
    }

    /// The two system-group strings Peek asks for: the configured name and the longer description.
    /// The description often reads like "Linux raspberrypi 6.6" or "Espressif Inc.", which lets the
    /// maker be shown even when iOS hides the hardware MAC address.
    struct SystemInfo: Equatable {
        var name: String?
        var description: String?

        var isEmpty: Bool { name == nil && description == nil }
    }

    static func sysName(fromResponse data: Data) -> String? {
        parseResponse(data)["1.3.6.1.2.1.1.5.0"]
    }

    static func sysDescr(fromResponse data: Data) -> String? {
        parseResponse(data)["1.3.6.1.2.1.1.1.0"]
    }

    static func system(fromResponse data: Data) -> SystemInfo {
        let values = parseResponse(data)
        return SystemInfo(
            name: values["1.3.6.1.2.1.1.5.0"],
            description: values["1.3.6.1.2.1.1.1.0"]
        )
    }

    // MARK: Network

    /// Asks one host for its SNMP system name and description. Silent hosts simply return empty
    /// values after the timeout.
    static func fetchSystem(host: String, timeout: TimeInterval = 0.7, community: String = "public") async -> SystemInfo {
        let packet = getRequest(community: community)
        let replies = await LocalUDPProbe.exchange(host: host, port: 161, payload: packet, timeout: timeout, maxResponses: 1)
        guard let reply = replies.first else { return SystemInfo() }
        return system(fromResponse: reply)
    }

    /// Kept for callers that only need the name.
    static func fetchSysName(host: String, timeout: TimeInterval = 0.7, community: String = "public") async -> String? {
        await fetchSystem(host: host, timeout: timeout, community: community).name
    }

    // MARK: Helpers

    private static func integerValue(_ bytes: ArraySlice<UInt8>) -> Int? {
        guard !bytes.isEmpty, bytes.count <= 4 else { return nil }
        var value = 0
        for byte in bytes { value = (value << 8) | Int(byte) }
        return value
    }

    private static func decodeOID(_ bytes: ArraySlice<UInt8>) -> String? {
        guard let first = bytes.first else { return nil }
        var arcs: [UInt64] = [UInt64(first) / 40, UInt64(first) % 40]
        var current: UInt64 = 0
        var inProgress = false
        for byte in bytes.dropFirst() {
            current = (current << 7) | UInt64(byte & 0x7F)
            inProgress = true
            if byte & 0x80 == 0 {
                arcs.append(current)
                current = 0
                inProgress = false
            }
        }
        guard !inProgress else { return nil }
        return arcs.map(String.init).joined(separator: ".")
    }

    /// Keeps only a short printable label from a device-controlled string.
    private static func clean(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let scalars = raw.unicodeScalars.map { scalar -> Character in
            if scalar.value >= 32, scalar.value != 127, scalar.value < 0x10000 { return Character(scalar) }
            return " "
        }
        let text = String(scalars).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !text.isEmpty else { return nil }
        return String(text.prefix(80))
    }

    private struct BERReader {
        let bytes: [UInt8]
        var index = 0

        mutating func readTLV() -> (tag: UInt8, value: ArraySlice<UInt8>)? {
            guard index < bytes.count else { return nil }
            let tag = bytes[index]
            index += 1
            guard let length = readLength(), length >= 0, index + length <= bytes.count else { return nil }
            let value = bytes[index..<(index + length)]
            index += length
            return (tag, value)
        }

        private mutating func readLength() -> Int? {
            guard index < bytes.count else { return nil }
            let first = Int(bytes[index])
            index += 1
            if first & 0x80 == 0 { return first }
            let count = first & 0x7F
            guard count > 0, count <= 4, index + count <= bytes.count else { return nil }
            var value = 0
            for _ in 0..<count {
                value = (value << 8) | Int(bytes[index])
                index += 1
            }
            return value
        }
    }
}
