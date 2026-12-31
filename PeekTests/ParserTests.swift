import Foundation
import XCTest
@testable import PeekCore

final class ParserTests: XCTestCase {
    // MARK: HTTP

    func testParsesHTTPHeadAndTitle() {
        let raw = "HTTP/1.1 200 OK\r\nServer: lighttpd/1.4.59\r\nContent-Type: text/html\r\n\r\n<!doctype html><html><head><title>My Router &amp; Modem</title></head><body>hi</body></html>"
        let info = BannerParsers.parseHTTP(Data(raw.utf8))
        XCTAssertEqual(info?.statusCode, 200)
        XCTAssertEqual(info?.headers["server"], "lighttpd/1.4.59")
        XCTAssertEqual(info?.title, "My Router & Modem")
    }

    func testParsesHTTPWithoutBody() {
        let info = BannerParsers.parseHTTP(Data("HTTP/1.0 401 Unauthorized\r\nWWW-Authenticate: Basic realm=\"cam\"\r\n\r\n".utf8))
        XCTAssertEqual(info?.statusCode, 401)
        XCTAssertNil(info?.title)
        XCTAssertEqual(info?.headers["www-authenticate"], "Basic realm=\"cam\"")
    }

    func testRejectsNonHTTP() {
        XCTAssertNil(BannerParsers.parseHTTP(Data("SSH-2.0-OpenSSH_9.6\r\n".utf8)))
        XCTAssertNil(BannerParsers.parseHTTP(Data()))
    }

    func testTitleCollapsesWhitespaceAndEntities() {
        let html = "<html><head><TITLE>\n  Living Room   &mdash; TV &lt;3 &#35; &#x1F600;\n</TITLE></head></html>"
        XCTAssertEqual(BannerParsers.title(fromHTML: html), "Living Room — TV <3 # 😀")
        XCTAssertNil(BannerParsers.title(fromHTML: "<html><body>no title</body></html>"))
        XCTAssertNil(BannerParsers.title(fromHTML: "<title>   </title>"))
    }

    func testDecodesEntities() {
        XCTAssertEqual(BannerParsers.decodeHTMLEntities("Tom &amp; Jerry&nbsp;&quot;show&quot;"), "Tom & Jerry \"show\"")
        XCTAssertEqual(BannerParsers.decodeHTMLEntities("AT&T stays"), "AT&T stays")
        XCTAssertEqual(BannerParsers.decodeHTMLEntities("&unknown; &lt;"), "&unknown; <")
    }

    func testSummarizesHTTP() {
        let raw = Data("HTTP/1.1 200 OK\r\nServer: nginx/1.25\r\n\r\n<title>NAS Login</title>".utf8)
        XCTAssertEqual(BannerParsers.summarize(kind: .http, data: raw, port: 80), "NAS Login · nginx/1.25")

        let error = Data("HTTP/1.1 403 Forbidden\r\nServer: Boa/0.94\r\n\r\n<title>Access Denied</title>".utf8)
        XCTAssertEqual(BannerParsers.summarize(kind: .http, data: error, port: 80), "Access Denied (403) · Boa/0.94")

        let bare = Data("HTTP/1.1 200 OK\r\n\r\n".utf8)
        XCTAssertEqual(BannerParsers.summarize(kind: .http, data: bare, port: 8080), "HTTP/1.1 200 OK")
    }

    func testDeviceNameFromHTTPBanner() {
        XCTAssertEqual(BannerParsers.deviceName(fromHTTPBanner: "FRITZ!Box 7530 (401) · AVM Berlin"), "FRITZ!Box 7530")
        XCTAssertEqual(BannerParsers.deviceName(fromHTTPBanner: "DiskStation · nginx"), "DiskStation")
        XCTAssertEqual(BannerParsers.deviceName(fromHTTPBanner: "HP LaserJet Pro - Login"), "HP LaserJet Pro")
        XCTAssertNil(BannerParsers.deviceName(fromHTTPBanner: "Login · lighttpd"))
        XCTAssertNil(BannerParsers.deviceName(fromHTTPBanner: "404 Not Found · nginx"))
        XCTAssertNil(BannerParsers.deviceName(fromHTTPBanner: "HTTP/1.1 200 OK"))
        XCTAssertNil(BannerParsers.deviceName(fromHTTPBanner: nil))
    }

    func testHTTPBannerFallbackWhenNotHTTP() {
        let data = Data([0x16, 0x03, 0x01, 0x02, 0x00, 0x01, 0x00, 0x01, 0xFC]) + Data("some text".utf8)
        XCTAssertEqual(BannerParsers.summarize(kind: .http, data: data, port: 443), "some text")
        XCTAssertNil(BannerParsers.summarize(kind: .http, data: Data([0x00, 0x01, 0x02, 0x03]), port: 443))
    }

    // MARK: Line protocols

    func testSummarizesSSH() {
        XCTAssertEqual(BannerParsers.summarizeSSH(banner: "SSH-2.0-OpenSSH_9.6p1 Ubuntu-3ubuntu13"), "OpenSSH 9.6p1 Ubuntu-3ubuntu13")
        XCTAssertEqual(BannerParsers.summarizeSSH(banner: "SSH-2.0-dropbear_2022.83\r\n"), "dropbear 2022.83")
        XCTAssertEqual(BannerParsers.summarizeSSH(banner: "SSH-1.99-Cisco-1.25"), "Cisco-1.25")
    }

    func testLineSummaryPerPort() {
        let ssh = Data("SSH-2.0-OpenSSH_8.9p1\r\n".utf8)
        XCTAssertEqual(BannerParsers.summarize(kind: .line, data: ssh, port: 22), "OpenSSH 8.9p1")
        let ftp = Data("220 (vsFTPd 3.0.5)\r\n".utf8)
        XCTAssertEqual(BannerParsers.summarize(kind: .line, data: ftp, port: 21), "220 (vsFTPd 3.0.5)")
        let smtp = Data("220 mail.example.com ESMTP Postfix\r\n".utf8)
        XCTAssertEqual(BannerParsers.summarize(kind: .line, data: smtp, port: 25), "220 mail.example.com ESMTP Postfix")
        XCTAssertNil(BannerParsers.summarize(kind: .line, data: Data("\r\n".utf8), port: 25))
        XCTAssertNil(BannerParsers.summarize(kind: .none, data: ssh, port: 22))
    }

    func testSummarizesRTSP() {
        let raw = Data("RTSP/1.0 200 OK\r\nCSeq: 1\r\nServer: Hipcam RealServer/V1.0\r\nPublic: OPTIONS, DESCRIBE\r\n\r\n".utf8)
        XCTAssertEqual(BannerParsers.summarize(kind: .rtsp, data: raw, port: 554), "RTSP/1.0 200 OK · Hipcam RealServer/V1.0")
        XCTAssertNil(BannerParsers.summarizeRTSP(Data("HTTP/1.1 200 OK\r\n\r\n".utf8)))
    }

    func testTelnetPrintableRuns() {
        let bytes: [UInt8] = [0xFF, 0xFD, 0x18, 0x0D, 0x0A] + Array("Welcome to".utf8) + [0x00, 0x0A] + Array("BusyBox".utf8) + [0x01]
        let summary = BannerParsers.summarize(kind: .telnet, data: Data(bytes), port: 23)
        XCTAssertEqual(summary, "Welcome to BusyBox")
        XCTAssertEqual(BannerParsers.printableRuns(from: Data(bytes), minimumLength: 9), ["Welcome to"])
    }

    func testSanitizeStripsControlCharactersAndLimitsLength() {
        XCTAssertEqual(BannerParsers.sanitize("  hello\u{0}\u{7}   world\n"), "hello world")
        let long = String(repeating: "a", count: 200)
        let cleaned = BannerParsers.sanitize(long, limit: 20)
        XCTAssertEqual(cleaned.count, 20)
        XCTAssertTrue(cleaned.hasSuffix("…"))
    }

    // MARK: UPnP

    func testParsesUPnPDescriptionWithNamespaceAndEntities() {
        let xml = """
        <?xml version="1.0"?>
        <root xmlns="urn:schemas-upnp-org:device-1-0">
          <specVersion><major>1</major><minor>0</minor></specVersion>
          <device>
            <deviceType>urn:schemas-upnp-org:device:Basic:1</deviceType>
            <friendlyName>Roman&apos;s  Living Room TV</friendlyName>
            <manufacturer>Samsung Electronics</manufacturer>
            <modelName>UE55 &amp; Sound</modelName>
            <modelNumber>UE55AU7172</modelNumber>
            <UDN>uuid:1234-abcd</UDN>
          </device>
        </root>
        """
        let parsed = BannerParsers.parseUPnPDescription(xml)
        XCTAssertEqual(parsed.friendlyName, "Roman's Living Room TV")
        XCTAssertEqual(parsed.manufacturer, "Samsung Electronics")
        XCTAssertEqual(parsed.modelName, "UE55 & Sound")
        XCTAssertEqual(parsed.modelNumber, "UE55AU7172")
        XCTAssertEqual(parsed.udn, "uuid:1234-abcd")
        XCTAssertNil(parsed.modelDescription)
    }

    func testParsesPrefixedUPnPDescription() {
        let xml = "<root><device><ns:friendlyName>Kitchen Speaker</ns:friendlyName><ns:modelName>SoundGen</ns:modelName></device></root>"
        let parsed = BannerParsers.parseUPnPDescription(xml)
        XCTAssertEqual(parsed.friendlyName, "Kitchen Speaker")
        XCTAssertEqual(parsed.modelName, "SoundGen")
        XCTAssertNil(parsed.manufacturer)
    }

    func testEmptyUPnPDescription() {
        let parsed = BannerParsers.parseUPnPDescription("<root></root>")
        XCTAssertNil(parsed.friendlyName)
        XCTAssertNil(parsed.udn)
    }

    // MARK: NetBIOS

    func testNetBIOSStatusQueryShape() {
        let query = NetBIOSCodec.statusQuery()
        // Header (12) + encoded wildcard name (32) + type/class/ttl/rdlength (6).
        XCTAssertEqual(query.count, 50)
        XCTAssertEqual(Array(query.prefix(13)), [0x50, 0x45, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x20])
        // "*" is 0x2A: high nibble 2 -> 'C', low nibble 10 -> 'K'.
        XCTAssertEqual(query[13], UInt8(ascii: "C"))
        XCTAssertEqual(query[14], UInt8(ascii: "K"))
        XCTAssertEqual(Array(query.suffix(5)), [0x00, 0x00, 0x21, 0x00, 0x01])
    }

    /// Builds a synthetic node status response with the given (name, suffix, isGroup) entries.
    private func makeStatusResponse(_ entries: [(String, UInt8, Bool)]) -> Data {
        func paddedName(_ name: String) -> [UInt8] {
            // In a node status response each name is the plain 15-byte NetBIOS name padded with spaces.
            var bytes = [UInt8](name.utf8.prefix(15))
            bytes += [UInt8](repeating: 0x20, count: 15 - bytes.count)
            return bytes
        }

        var data: [UInt8] = [0x00, 0x01, 0x84, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00]
        // Answer name: a compression pointer to the name at offset 12 (it consumes the rest of the name).
        data += [0xC0, 0x0C]
        // Type NBSTAT (0x0021), class IN (1), TTL 0, then the RDATA length follows.
        data += [0x00, 0x21, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00]
        var rdata: [UInt8] = [UInt8(entries.count)]
        for (name, suffix, isGroup) in entries {
            rdata += paddedName(name)
            rdata.append(suffix)
            let flags: UInt16 = isGroup ? 0x8400 : 0x0400
            rdata.append(UInt8(flags >> 8))
            rdata.append(UInt8(flags & 0xFF))
        }
        let length = rdata.count
        data += [UInt8(length >> 8), UInt8(length & 0xFF)]
        data += rdata
        return Data(data)
    }

    func testParsesSyntheticNetBIOSResponse() {
        let reply = makeStatusResponse([("WORK-PC", 0x00, false), ("OFFICE", 0x00, true), ("WORK-PC", 0x20, false), ("OFFICE", 0x1C, true)])
        let names = NetBIOSCodec.parseStatusResponse(reply)
        XCTAssertEqual(names.count, 4)
        XCTAssertEqual(names[0].name, "WORK-PC")
        XCTAssertEqual(names[0].suffix, 0x00)
        XCTAssertFalse(names[0].isGroup)
        XCTAssertTrue(names[1].isGroup)
        XCTAssertEqual(names[3].suffix, 0x1C)

        let picked = NetBIOSCodec.workstation(from: names)
        XCTAssertEqual(picked.name, "WORK-PC")
        XCTAssertEqual(picked.workgroup, "OFFICE")
    }

    func testNetBIOSParserRejectsGarbage() {
        XCTAssertTrue(NetBIOSCodec.parseStatusResponse(Data()).isEmpty)
        XCTAssertTrue(NetBIOSCodec.parseStatusResponse(Data(repeating: 0x41, count: 20)).isEmpty)
        XCTAssertEqual(NetBIOSCodec.workstation(from: []).name, nil)
    }

    // MARK: SSDP

    func testSSDPSearchRequest() {
        let text = String(decoding: SSDPProtocol.searchRequest(), as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("M-SEARCH * HTTP/1.1\r\n"))
        XCTAssertTrue(text.contains("HOST: 239.255.255.250:1900\r\n"))
        XCTAssertTrue(text.contains("MAN: \"ssdp:discover\"\r\n"))
        XCTAssertTrue(text.contains("ST: ssdp:all\r\n"))
        XCTAssertTrue(text.hasSuffix("\r\n\r\n"))
    }

    func testSSDPResponseHeaders() {
        let reply = Data("HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=1800\r\nLOCATION: http://192.168.1.20:49152/description.xml\r\nSERVER: Linux/5.10 UPnP/1.0 Router/2.0\r\nST: upnp:rootdevice\r\n\r\n".utf8)
        XCTAssertEqual(SSDPProtocol.location(from: reply), "http://192.168.1.20:49152/description.xml")
        XCTAssertEqual(SSDPProtocol.server(from: reply), "Linux/5.10 UPnP/1.0 Router/2.0")
        XCTAssertNil(SSDPProtocol.location(from: Data("HTTP/1.1 200 OK\r\nLOCATION: ftp://x/y\r\n\r\n".utf8)))
        XCTAssertNil(SSDPProtocol.server(from: Data("HTTP/1.1 200 OK\r\n\r\n".utf8)))
    }
}
