package com.peekmyip.peek

import java.util.Locale

data class HttpInfo(val statusCode: Int?, val statusLine: String, val headers: Map<String, String>, val title: String?)
data class UpnpDevice(val friendlyName: String?, val manufacturer: String?, val modelName: String?, val modelNumber: String?, val modelDescription: String? = null, val udn: String? = null)
data class NetBiosName(val name: String, val suffix: Int, val isGroup: Boolean)

object BannerParsers {
    private val titleRegex = Regex("<title[^>]*>(.*?)</title>", setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL))
    private val genericTitles = setOf(
        "login", "log in", "sign in", "sign in to your account", "router login", "web interface", "welcome", "home",
        "admin", "administration", "401 unauthorized", "403 forbidden", "404 not found", "not found", "it works!",
        "apache2 ubuntu default page: it works", "apache2 default page: it works", "index of /", "redirecting...",
        "document moved", "moved permanently", "site not found", "default web site page", "iis windows server",
        "welcome to nginx!", "welcome to centos", "test page for the apache http server"
    )

    fun collapseWhitespace(text: String): String = text.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
    fun sanitize(text: String, limit: Int = 160): String {
        val filtered = text.filter { it == ' ' || it == '\t' || (it.code in 0x20 until 0x7F) || (it.code in 0xA0 until 0xFFFD) }
        val cleaned = collapseWhitespace(filtered)
        if (cleaned.length <= limit) return cleaned
        return cleaned.take(limit - 1).trim() + "…"
    }
    fun decodeEntities(input: String): String {
        if (!input.contains("&")) return input
        val sb = StringBuilder()
        var i = 0
        while (i < input.length) {
            val ch = input[i]
            if (ch == '&') {
                val semi = input.indexOf(';', i)
                if (semi in (i + 1)..(i + 11)) {
                    val entity = input.substring(i + 1, semi)
                    val decoded = decodeEntity(entity)
                    if (decoded != null) { sb.append(decoded); i = semi + 1; continue }
                }
            }
            sb.append(ch); i++
        }
        return sb.toString()
    }
    private fun decodeEntity(entity: String): String? {
        when (entity.lowercase()) {
            "amp" -> return "&"; "lt" -> return "<"; "gt" -> return ">"; "quot" -> return "\""; "apos" -> return "'"
            "nbsp" -> return " "; "ndash" -> return "–"; "mdash" -> return "—"; "middot" -> return "·"
        }
        return try {
            when {
                entity.startsWith("#x", true) -> String(Character.toChars(entity.drop(2).toInt(16)))
                entity.startsWith("#") -> String(Character.toChars(entity.drop(1).toInt()))
                else -> null
            }
        } catch (_: Exception) { null }
    }
    fun titleFromHtml(html: String): String? {
        val raw = titleRegex.find(html)?.groupValues?.getOrNull(1) ?: return null
        val cleaned = collapseWhitespace(decodeEntities(raw))
        return cleaned.ifEmpty { null }
    }
    fun parseHttp(data: ByteArray): HttpInfo? {
        if (data.isEmpty()) return null
        val text = String(data, Charsets.UTF_8)
        val sep = text.indexOf("\r\n\r\n").takeIf { it >= 0 }?.let { it to 4 } ?: text.indexOf("\n\n").takeIf { it >= 0 }?.let { it to 2 }
        val head = if (sep != null) text.substring(0, sep.first) else text
        val body = if (sep != null) text.substring(sep.first + sep.second) else ""
        val lines = head.lines()
        val first = lines.firstOrNull() ?: return null
        if (!first.uppercase().startsWith("HTTP/")) return null
        val headers = LinkedHashMap<String, String>()
        for (line in lines.drop(1)) {
            val colon = line.indexOf(':')
            if (colon <= 0) continue
            val key = line.substring(0, colon).trim().lowercase()
            val value = line.substring(colon + 1).trim()
            if (key.isNotEmpty() && !headers.containsKey(key)) headers[key] = value
        }
        val code = first.split(" ").filter { it.isNotEmpty() }.getOrNull(1)?.toIntOrNull()
        return HttpInfo(code, first, headers, if (body.isNotEmpty()) titleFromHtml(body) else null)
    }
    fun printableRuns(data: ByteArray, minimumLength: Int = 4): List<String> {
        val runs = ArrayList<String>()
        val sb = StringBuilder()
        for (b in data) {
            val v = b.toInt() and 0xFF
            if (v in 0x20..0x7E) sb.append(v.toChar()) else { if (sb.length >= minimumLength) runs.add(sb.toString()); sb.setLength(0) }
        }
        if (sb.length >= minimumLength) runs.add(sb.toString())
        return runs
    }
    fun summarizeSsh(banner: String): String? {
        val trimmed = banner.trim()
        if (!trimmed.uppercase().startsWith("SSH-")) return sanitize(trimmed, 100)
        val pieces = trimmed.split(" ", limit = 2)
        val proto = pieces.getOrElse(0) { "" }
        val comment = pieces.getOrNull(1)?.trim() ?: ""
        var software = proto
        val firstDash = software.indexOf('-')
        if (firstDash >= 0) {
            val second = software.indexOf('-', firstDash + 1)
            if (second >= 0) software = software.substring(second + 1)
        }
        software = software.replace('_', ' ')
        return sanitize(if (comment.isEmpty()) software else "$software $comment", 100)
    }
    fun summarizeRtsp(data: ByteArray): String? {
        val lines = String(data, Charsets.UTF_8).lines().filter { it.isNotEmpty() }
        val first = lines.firstOrNull() ?: return null
        if (!first.uppercase().startsWith("RTSP/")) return null
        val parts = arrayListOf(first)
        for (line in lines.drop(1)) {
            if (line.lowercase().startsWith("server:")) {
                val v = line.substring(7).trim(); if (v.isNotEmpty()) parts.add(v); break
            }
        }
        return sanitize(parts.joinToString(" · "), 120)
    }
    fun summarize(kind: BannerKind, data: ByteArray, port: Int): String? = when (kind) {
        BannerKind.http -> {
            val info = parseHttp(data)
            if (info == null) printableRuns(data, 3).joinToString(" ").takeIf { it.isNotEmpty() }?.let { sanitize(it, 120) }
            else {
                val parts = ArrayList<String>()
                if (!info.title.isNullOrEmpty()) parts.add(info.title)
                val server = info.headers["server"]
                if (!server.isNullOrEmpty() && !parts.contains(server)) parts.add(server)
                if (parts.isEmpty()) parts.add(info.statusLine)
                else if (info.statusCode != null && info.statusCode >= 400 && !info.title.isNullOrEmpty()) parts[0] = "${info.title} (${info.statusCode})"
                sanitize(parts.joinToString(" · "), 120)
            }
        }
        BannerKind.rtsp -> summarizeRtsp(data)
        BannerKind.line -> {
            val first = String(data, Charsets.UTF_8).lines().firstOrNull() ?: ""
            when (port) { 22 -> summarizeSsh(first); 21 -> sanitize(first, 110).ifEmpty { null }; else -> sanitize(first, 120).ifEmpty { null } }
        }
        BannerKind.telnet -> printableRuns(data, 4).joinToString(" ").takeIf { it.isNotEmpty() }?.let { sanitize(it, 120) }
        BannerKind.none -> null
    }
    fun deviceNameFromHttpBanner(banner: String?): String? {
        if (banner.isNullOrEmpty()) return null
        var title = banner.substringBefore(" · ")
        title = title.replace(Regex("\\s*\\(\\d{3}\\)\\s*$"), "")
        title = sanitize(title, 64)
        if (title.length < 3) return null
        fun generic(value: String): Boolean {
            val lower = value.lowercase()
            if (lower.startsWith("http/")) return true
            if (lower in genericTitles) return true
            return lower.contains("404") && lower.contains("not found")
        }
        if (generic(title)) return null
        for (suffix in listOf(" - login", " | login", " - sign in", " | sign in", " - router login", " | router login")) {
            if (title.lowercase().endsWith(suffix) && title.length > suffix.length + 2) { title = title.dropLast(suffix.length).trim(); break }
        }
        return title.takeIf { it.length >= 3 && !generic(it) }
    }
    fun parseUpnpDescription(xml: String): UpnpDevice {
        fun value(tag: String): String? {
            val m = Regex("<(?:[A-Za-z0-9_-]+:)?$tag(?:\\s[^>]*)?>(.*?)</(?:[A-Za-z0-9_-]+:)?$tag>", setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)).find(xml) ?: return null
            return collapseWhitespace(decodeEntities(m.groupValues[1])).ifEmpty { null }
        }
        return UpnpDevice(value("friendlyName"), value("manufacturer"), value("modelName"), value("modelNumber"), value("modelDescription"), value("UDN"))
    }
}

object NetBiosCodec {
    fun statusQuery(): ByteArray {
        val name = ByteArray(16) { 0x20 }
        name[0] = '*'.code.toByte(); name[15] = 0
        val out = ArrayList<Byte>()
        for (b in byteArrayOf(0x50, 0x45, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0x20)) out.add(b)
        for (b in name) { out.add(('A'.code + ((b.toInt() and 0xFF) shr 4)).toByte()); out.add(('A'.code + (b.toInt() and 0x0F)).toByte()) }
        for (b in byteArrayOf(0, 0, 0x21, 0, 1)) out.add(b)
        return out.toByteArray()
    }
    private fun skipName(bytes: ByteArray, start: Int): Int? {
        var offset = start
        while (offset < bytes.size) {
            val length = bytes[offset].toInt() and 0xFF
            if (length == 0) return offset + 1
            if (length and 0xC0 == 0xC0) return if (offset + 2 <= bytes.size) offset + 2 else null
            offset += 1 + length
        }
        return null
    }
    fun parseStatusResponse(data: ByteArray): List<NetBiosName> {
        if (data.size < 12) return emptyList()
        val answerCount = ((data[6].toInt() and 0xFF) shl 8) or (data[7].toInt() and 0xFF)
        if (answerCount <= 0) return emptyList()
        val questionCount = ((data[4].toInt() and 0xFF) shl 8) or (data[5].toInt() and 0xFF)
        var offset = 12
        repeat(questionCount) { offset = (skipName(data, offset) ?: return emptyList()) + 4; if (offset > data.size) return emptyList() }
        val names = ArrayList<NetBiosName>()
        repeat(answerCount) {
            offset = skipName(data, offset) ?: return names
            if (offset + 10 > data.size) return names
            val type = ((data[offset].toInt() and 0xFF) shl 8) or (data[offset + 1].toInt() and 0xFF)
            val rdLength = ((data[offset + 8].toInt() and 0xFF) shl 8) or (data[offset + 9].toInt() and 0xFF)
            offset += 10
            if (offset + rdLength > data.size) return names
            if (type == 0x0021 && rdLength >= 1) {
                val count = data[offset].toInt() and 0xFF
                var cursor = offset + 1
                repeat(count) {
                    if (cursor + 18 > offset + rdLength) return@repeat
                    val raw = String(data, cursor, 15, Charsets.US_ASCII).trim { it == '\u0000' || it == ' ' }
                    val suffix = data[cursor + 15].toInt() and 0xFF
                    val flags = ((data[cursor + 16].toInt() and 0xFF) shl 8) or (data[cursor + 17].toInt() and 0xFF)
                    if (raw.isNotEmpty() && raw != "*") names.add(NetBiosName(raw, suffix, (flags and 0x8000) != 0))
                    cursor += 18
                }
            }
            offset += rdLength
        }
        return names
    }
    fun workstation(names: List<NetBiosName>): Pair<String?, String?> {
        val workstation = names.firstOrNull { it.suffix == 0 && !it.isGroup }?.name
        val workgroup = names.firstOrNull { (it.suffix == 0 && it.isGroup) || it.suffix == 0x1C }?.name
        return workstation to workgroup?.takeIf { it != workstation }
    }
}

object SsdpProtocol {
    fun searchRequest(st: String = "ssdp:all", mx: Int = 1): ByteArray =
        "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: $mx\r\nST: $st\r\nUSER-AGENT: Peek/1.0 UPnP/1.1\r\n\r\n".toByteArray()
    fun location(data: ByteArray): String? = header(data, "location")?.takeIf { it.lowercase().startsWith("http://") }
    fun server(data: ByteArray): String? = header(data, "server")?.take(120)
    private fun header(data: ByteArray, name: String): String? {
        for (line in String(data, Charsets.UTF_8).lines()) {
            val idx = line.indexOf(':')
            if (idx > 0 && line.substring(0, idx).trim().lowercase() == name) return line.substring(idx + 1).trim().ifEmpty { null }
        }
        return null
    }
}

object SnmpProbe {
    private val sysDescrOid = longArrayOf(1, 3, 6, 1, 2, 1, 1, 1, 0)
    private val sysNameOid = longArrayOf(1, 3, 6, 1, 2, 1, 1, 5, 0)
    data class SystemInfo(val name: String?, val description: String?)

    private fun tlv(tag: Int, content: ByteArray): ByteArray {
        val len = encodeLength(content.size)
        return byteArrayOf(tag.toByte()) + len + content
    }
    private fun encodeLength(length: Int): ByteArray {
        if (length < 0x80) return byteArrayOf(length.toByte())
        var v = length; val parts = ArrayList<Byte>()
        while (v > 0) { parts.add(0, (v and 0xFF).toByte()); v = v shr 8 }
        return byteArrayOf((0x80 or parts.size).toByte()) + parts.toByteArray()
    }
    private fun integer(value: Int): ByteArray {
        var n = value; val parts = ArrayList<Byte>()
        do { parts.add(0, (n and 0xFF).toByte()); n = n shr 8 } while (n > 0)
        if ((parts.first().toInt() and 0x80) != 0) parts.add(0, 0)
        return tlv(0x02, parts.toByteArray())
    }
    private fun octet(bytes: ByteArray): ByteArray = tlv(0x04, bytes)
    private fun encodeOid(arcs: LongArray): ByteArray {
        val body = ArrayList<Byte>()
        body.add((arcs[0] * 40 + (arcs.getOrElse(1) { 0 })).toByte())
        for (arc in arcs.drop(2)) {
            var v = arc; val chunk = ArrayList<Byte>(); chunk.add((v and 0x7F).toByte()); v = v shr 7
            while (v > 0) { chunk.add(0, ((v and 0x7F) or 0x80).toByte()); v = v shr 7 }
            body.addAll(chunk)
        }
        return tlv(0x06, body.toByteArray())
    }
    private fun varbind(oid: LongArray): ByteArray = tlv(0x30, encodeOid(oid) + tlv(0x05, ByteArray(0)))
    fun getRequest(community: String = "public", requestId: Int = 1): ByteArray {
        val varbinds = varbind(sysDescrOid) + varbind(sysNameOid)
        val pdu = tlv(0xA0, integer(requestId) + integer(0) + integer(0) + tlv(0x30, varbinds))
        return tlv(0x30, integer(0) + octet(community.toByteArray()) + pdu)
    }
    private class Reader(val b: ByteArray, var i: Int = 0) {
        fun readTlv(): Pair<Int, ByteArray>? {
            if (i >= b.size) return null
            val tag = b[i++].toInt() and 0xFF
            if (i >= b.size) return null
            val first = b[i++].toInt() and 0xFF
            var len = first
            if (first and 0x80 != 0) {
                val count = first and 0x7F
                if (count !in 1..4 || i + count > b.size) return null
                len = 0
                repeat(count) { len = (len shl 8) or (b[i++].toInt() and 0xFF) }
            }
            if (len < 0 || i + len > b.size) return null
            val value = b.copyOfRange(i, i + len); i += len
            return tag to value
        }
    }
    private fun intValue(b: ByteArray): Int? { if (b.isEmpty() || b.size > 4) return null; var v = 0; for (x in b) v = (v shl 8) or (x.toInt() and 0xFF); return v }
    private fun decodeOid(bytes: ByteArray): String? {
        if (bytes.isEmpty()) return null
        val first = bytes[0].toInt() and 0xFF
        val arcs = ArrayList<Long>(); arcs.add((first / 40).toLong()); arcs.add((first % 40).toLong())
        var current = 0L; var inProgress = false
        for (j in 1 until bytes.size) {
            val x = bytes[j].toInt() and 0xFF
            current = (current shl 7) or (x and 0x7F).toLong(); inProgress = true
            if (x and 0x80 == 0) { arcs.add(current); current = 0; inProgress = false }
        }
        return if (inProgress) null else arcs.joinToString(".")
    }
    private fun clean(raw: String?): String? {
        if (raw == null) return null
        val text = raw.map { ch -> if (ch.code >= 32 && ch.code != 127) ch else ' ' }.joinToString("").trim().split(Regex("\\s+")).joinToString(" ")
        return text.ifEmpty { null }?.take(80)
    }
    fun parseResponse(data: ByteArray): Map<String, String> {
        val outer = Reader(data).readTlv() ?: return emptyMap()
        if (outer.first != 0x30) return emptyMap()
        val body = Reader(outer.second)
        val version = body.readTlv() ?: return emptyMap(); if (version.first != 0x02) return emptyMap()
        val vn = intValue(version.second) ?: return emptyMap(); if (vn != 0 && vn != 1) return emptyMap()
        val community = body.readTlv() ?: return emptyMap(); if (community.first != 0x04) return emptyMap()
        val pdu = body.readTlv() ?: return emptyMap(); if (pdu.first != 0xA2) return emptyMap()
        val pr = Reader(pdu.second)
        val rid = pr.readTlv() ?: return emptyMap(); if (rid.first != 0x02) return emptyMap()
        val es = pr.readTlv() ?: return emptyMap(); if (es.first != 0x02 || intValue(es.second) != 0) return emptyMap()
        val ei = pr.readTlv() ?: return emptyMap(); if (ei.first != 0x02) return emptyMap()
        val list = pr.readTlv() ?: return emptyMap(); if (list.first != 0x30) return emptyMap()
        val lr = Reader(list.second); val values = LinkedHashMap<String, String>()
        while (true) {
            val binding = lr.readTlv() ?: break; if (binding.first != 0x30) continue
            val br = Reader(binding.second)
            val oid = br.readTlv() ?: continue; if (oid.first != 0x06) continue
            val oidText = decodeOid(oid.second) ?: continue
            val value = br.readTlv() ?: continue
            if (value.first == 0x04) clean(String(value.second, Charsets.UTF_8))?.let { values[oidText] = it }
        }
        return values
    }
    fun system(data: ByteArray): SystemInfo { val v = parseResponse(data); return SystemInfo(v["1.3.6.1.2.1.1.5.0"], v["1.3.6.1.2.1.1.1.0"]) }
}
