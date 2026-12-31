package com.peekmyip.peek

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.MulticastSocket
import java.net.NetworkInterface
import java.net.Socket
import java.net.URL
import java.nio.channels.SelectionKey
import java.nio.channels.Selector
import java.nio.channels.SocketChannel
import java.util.Locale
import kotlin.math.min

/** Fast non-blocking TCP connect sweep using one NIO selector. */
object NioTcpProbe {
    data class Hit(val latencyMs: Double)
    private data class Pending(val host: String, val port: Int, val startedNs: Long)

    fun probe(
        targets: List<Pair<String, Int>>,
        timeoutMs: Int = 550,
        concurrency: Int = 360,
        onProgress: (done: Int, total: Int) -> Unit = { _, _ -> }
    ): Map<String, MutableMap<Int, Hit>> {
        val result = HashMap<String, MutableMap<Int, Hit>>()
        if (targets.isEmpty()) return result
        val total = targets.size
        var done = 0
        val selector = Selector.open()
        val pending = ArrayDeque(targets)
        val active = HashMap<SelectionKey, Pending>()
        val timeoutNs = timeoutMs * 1_000_000L
        try {
            while (pending.isNotEmpty() || active.isNotEmpty()) {
                while (pending.isNotEmpty() && active.size < concurrency) {
                    val (host, port) = pending.removeFirst()
                    var channel: SocketChannel? = null
                    try {
                        val address = InetAddress.getByName(host)
                        channel = SocketChannel.open()
                        channel.configureBlocking(false)
                        val key = channel.register(selector, SelectionKey.OP_CONNECT)
                        key.attach(Pending(host, port, System.nanoTime()))
                        active[key] = key.attachment() as Pending
                        channel.connect(InetSocketAddress(address, port))
                        if (channel.isConnected) {
                            // Loopback and some cached routes finish immediately.
                            result.getOrPut(host) { LinkedHashMap() }[port] = Hit((System.nanoTime() - (key.attachment() as Pending).startedNs) / 1_000_000.0)
                            active.remove(key); key.cancel(); channel.close(); done++
                        } else if (!channel.isConnectionPending) {
                            active.remove(key); key.cancel(); channel.close(); done++
                        }
                    } catch (_: Exception) {
                        try { channel?.close() } catch (_: Exception) {}
                        done++
                    }
                }
                val now = System.nanoTime()
                val it = active.entries.iterator()
                while (it.hasNext()) {
                    val e = it.next()
                    if (now - e.value.startedNs >= timeoutNs) {
                        try { e.key.cancel(); e.key.channel().close() } catch (_: Exception) {}
                        it.remove(); done++
                    }
                }
                if (active.isEmpty() && pending.isEmpty()) break
                selector.select(20)
                val selected = selector.selectedKeys()
                val sk = selected.iterator()
                while (sk.hasNext()) {
                    val key = sk.next(); sk.remove()
                    val p = active.remove(key) ?: continue
                    try {
                        val channel = key.channel() as SocketChannel
                        if (key.isValid && channel.finishConnect()) {
                            val elapsed = (System.nanoTime() - p.startedNs) / 1_000_000.0
                            result.getOrPut(p.host) { LinkedHashMap() }[p.port] = Hit(elapsed)
                        }
                    } catch (_: Exception) {
                    } finally {
                        try { key.cancel(); key.channel().close() } catch (_: Exception) {}
                        done++
                    }
                }
                onProgress(min(done, total), total)
            }
        } finally {
            try { selector.close() } catch (_: Exception) {}
        }
        onProgress(total, total)
        return result
    }
}

object TcpProbe {
    fun fetchBanner(host: String, port: Int, kind: BannerKind, timeoutMs: Int = 1000): String? {
        if (kind == BannerKind.none) return null
        return try {
            Socket().use { socket ->
                socket.tcpNoDelay = true
                socket.connect(InetSocketAddress(InetAddress.getByName(host), port), 600)
                when (kind) {
                    BannerKind.http -> {
                        val req = "GET / HTTP/1.1\r\nHost: $host\r\nUser-Agent: Peek/1.0 (Android)\r\nAccept: text/html,application/xhtml+xml,*/*;q=0.8\r\nAccept-Language: en\r\nConnection: close\r\n\r\n"
                        socket.getOutputStream().write(req.toByteArray()); socket.getOutputStream().flush()
                    }
                    BannerKind.rtsp -> {
                        val req = "OPTIONS rtsp://$host:$port/ RTSP/1.0\r\nCSeq: 1\r\nUser-Agent: Peek/1.0\r\n\r\n"
                        socket.getOutputStream().write(req.toByteArray()); socket.getOutputStream().flush()
                    }
                    else -> {}
                }
                val start = System.currentTimeMillis()
                val out = ByteArrayOutputStream()
                val buffer = ByteArray(4096)
                val input: InputStream = socket.getInputStream()
                while (System.currentTimeMillis() - start < timeoutMs && out.size() < 12000) {
                    socket.soTimeout = ((timeoutMs - (System.currentTimeMillis() - start)).coerceAtLeast(100)).toInt()
                    val n = try { input.read(buffer) } catch (_: Exception) { -1 }
                    if (n < 0) break
                    out.write(buffer, 0, n)
                    if (looksComplete(kind, out.toByteArray())) break
                }
                BannerParsers.summarize(kind, out.toByteArray(), port)
            }
        } catch (_: Exception) { null }
    }

    private fun looksComplete(kind: BannerKind, buffer: ByteArray): Boolean = when (kind) {
        BannerKind.line -> buffer.contains('\n'.code.toByte()) || buffer.size >= 512
        BannerKind.telnet -> buffer.size >= 256
        BannerKind.rtsp -> buffer.size >= 1024 || String(buffer, Charsets.ISO_8859_1).contains("\r\n\r\n")
        BannerKind.http -> {
            val text = String(buffer, Charsets.UTF_8)
            if (!text.contains("\r\n\r\n")) buffer.size >= 400 && !text.uppercase().startsWith("HTTP/")
            else {
                val title = BannerParsers.titleFromHtml(text)
                if (!title.isNullOrEmpty()) true
                else if (buffer.size > 1800) true
                else {
                    val lower = text.lowercase()
                    lower.contains("<head") && lower.contains("</head>") && !lower.contains("<title")
                }
            }
        }
        BannerKind.none -> true
    }

    suspend fun reverseDns(ip: String, timeoutMs: Long = 900): String? = withTimeoutOrNull(timeoutMs) {
        withContext(Dispatchers.IO) {
            try {
                val name = InetAddress.getByName(ip).canonicalHostName.trim(' ', '.')
                if (name.isEmpty() || name == ip || name.lowercase() == "localhost" || name.lowercase().startsWith("localhost.")) null else name
            } catch (_: Exception) { null }
        }
    }
}

data class UdpDatagram(val host: String, val data: ByteArray)

object UdpProbe {
    fun exchange(host: String, port: Int, payload: ByteArray, timeoutMs: Int, maxResponses: Int = 4): List<UdpDatagram> {
        val replies = ArrayList<UdpDatagram>()
        try {
            DatagramSocket().use { socket ->
                socket.soTimeout = timeoutMs
                val address = InetAddress.getByName(host)
                socket.send(DatagramPacket(payload, payload.size, address, port))
                val deadline = System.currentTimeMillis() + timeoutMs
                val buf = ByteArray(8192)
                while (replies.size < maxResponses && System.currentTimeMillis() < deadline) {
                    try {
                        val packet = DatagramPacket(buf, buf.size)
                        socket.soTimeout = (deadline - System.currentTimeMillis()).coerceAtLeast(20).toInt()
                        socket.receive(packet)
                        replies.add(UdpDatagram(packet.address.hostAddress ?: host, packet.data.copyOfRange(packet.offset, packet.offset + packet.length)))
                    } catch (_: Exception) { break }
                }
            }
        } catch (_: Exception) {}
        return replies
    }

    fun netBiosNames(host: String, timeoutMs: Int = 500): List<NetBiosName> {
        val reply = exchange(host, 137, NetBiosCodec.statusQuery(), timeoutMs, 1).firstOrNull() ?: return emptyList()
        return NetBiosCodec.parseStatusResponse(reply.data)
    }
    fun ssdpSearch(host: String, timeoutMs: Int = 650): List<ByteArray> = exchange(host, 1900, SsdpProtocol.searchRequest(), timeoutMs, 6).map { it.data }
    fun ssdpMulticast(timeoutMs: Int = 1000): List<UdpDatagram> = exchange("239.255.255.250", 1900, SsdpProtocol.searchRequest(), timeoutMs, 24)
    suspend fun snmpSystem(host: String, timeoutMs: Int = 550): SnmpProbe.SystemInfo {
        val reply = withContext(Dispatchers.IO) { exchange(host, 161, SnmpProbe.getRequest(), timeoutMs, 1).firstOrNull() } ?: return SnmpProbe.SystemInfo(null, null)
        return SnmpProbe.system(reply.data)
    }
    suspend fun upnpDescription(location: String): UpnpDevice? = withContext(Dispatchers.IO) {
        try {
            val url = URL(location)
            if (url.protocol.lowercase() !in listOf("http", "https")) return@withContext null
            val conn = url.openConnection() as HttpURLConnection
            conn.connectTimeout = 1400; conn.readTimeout = 1800; conn.instanceFollowRedirects = true
            conn.setRequestProperty("User-Agent", "Peek/1.0"); conn.setRequestProperty("Connection", "close")
            try {
                if (conn.responseCode !in 200..299) return@withContext null
                val bytes = conn.inputStream.use { input ->
                    val out = ByteArrayOutputStream(); val buf = ByteArray(8192); var total = 0
                    while (total < 256_000) { val n = input.read(buf); if (n < 0) break; out.write(buf, 0, n); total += n }
                    out.toByteArray()
                }
                if (bytes.isEmpty() || bytes.size > 256_000) return@withContext null
                val xml = String(bytes, Charsets.UTF_8)
                if (!xml.lowercase().contains("root") && !xml.lowercase().contains("friendlyname")) return@withContext null
                BannerParsers.parseUpnpDescription(xml)
            } finally { conn.disconnect() }
        } catch (_: Exception) { null }
    }
}

data class BonjourResult(var name: String, var type: String, var domain: String = "local.", var ip: String? = null, var port: Int? = null, var txt: Map<String, String> = emptyMap()) {
    val advertisedModel: String? get() = listOf("md", "model", "ty", "usb_mdl", "am").firstNotNullOfOrNull { txt[it]?.trim()?.takeIf { v -> v.isNotEmpty() } }
    val advertisedManufacturer: String? get() = listOf("manufacturer", "mf", "usb_mfg", "mfg", "vendor").firstNotNullOfOrNull { txt[it]?.trim()?.takeIf { v -> v.isNotEmpty() } }
    val advertisedMac: String? get() = listOf("deviceid", "id", "btaddr", "mac").mapNotNull { txt[it] }.firstOrNull { Regex("^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$").matches(it) }?.uppercase()
}

/** Minimal multicast DNS (Bonjour) browser: PTR queries, SRV/TXT/A follow-ups. */
object BonjourBrowser {
    private data class Rr(val name: String, val type: Int, val target: String? = null, val port: Int? = null, val ip: String? = null, val txt: Map<String, String> = emptyMap())

    private fun u16(b: ByteArray, i: Int): Int = ((b[i].toInt() and 0xFF) shl 8) or (b[i + 1].toInt() and 0xFF)
    private fun readName(data: ByteArray, start: Int): Pair<String, Int>? {
        if (start >= data.size) return null
        var pos = start; var next = -1; var jumps = 0
        val labels = ArrayList<String>()
        while (pos < data.size) {
            val len = data[pos].toInt() and 0xFF
            if (len == 0) { pos++; break }
            if (len and 0xC0 == 0xC0) {
                if (pos + 1 >= data.size) return null
                val pointer = ((len and 0x3F) shl 8) or (data[pos + 1].toInt() and 0xFF)
                if (next < 0) next = pos + 2
                pos = pointer
                if (++jumps > 24) return null
                continue
            }
            if (len > 63 || pos + 1 + len > data.size) return null
            labels.add(String(data, pos + 1, len, Charsets.UTF_8)); pos += 1 + len
        }
        return labels.joinToString(".") to (if (next >= 0) next else pos)
    }
    private fun encodeName(name: String): ByteArray {
        val out = ByteArrayOutputStream()
        for (label in name.trim('.').split('.')) {
            val bytes = label.toByteArray(Charsets.UTF_8)
            out.write(bytes.size); out.write(bytes)
        }
        out.write(0)
        return out.toByteArray()
    }
    private fun query(names: List<String>, qtype: Int): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(byteArrayOf(0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0))
        // Multi-question DNS is accepted by mDNS responders; keep each name as its own packet-free query block below.
        names.forEach { name -> out.write(encodeName(name)); out.write(byteArrayOf(0, 0, 0, 0, 0, 0, 0, 0).let { byteArrayOf(0, 0) }) }
        return out.toByteArray()
    }
    private fun buildQuery(names: List<String>, qtype: Int): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(byteArrayOf(0, 0, 0, 0, ((names.size shr 8) and 0xFF).toByte(), (names.size and 0xFF).toByte(), 0, 0, 0, 0, 0, 0))
        for (name in names) {
            out.write(encodeName(name))
            out.write(byteArrayOf(((qtype shr 8) and 0xFF).toByte(), (qtype and 0xFF).toByte(), 0, 1))
        }
        return out.toByteArray()
    }
    private fun parseMessage(data: ByteArray, into: MutableList<Rr>) {
        if (data.size < 12) return
        val qd = u16(data, 4); val total = u16(data, 6) + u16(data, 8) + u16(data, 10)
        var pos = 12
        repeat(qd) { val r = readName(data, pos) ?: return; pos = r.second + 4; if (pos > data.size) return }
        repeat(total) {
            val (name, afterName) = readName(data, pos) ?: return
            pos = afterName
            if (pos + 10 > data.size) return
            val type = u16(data, pos); val rdlen = u16(data, pos + 8); val rdStart = pos + 10; val rdEnd = rdStart + rdlen
            if (rdEnd > data.size) return
            when (type) {
                12 -> readName(data, rdStart)?.let { into.add(Rr(name, type, target = it.first)) }
                33 -> if (rdlen >= 7) readName(data, rdStart + 6)?.let { into.add(Rr(name, type, target = it.first, port = u16(data, rdStart + 4))) }
                16 -> {
                    val txt = HashMap<String, String>()
                    var p = rdStart
                    while (p < rdEnd) { val l = data[p].toInt() and 0xFF; p++; if (l == 0 || p + l > rdEnd) break
                        val s = String(data, p, l, Charsets.UTF_8); p += l
                        val eq = s.indexOf('=')
                        if (eq > 0) txt[s.substring(0, eq).lowercase()] = s.substring(eq + 1)
                    }
                    into.add(Rr(name.lowercase(), type, txt = txt))
                }
                1 -> if (rdlen == 4) into.add(Rr(name.lowercase(), type, ip = "${data[rdStart].toInt() and 0xFF}.${data[rdStart + 1].toInt() and 0xFF}.${data[rdStart + 2].toInt() and 0xFF}.${data[rdStart + 3].toInt() and 0xFF}"))
            }
            pos = rdEnd
        }
    }

    suspend fun browse(localIp: String?, durationMs: Int = 2300): List<BonjourResult> = withContext(Dispatchers.IO) {
        var socket: MulticastSocket? = null
        try {
            val group = InetAddress.getByName("224.0.0.251")
            val groupSocket = InetSocketAddress(group, 5353)
            val sock = MulticastSocket(null)
            sock.reuseAddress = true
            sock.bind(InetSocketAddress(5353))
            sock.timeToLive = 255
            val local = localIp?.let { runCatching { InetAddress.getByName(it) }.getOrNull() }
            val iface = local?.let { runCatching { NetworkInterface.getByInetAddress(it) }.getOrNull() }
            try { if (iface != null) sock.joinGroup(groupSocket, iface) else sock.joinGroup(group) } catch (_: Exception) {
                try { if (iface != null) sock.joinGroup(groupSocket, iface) else sock.joinGroup(group) } catch (_: Exception) {}
            }
            socket = sock
            val records = ArrayList<Rr>()
            val start = System.currentTimeMillis()
            fun sendQueries(names: List<String>, qtype: Int) {
                for (chunk in names.chunked(8)) {
                    val q = buildQuery(chunk, qtype)
                    try { sock.send(DatagramPacket(q, q.size, group, 5353)) } catch (_: Exception) {}
                }
            }
            val serviceNames = ServiceTypeNames.browsedTypes.map { "$it.local" }
            sendQueries(serviceNames, 12)
            val firstDeadline = start + (durationMs * 0.55).toLong()
            var followSent = false
            while (System.currentTimeMillis() < start + durationMs) {
                if (!followSent && System.currentTimeMillis() >= firstDeadline) {
                    followSent = true
                    val instances = records.filter { it.type == 12 }.mapNotNull { it.target }.distinct()
                    val haveSrv = records.filter { it.type == 33 }.map { it.name.lowercase() }.toSet()
                    val haveTxt = records.filter { it.type == 16 }.map { it.name.lowercase() }.toSet()
                    fun qualify(name: String): String = if (name.endsWith(".local", ignoreCase = true)) name else "$name.local"
                    val missing = instances.filter { it.lowercase() !in haveSrv || it.lowercase() !in haveTxt }.map(::qualify)
                    if (missing.isNotEmpty()) sendQueries(missing, 255)
                    val hosts = records.filter { it.type == 33 }.mapNotNull { it.target }.distinct()
                    val haveA = records.filter { it.type == 1 }.map { it.name.lowercase() }.toSet()
                    val missingHosts = hosts.filter { it.lowercase() !in haveA }.map(::qualify)
                    if (missingHosts.isNotEmpty()) sendQueries(missingHosts, 1)
                }
                val remaining = (start + durationMs - System.currentTimeMillis()).coerceAtLeast(20)
                sock.soTimeout = min(remaining, 180L).toInt()
                val buf = ByteArray(9000)
                try {
                    val packet = DatagramPacket(buf, buf.size)
                    sock.receive(packet)
                    val msg = buf.copyOfRange(packet.offset, packet.offset + packet.length)
                    if (u16(msg, 2) and 0x8000 != 0) parseMessage(msg, records)
                } catch (_: Exception) {}
            }
            val byName = records.groupBy { it.name.lowercase() }
            val out = LinkedHashMap<String, BonjourResult>()
            for (ptr in records.filter { it.type == 12 }) {
                val instance = ptr.target ?: continue
                val serviceType = ptr.name.removeSuffix(".local").let { if (it.startsWith("_")) it else ptr.name }
                val srv = byName[instance.lowercase()]?.firstOrNull { it.type == 33 }
                val txt = byName[instance.lowercase()]?.firstOrNull { it.type == 16 }?.txt ?: emptyMap()
                val hostName = srv?.target?.lowercase()
                val ip = hostName?.let { byName[it]?.firstOrNull { r -> r.type == 1 }?.ip }
                val displayName = instance.removeSuffix(".local")
                val key = "${serviceType.lowercase()}|$displayName|${srv?.port ?: 0}"
                val existing = out[key]
                if (existing == null) out[key] = BonjourResult(displayName, serviceType, ip = ip, port = srv?.port, txt = txt)
                else { if (existing.ip == null) existing.ip = ip; if (existing.port == null) existing.port = srv?.port; if (existing.txt.isEmpty()) existing.txt = txt }
            }
            out.values.filter { it.ip != null }
        } catch (_: Exception) {
            emptyList()
        } finally {
            try { socket?.close() } catch (_: Exception) {}
        }
    }
}

object PingProbe {
    suspend fun sweep(hosts: List<String>, timeoutMs: Int = 750, concurrency: Int = 56): Map<String, Double> = coroutineScope {
        val sem = Semaphore(concurrency)
        hosts.map { host ->
            async(Dispatchers.IO) {
                sem.withPermit {
                    try {
                        val address = InetAddress.getByName(host)
                        val start = System.nanoTime()
                        if (address.isReachable(timeoutMs)) host to (System.nanoTime() - start) / 1_000_000.0 else null
                    } catch (_: Exception) { null }
                }
            }
        }.awaitAll().filterNotNull().toMap()
    }
}

object ArpProbe {
    fun entries(): Map<String, String> {
        val result = HashMap<String, String>()
        try {
            val file = java.io.File("/proc/net/arp")
            if (!file.canRead()) return result
            file.readLines().drop(1).forEach { line ->
                val parts = line.trim().split(Regex("\\s+"))
                if (parts.size >= 4 && IPv4Address.parse(parts[0]) != null) {
                    val mac = parts[3].uppercase()
                    if (Regex("^([0-9A-F]{2}:){5}[0-9A-F]{2}$").matches(mac) && mac != "00:00:00:00:00:00") {
                        val first = mac.substring(0, 2).toInt(16)
                        if (first and 1 == 0) result[parts[0]] = mac
                    }
                }
            }
        } catch (_: Exception) {}
        return result
    }
}
