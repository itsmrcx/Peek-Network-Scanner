package com.peekmyip.peek

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Date

/** Pure-Kotlin checks for the logic shared with the iOS app. No Android framework is needed here. */
class PeekCoreTest {

    // MARK: IPv4

    @Test fun ipv4ParsesAndFormats() {
        val address = IPv4Address.parse("192.168.1.42")
        assertNotNull(address)
        assertEquals("192.168.1.42", address!!.string)
        assertNull(IPv4Address.parse("192.168.1"))
        assertNull(IPv4Address.parse("192.168.1.256"))
        assertNull(IPv4Address.parse("192.168.01.4"))
        assertNull(IPv4Address.parse("hello"))
    }

    @Test fun subnetMathMatchesTheNetmask() {
        val subnet = IPv4Subnet.from(IPv4Address.parse("192.168.1.42")!!, IPv4Address.parse("255.255.255.0")!!)!!
        assertEquals("192.168.1.0/24", subnet.cidrLabel)
        assertEquals("192.168.1.255", subnet.broadcastAddress.string)
        assertEquals(24, subnet.prefix)
        assertEquals(254, subnet.usableHostCount)
        assertTrue(subnet.contains(IPv4Address.parse("192.168.1.1")!!))
        assertFalse(subnet.contains(IPv4Address.parse("192.168.2.1")!!))
        assertNull(IPv4Subnet.from(IPv4Address.parse("192.168.1.1")!!, IPv4Address.parse("255.0.255.0")!!))
    }

    @Test fun subnetListsUsableHostsOnly() {
        val subnet = IPv4Subnet(IPv4Address.parse("192.168.1.42")!!, 24)
        val hosts = subnet.scanAddresses(1022).map { it.string }
        assertEquals(254, hosts.size)
        assertEquals("192.168.1.1", hosts.first())
        assertEquals("192.168.1.254", hosts.last())
        assertFalse(hosts.contains("192.168.1.0"))
        assertFalse(hosts.contains("192.168.1.255"))
    }

    @Test fun largeSubnetsAreClippedToASlice() {
        val subnet = IPv4Subnet(IPv4Address.parse("172.16.5.10")!!, 16)
        val slice = subnet.scanAddresses(1022).map { it.string }
        assertEquals(254, slice.size)
        assertEquals("172.16.5.1", slice.first())
        assertEquals("172.16.5.254", slice.last())
    }

    @Test fun slash31AndSlash32() {
        assertEquals(listOf("10.0.0.0", "10.0.0.1"), IPv4Subnet(IPv4Address.parse("10.0.0.0")!!, 31).scanAddresses().map { it.string })
        assertEquals(listOf("10.0.0.7"), IPv4Subnet(IPv4Address.parse("10.0.0.7")!!, 32).scanAddresses().map { it.string })
    }

    // MARK: OUI / BLE catalogs

    @Test fun ouiLookupFindsMaker() {
        assertEquals("Apple", OUILookup.vendor("A4:5E:60:11:22:33"))
        assertEquals("Apple", OUILookup.vendor("a4-5e-60-11-22-33"))
        assertNull(OUILookup.vendor("not a mac"))
        // Locally administered bit set: never looked up.
        assertNull(OUILookup.vendor("02:5E:60:11:22:33"))
    }

    @Test fun bleCompanyAndUuidLookups() {
        assertEquals("Microsoft", BleSignal.companyName(byteArrayOf(0x06, 0x00, 0x01, 0x09)))
        assertEquals("Apple, Inc.", BleSignal.companyName(byteArrayOf(0x4C, 0x00)))
        assertNull(BleSignal.companyName(byteArrayOf(0x01)))
        assertEquals("0000180D-0000-1000-8000-00805F9B34FB", BleSignal.canonicalUuid("180D"))
        assertEquals("0000180D-0000-1000-8000-00805F9B34FB", BleSignal.canonicalUuid("0x180d"))
        assertEquals("180D", BleSignal.shortUuid("180d"))
        assertEquals("Heart Rate", BleSignal.serviceName("180D"))
        assertEquals("Heart Rate", BleSignal.serviceDisplayName("0000180d-0000-1000-8000-00805f9b34fb"))
        assertEquals("180D", BleSignal.shortUuid("180D"))
        assertNull(BleSignal.serviceName("ABCD"))
        assertTrue(BleSignal.serviceDisplayName("ABCD").startsWith("Service 0xABCD"))
        assertEquals("0A 1B FF", BleSignal.hexString(byteArrayOf(0x0A, 0x1B, 0xFF.toByte())))
    }

    @Test fun bleClassificationAndSignalMath() {
        assertEquals(BleKind.headphones, BleSignal.classify("WH-1000XM5", emptyList()))
        assertEquals(BleKind.health, BleSignal.classify(null, listOf("180D")))
        assertEquals(BleKind.keyboard, BleSignal.classify("MX Master 3", listOf("1812")))
        assertEquals(BleKind.unknown, BleSignal.classify(null, emptyList()))
        assertEquals(4, BleSignal.bars(-50.0))
        assertEquals(3, BleSignal.bars(-60.0))
        assertEquals(2, BleSignal.bars(-75.0))
        assertEquals(1, BleSignal.bars(-90.0))
        assertEquals("Excellent", BleSignal.qualityLabel(-50.0))
        assertEquals(1.0, BleSignal.estimatedDistance(-59.0, null), 0.05)
        assertEquals(1.995, BleSignal.estimatedDistance(-65.0, -59), 0.01)
        assertEquals(0.355, BleSignal.estimatedDistance(-50.0, -59), 0.01)
        assertEquals("Right here", BleSignal.proximityLabel(0.4))
        assertEquals("In the room", BleSignal.proximityLabel(4.0))
        assertEquals("Further away", BleSignal.proximityLabel(25.0))
        assertEquals(-59.9, BleSignal.smoothed(-59.0, -62, 4), 0.001)
        assertEquals(-62.0, BleSignal.smoothed(-59.0, -62, 0), 0.001)
    }

    @Test fun manufacturerDataSplitsCompanyAndPayload() {
        val info = bleManufacturer(byteArrayOf(0x4C, 0x00, 0x02, 0x15))!!
        assertEquals(0x004C, info.companyId)
        assertEquals("Apple, Inc.", info.companyName)
        assertEquals(listOf(0x02, 0x15), info.payload.map { it.toInt() and 0xFF })
        assertNull(bleManufacturer(byteArrayOf(0x01)))
    }

    // MARK: Banners and protocols

    @Test fun httpBannerParsing() {
        val raw = "HTTP/1.1 200 OK\r\nServer: nginx/1.24\r\nContent-Type: text/html\r\n\r\n<html><head><title>Living Room &amp; TV</title></head></html>"
        val info = BannerParsers.parseHttp(raw.toByteArray())!!
        assertEquals(200, info.statusCode)
        assertEquals("nginx/1.24", info.headers["server"])
        assertEquals("Living Room & TV", info.title)
        assertNull(BannerParsers.parseHttp("SSH-2.0-OpenSSH_9.6".toByteArray()))
        assertEquals("Living Room & TV", BannerParsers.deviceNameFromHttpBanner("Living Room & TV · nginx"))
        assertNull(BannerParsers.deviceNameFromHttpBanner("HTTP/1.1 200 OK"))
        assertNull(BannerParsers.deviceNameFromHttpBanner("404 Not Found"))
    }

    @Test fun entityDecoding() {
        assertEquals("Tom & Jerry's \"show\" <3", BannerParsers.decodeEntities("Tom &amp; Jerry&#39;s &quot;show&quot; &lt;3"))
        assertEquals("A B", BannerParsers.decodeEntities("A&nbsp;B"))
    }

    @Test fun netBiosNamesAndWorkstation() {
        val names = listOf(
            NetBiosName("OFFICE-PC", 0, false),
            NetBiosName("WORKGROUP", 0, true),
            NetBiosName("OFFICE-PC", 0x20, false)
        )
        val (workstation, workgroup) = NetBiosCodec.workstation(names)
        assertEquals("OFFICE-PC", workstation)
        assertEquals("WORKGROUP", workgroup)
        assertTrue(NetBiosCodec.statusQuery().size > 40)
        assertTrue(NetBiosCodec.parseStatusResponse(ByteArray(4)).isEmpty())
    }

    @Test fun ssdpHeaders() {
        val reply = "HTTP/1.1 200 OK\r\nLOCATION: http://192.168.1.20:49152/description.xml\r\nSERVER: Linux/5 UPnP/1.1 Router/1.0\r\nST: upnp:rootdevice\r\n\r\n".toByteArray()
        assertEquals("http://192.168.1.20:49152/description.xml", SsdpProtocol.location(reply))
        assertEquals("Linux/5 UPnP/1.1 Router/1.0", SsdpProtocol.server(reply))
        assertNull(SsdpProtocol.location("HTTP/1.1 200 OK\r\nLOCATION: ftp://x\r\n\r\n".toByteArray()))
    }

    @Test fun upnpDescriptionParsing() {
        val xml = """<root><device><friendlyName>Living Room TV</friendlyName><manufacturer>Samsung</manufacturer>
            <modelName>UE55</modelName><modelNumber>2020</modelNumber><UDN>uuid:abc</UDN></device></root>"""
        val upnp = BannerParsers.parseUpnpDescription(xml)
        assertEquals("Living Room TV", upnp.friendlyName)
        assertEquals("Samsung", upnp.manufacturer)
        assertEquals("UE55", upnp.modelName)
        assertEquals("2020", upnp.modelNumber)
        assertEquals("uuid:abc", upnp.udn)
    }

    @Test fun snmpRequestEncodesAsSequence() {
        val request = SnmpProbe.getRequest()
        assertEquals(0x30, request[0].toInt() and 0xFF)
        assertTrue(request.size in 40..120)
        assertTrue(SnmpProbe.parseResponse(ByteArray(0)).isEmpty())
        assertTrue(SnmpProbe.parseResponse(byteArrayOf(1, 2, 3)).isEmpty())
    }

    // MARK: Device naming and classification

    @Test fun deviceNameRules() {
        assertNull(LocalDevice.prettyDeviceName("unknown"))
        assertNull(LocalDevice.prettyDeviceName("192.168.1.5"))
        assertNull(LocalDevice.prettyDeviceName("aa:bb:cc:dd:ee:ff"))
        assertNull(LocalDevice.prettyDeviceName("  "))
        assertEquals("Living Room TV", LocalDevice.prettyDeviceName("Living Room TV.local"))
        assertEquals("iPhone de Marco", LocalDevice.prettyDeviceName("  iPhone   de Marco "))
        assertEquals("HP", LocalDevice.shortMakerName("HP Inc."))
        assertEquals("Raspberry Pi", LocalDevice.shortMakerName("Raspberry Pi Foundation"))
        assertEquals("Synology", LocalDevice.shortMakerName("Synology Incorporated"))
    }

    @Test fun fallbackNamesAndMakerHints() {
        val gateway = LocalDevice(identityKey = "ip:192.168.1.1", ip = "192.168.1.1").apply { isGateway = true }
        assertEquals("Router", gateway.resolvedName)
        val tv = LocalDevice(identityKey = "ip:192.168.1.20", ip = "192.168.1.20").apply { vendor = "Samsung Electronics"; hostname = "Living Room TV"; kind = DeviceKind.tv }
        assertEquals("Samsung tv", tv.fallbackName)
        assertEquals("Living Room TV", tv.resolvedName)
        assertEquals("Raspberry Pi", MakerHints.vendor(listOf("raspberrypi.local", "Living Room TV")))
        assertEquals("Espressif", MakerHints.vendor(listOf("ESP-32 sensor", "esp32")))
        assertNull(MakerHints.vendor(listOf("Samsung TV", "UE55")))
        // Without a phone-maker vendor hint, the name and model decide the type.
        val setTop = LocalDevice(identityKey = "ip:192.168.1.21", ip = "192.168.1.21").apply { hostname = "BRAVIA 4K"; model = "XR-55" }
        assertEquals(DeviceKind.tv, DeviceClassifier.classify(setTop))
        val console = LocalDevice(identityKey = "ip:192.168.1.22", ip = "192.168.1.22").apply { hostname = "Xbox Series X" }
        assertEquals(DeviceKind.console, DeviceClassifier.classify(console))
    }

    @Test fun riskyPortSelection() {
        val low = OpenPort(80, "HTTP", RiskLevel.low, PortCategory.web)
        val high = OpenPort(3389, "RDP", RiskLevel.high, PortCategory.remoteAccess)
        val critical = OpenPort(23, "Telnet", RiskLevel.critical, PortCategory.remoteAccess)
        val device = LocalDevice(identityKey = "ip:10.0.0.5", ip = "10.0.0.5").apply { openPorts = listOf(low, high, critical) }
        assertEquals(23, device.highestRiskPort?.port)
        assertEquals(RiskLevel.critical, PortCatalog.info(23).risk)
        assertEquals(RiskLevel.low, PortCatalog.info(9999).risk)
    }

    // MARK: Security audit

    @Test fun securityScoreDeductsForRiskyPortsAndUnconfirmedDevices() {
        val router = LocalDevice(identityKey = "ip:192.168.1.1", ip = "192.168.1.1").apply {
            isGateway = true
            openPorts = listOf(
                OpenPort(23, "Telnet", RiskLevel.critical, PortCategory.remoteAccess),
                OpenPort(3389, "RDP", RiskLevel.high, PortCategory.remoteAccess),
                OpenPort(445, "SMB", RiskLevel.medium, PortCategory.fileSharing),
                OpenPort(80, "HTTP", RiskLevel.low, PortCategory.web)
            )
        }
        val report = SecurityAudit.evaluate(listOf(router), emptyMap(), Date())
        assertEquals(69, report.score)
        assertEquals(SecurityRating.attention, report.rating)
        assertEquals(1, report.unconfirmedCount)
        assertEquals(2, report.exposedPortCount)
        assertEquals(1, report.criticalCount)
        assertEquals(1, report.highCount)
        assertEquals(1, report.mediumCount)
        assertTrue(report.findings.any { it.id == "port-ip:192.168.1.1-23" && it.severity == AuditSeverity.critical })
        assertTrue(report.findings.any { it.id == "router-admin-80" && it.severity == AuditSeverity.info })
    }

    @Test fun confirmedCleanNetworkScoresHundred() {
        val laptop = LocalDevice(identityKey = "ip:192.168.1.7", ip = "192.168.1.7").apply {
            openPorts = listOf(OpenPort(80, "HTTP", RiskLevel.low, PortCategory.web))
        }
        val annotation = DeviceAnnotation(key = laptop.identityKey, isTrusted = true)
        val report = SecurityAudit.evaluate(listOf(laptop), mapOf(laptop.identityKey to annotation), Date())
        assertEquals(100, report.score)
        assertEquals(SecurityRating.secure, report.rating)
        assertEquals(0, report.unconfirmedCount)
        assertTrue(report.findings.any { it.id == "trust-good" })
        assertTrue(report.findings.any { it.id == "ports-good" })
        assertEquals(0, report.exposedPortCount)
    }

    @Test fun trustPenaltyIsCappedAt25() {
        val devices = (1..9).map { LocalDevice(identityKey = "ip:10.0.0.$it", ip = "10.0.0.$it") }
        val report = SecurityAudit.evaluate(devices, emptyMap(), null)
        assertEquals(75, report.score)
        assertEquals(9, report.unconfirmedCount)
        assertEquals(SecurityRating.fair, report.rating)
        assertEquals(SecurityReport.empty, SecurityAudit.evaluate(emptyList(), emptyMap(), null))
    }

    // MARK: Formatters

    @Test fun relativeTimeLabels() {
        val now = Date(1_700_000_000_000)
        fun ago(seconds: Long) = Formatters.relativeTime(Date(now.time - seconds * 1000), now)
        assertEquals("just now", ago(0))
        assertEquals("just now", ago(44))
        assertEquals("a minute ago", ago(60))
        assertEquals("2 min ago", ago(120))
        assertEquals("59 min ago", ago(3540))
        assertEquals("1 hour ago", ago(3600))
        assertEquals("5 hours ago", ago(5 * 3600))
        assertEquals("yesterday", ago(26 * 3600))
        assertEquals("10 days ago", ago(10 * 86400))
    }

    @Test fun measurementFormatting() {
        assertEquals("Not measured", Formatters.milliseconds(null))
        assertEquals("4.2 ms", Formatters.milliseconds(4.24))
        assertEquals("18 ms", Formatters.milliseconds(17.6))
        assertEquals("n/a", Formatters.latencyShort(null))
        assertEquals("Not available", Formatters.rssi(null))
        assertEquals("-62 dBm", Formatters.rssi(-62))
        assertEquals("9.50", Formatters.mbits(9.5))
        assertEquals("42.1", Formatters.mbits(42.1))
        assertEquals("123", Formatters.mbits(123.4))
        assertEquals("Never", Formatters.clockTime(null))
    }
}
