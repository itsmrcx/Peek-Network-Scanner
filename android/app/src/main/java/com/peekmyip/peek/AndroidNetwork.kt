package com.peekmyip.peek

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.os.Build
import android.provider.Settings
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.Inet4Address
import java.net.URL
import java.util.Date
import java.util.UUID
import kotlin.math.max
import kotlin.math.min

/** Reads the active Wi-Fi interface using Android's ConnectivityManager. */
object AndroidNetworkInfo {
    private fun wifiNetwork(cm: ConnectivityManager): Network? {
        val list = ArrayList<Network>()
        cm.activeNetwork?.let { list.add(it) }
        try { cm.allNetworks.forEach { if (it !in list) list.add(it) } } catch (_: Exception) {}
        return list.firstOrNull { network ->
            val caps = cm.getNetworkCapabilities(network) ?: return@firstOrNull false
            val lp = cm.getLinkProperties(network) ?: return@firstOrNull false
            caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) && lp.linkAddresses.any { it.address is Inet4Address }
        }
    }

    private fun prefix(netmask: String): Int? = IPv4Address.parse(netmask)?.let { java.lang.Long.bitCount(it.raw) }

    private fun maskFromPrefix(prefix: Int): String = IPv4Subnet(IPv4Address(0), prefix).mask.string

    private fun intToIpv4(value: Int): String? {
        val v = value.toLong() and 0xFFFFFFFFL
        if (v == 0L || v == 0xFFFFFFFFL) return null
        return IPv4Address(v).string
    }

    fun context(context: Context): NetworkContext {
        val result = NetworkContext()
        result.interfaceName = "wlan0"
        result.isWiFi = true
        result.hostname = selfDeviceName(context)
        val cm = context.getSystemService(ConnectivityManager::class.java) ?: return NetworkContext(hostname = result.hostname)
        val network = wifiNetwork(cm) ?: return NetworkContext(hostname = result.hostname)
        val lp = cm.getLinkProperties(network) ?: return NetworkContext(hostname = result.hostname)
        function@ do {
            val link = lp.linkAddresses.firstOrNull { it.address is Inet4Address } ?: break
            val address = link.address as Inet4Address
            val ip = address.hostAddress ?: break
            val parsed = IPv4Address.parse(ip) ?: break
            val prefixLength = link.prefixLength.coerceIn(0, 32)
            result.localIP = ip
            result.interfaceName = lp.interfaceName ?: "wlan0"
            result.netmask = maskFromPrefix(prefixLength)
            result.prefixLength = prefixLength
            val subnet = IPv4Subnet(parsed, prefixLength)
            result.cidr = subnet.cidrLabel
            result.broadcast = subnet.broadcastAddress.string
            result.isWiFi = true
        } while (false)

        val dns = LinkedHashSet<String>()
        for (server in lp.dnsServers) if (server is Inet4Address) server.hostAddress?.let { dns.add(it) }
        var gateway: String? = lp.routes.firstOrNull { it.isDefaultRoute && it.gateway is Inet4Address }?.gateway?.hostAddress
        // Some Wi-Fi stacks omit the default route in LinkProperties. The DHCP lease still has it.
        val wm = context.applicationContext.getSystemService(WifiManager::class.java)
        if (wm != null) {
            try {
                @Suppress("DEPRECATION")
                val dhcp = wm.dhcpInfo
                if (gateway == null) gateway = intToIpv4(dhcp.gateway)
                intToIpv4(dhcp.dns1)?.let { dns.add(it) }
                intToIpv4(dhcp.dns2)?.let { dns.add(it) }
            } catch (_: Exception) {}
        }
        result.gateway = gateway
        result.dnsServers = dns.toList()
        return result
    }

    fun scanSubnet(ctx: NetworkContext): IPv4Subnet? {
        val ip = ctx.localIP?.let { IPv4Address.parse(it) } ?: return null
        val mask = ctx.netmask?.let { IPv4Address.parse(it) } ?: return null
        return IPv4Subnet.from(ip, mask)
    }

    fun selfDeviceName(context: Context): String {
        val fromSettings = try {
            Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME)
        } catch (_: Exception) { null }
        return LocalDevice.prettyDeviceName(fromSettings) ?: LocalDevice.prettyDeviceName(Build.MODEL) ?: "This Android phone"
    }

    /** True when Android currently has a Wi-Fi network with an IPv4 address. */
    fun isOnWifi(context: Context): Boolean {
        val cm = context.getSystemService(ConnectivityManager::class.java) ?: return false
        return wifiNetwork(cm) != null
    }
}

data class RssiSample(val date: Date, val rssi: Int)

/** Reads the joined network's name, BSSID and signal, with explicit handling of Android permissions. */
class WiFiInfoProvider(private val context: Context) {
    var state by mutableStateOf<WiFiInfoState>(WiFiInfoState.Unknown)
        private set
    var history by mutableStateOf<List<RssiSample>>(emptyList())
        private set
    private var lastIdentity: String? = null

    companion object {
        val runtimePermissions: Array<String> = if (Build.VERSION.SDK_INT >= 33)
            arrayOf(Manifest.permission.NEARBY_WIFI_DEVICES, Manifest.permission.ACCESS_FINE_LOCATION)
        else arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)

        fun hasPermission(context: Context): Boolean = runtimePermissions.all {
            ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED
        }
    }

    fun refresh() {
        val ctx = AndroidNetworkInfo.context(context)
        history = history.filter { Date().time - it.date.time < 5 * 60_000L }
        if (!hasPermission(context)) {
            state = WiFiInfoState.LocationDenied
            return
        }
        val localIP = ctx.localIP
        if (localIP == null) {
            state = WiFiInfoState.Unavailable("Connect to Wi-Fi to see the network name and signal.")
            history = emptyList()
            lastIdentity = null
            return
        }
        try {
            val wm = context.applicationContext.getSystemService(WifiManager::class.java)
            @Suppress("DEPRECATION")
            val info = wm?.connectionInfo
            if (info == null) {
                state = WiFiInfoState.Limited(localIP)
                return
            }
            val rawSsid = info.ssid?.trim()?.trim('"') ?: ""
            if (rawSsid.isEmpty() || rawSsid == "<unknown ssid>" || rawSsid == "0x") {
                state = WiFiInfoState.Limited(localIP)
                return
            }
            val bssid = info.bssid?.takeIf {
                Regex("^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$").matches(it) && it != "02:00:00:00:00:00" && it != "00:00:00:00:00:00"
            }?.uppercase()
            val rssi = info.rssi.takeIf { it in -127..-1 }
            val secure: Boolean? = if (Build.VERSION.SDK_INT >= 31) {
                when (info.currentSecurityType) {
                    0 -> false        // WifiInfo.SECURITY_TYPE_OPEN
                    -1 -> null        // WifiInfo.SECURITY_TYPE_UNKNOWN
                    else -> true      // WEP, WPA/WPA2/WPA3, WAPI, Enterprise, OWE
                }
            } else null // Older Android releases don't expose the security type to apps without extra permissions.
            val strength = rssi?.let { ((it + 90.0) / 60.0).coerceIn(0.0, 1.0) }
            val link = WiFiLink(ssid = rawSsid, bssid = bssid, rssiDbm = rssi, isSecure = secure, signalStrength = strength)
            state = WiFiInfoState.Loaded(link)
            val identity = "${link.ssid}|${link.bssid ?: "-"}"
            if (identity != lastIdentity) {
                history = emptyList()
                lastIdentity = identity
            }
            if (rssi != null && (history.lastOrNull()?.rssi != rssi || Date().time - (history.lastOrNull()?.date?.time ?: 0) > 4500)) {
                history = (history + RssiSample(Date(), rssi)).takeLast(48)
            }
        } catch (_: SecurityException) {
            state = WiFiInfoState.LocationDenied
        } catch (e: Exception) {
            state = WiFiInfoState.Unavailable("Android couldn't read the Wi-Fi details right now.")
        }
    }
}

object WiFiQuality {
    fun bars(strength: Double?, rssi: Int?): Int {
        if (strength != null) return when {
            strength >= 0.75 -> 4
            strength >= 0.5 -> 3
            strength >= 0.25 -> 2
            else -> 1
        }
        if (rssi != null) return BleSignal.bars(rssi.toDouble() - 15)
        return 1
    }
    fun label(strength: Double?, rssi: Int?): String = when (bars(strength, rssi)) {
        4 -> "Excellent signal"; 3 -> "Good signal"; 2 -> "Fair signal"; else -> "Weak signal"
    }
}

object PublicIp {
    suspend fun fetch(): String? = withContext(Dispatchers.IO) {
        try {
            val conn = URL("https://api.ipify.org?format=json").openConnection() as HttpURLConnection
            conn.connectTimeout = 5000; conn.readTimeout = 6000; conn.useCaches = false
            conn.setRequestProperty("User-Agent", "Peek/1.0 (Android)")
            conn.setRequestProperty("Cache-Control", "no-store")
            try {
                if (conn.responseCode != 200) return@withContext null
                val text = conn.inputStream.use { it.readBytes().toString(Charsets.UTF_8) }
                val ip = JSONObject(text).optString("ip").trim()
                if (IPv4Address.parse(ip) != null || ip.contains(":")) ip else null
            } finally { conn.disconnect() }
        } catch (_: Exception) { null }
    }
}

data class SpeedTestResult(
    val id: String = UUID.randomUUID().toString(),
    val date: Date,
    val downloadMbps: Double,
    val uploadMbps: Double,
    val latencyMs: Double,
    val server: String = "Cloudflare"
)

sealed class SpeedTestPhase {
    object Idle : SpeedTestPhase()
    object Latency : SpeedTestPhase()
    data class Download(val progress: Double) : SpeedTestPhase()
    data class Upload(val progress: Double) : SpeedTestPhase()
    object Finished : SpeedTestPhase()
    data class Failed(val message: String) : SpeedTestPhase()
    val isRunning: Boolean get() = this is Latency || this is Download || this is Upload
    val title: String get() = when (this) {
        Idle -> "Ready to test"; Latency -> "Measuring latency"; is Download -> "Measuring download"
        is Upload -> "Measuring upload"; Finished -> "Test complete"; is Failed -> "Test failed"
    }
}

/** Cloudflare speed endpoints, streamed with HttpURLConnection so no extra library is needed. */
class SpeedTester(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("peek_speed", Context.MODE_PRIVATE)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var runJob: Job? = null

    var phase by mutableStateOf<SpeedTestPhase>(SpeedTestPhase.Idle)
        private set
    var downloadMbps by mutableStateOf<Double?>(null)
        private set
    var uploadMbps by mutableStateOf<Double?>(null)
        private set
    var latencyMs by mutableStateOf<Double?>(null)
        private set
    var liveMbps by mutableStateOf<Double?>(null)
        private set
    var history by mutableStateOf<List<SpeedTestResult>>(emptyList())
        private set

    private val downloadBytes = 40_000_000
    private val uploadBytes = 8_000_000
    private val maxTransferSeconds = 10.0

    init { loadHistory() }

    private fun loadHistory() {
        val raw = prefs.getString("history", null) ?: return
        try {
            val arr = JSONArray(raw)
            val list = ArrayList<SpeedTestResult>()
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                list.add(SpeedTestResult(id = o.optString("id", UUID.randomUUID().toString()), date = Date(o.optLong("date")),
                    downloadMbps = o.optDouble("downloadMbps"), uploadMbps = o.optDouble("uploadMbps"), latencyMs = o.optDouble("latencyMs")))
            }
            history = list
        } catch (_: Exception) { history = emptyList() }
    }

    private fun saveHistory() {
        try {
            val arr = JSONArray()
            for (r in history) arr.put(JSONObject().put("id", r.id).put("date", r.date.time).put("downloadMbps", r.downloadMbps)
                .put("uploadMbps", r.uploadMbps).put("latencyMs", r.latencyMs))
            prefs.edit().putString("history", arr.toString()).apply()
        } catch (_: Exception) {}
    }

    val isRunning: Boolean get() = phase.isRunning

    fun cancel() {
        runJob?.cancel(); runJob = null
        if (phase.isRunning) phase = SpeedTestPhase.Idle
        liveMbps = null
    }

    fun resetHistory() {
        cancel()
        history = emptyList()
        downloadMbps = null; uploadMbps = null; latencyMs = null; liveMbps = null
        phase = SpeedTestPhase.Idle
        prefs.edit().remove("history").apply()
    }

    fun start() {
        if (isRunning) return
        downloadMbps = null; uploadMbps = null; latencyMs = null; liveMbps = null
        runJob = scope.launch { run() }
    }

    private suspend fun run() {
        phase = SpeedTestPhase.Latency
        val latency = measureLatency()
        if (latency == null) {
            if (runJob?.isActive != false) phase = SpeedTestPhase.Failed("Couldn't reach the speed test server. Check your internet connection and try again.")
            return
        }
        latencyMs = latency
        phase = SpeedTestPhase.Download(0.0)
        val download = measureDownload { fraction, mbps ->
            phase = SpeedTestPhase.Download(fraction); liveMbps = mbps
        }
        if (!isActive()) return
        if (download == null || download <= 0) {
            phase = SpeedTestPhase.Failed("The download test didn't complete. Try again when the connection is less busy.")
            return
        }
        downloadMbps = download
        phase = SpeedTestPhase.Upload(0.0); liveMbps = null
        val upload = measureUpload { fraction, mbps ->
            phase = SpeedTestPhase.Upload(fraction); liveMbps = mbps
        }
        if (!isActive()) return
        val uploadValue = upload ?: 0.0
        uploadMbps = uploadValue; liveMbps = null
        val result = SpeedTestResult(date = Date(), downloadMbps = download, uploadMbps = uploadValue, latencyMs = latency)
        history = (listOf(result) + history).take(12)
        saveHistory()
        phase = SpeedTestPhase.Finished
    }

    private fun isActive(): Boolean = runJob?.isActive == true

    private suspend fun measureLatency(): Double? = withContext(Dispatchers.IO) {
        val samples = ArrayList<Double>()
        for (attempt in 0 until 5) {
            if (!isActive()) break
            try {
                val conn = URL("https://speed.cloudflare.com/__down?bytes=0&r=${UUID.randomUUID()}").openConnection() as HttpURLConnection
                conn.useCaches = false; conn.connectTimeout = 8000; conn.readTimeout = 8000
                conn.setRequestProperty("Cache-Control", "no-store")
                val start = System.nanoTime()
                val code = conn.responseCode
                conn.inputStream.use { it.readBytes() }
                val elapsed = (System.nanoTime() - start) / 1_000_000.0
                conn.disconnect()
                if (code in 200..399 && attempt > 0) samples.add(elapsed)
            } catch (_: Exception) {
                if (attempt == 0) return@withContext null
            }
        }
        if (samples.isEmpty()) return@withContext null
        samples.sort()
        samples[samples.size / 2]
    }

    private suspend fun measureDownload(onProgress: suspend (Double, Double?) -> Unit): Double? = withContext(Dispatchers.IO) {
        var conn: HttpURLConnection? = null
        try {
            conn = URL("https://speed.cloudflare.com/__down?bytes=$downloadBytes&r=${UUID.randomUUID()}").openConnection() as HttpURLConnection
            conn.useCaches = false; conn.connectTimeout = 12_000; conn.readTimeout = 15_000
            conn.setRequestProperty("Cache-Control", "no-store"); conn.setRequestProperty("Accept-Encoding", "identity")
            conn.setRequestProperty("User-Agent", "Peek/1.0 (Android)")
            val start = System.nanoTime()
            val code = conn.responseCode
            if (code != 200) return@withContext null
            val input = conn.inputStream
            val buffer = ByteArray(32 * 1024)
            var moved = 0L
            var lastUpdate = 0L
            while (moved < downloadBytes) {
                if (!isActive()) { input.close(); return@withContext null }
                val n = input.read(buffer)
                if (n < 0) break
                moved += n
                val elapsed = (System.nanoTime() - start) / 1e9
                if (elapsed > maxTransferSeconds) break
                val now = System.nanoTime()
                if (elapsed > 0.25 && now - lastUpdate > 180_000_000L) {
                    lastUpdate = now
                    onProgress((elapsed / maxTransferSeconds).coerceIn(0.0, 1.0), moved * 8.0 / elapsed / 1_000_000.0)
                }
            }
            input.close()
            val elapsed = (System.nanoTime() - start) / 1e9
            if (moved <= 0 || elapsed <= 0.05) return@withContext null
            moved * 8.0 / max(0.05, elapsed - 0.15) / 1_000_000.0
        } catch (e: CancellationException) { throw e }
        catch (_: Exception) { null }
        finally { try { conn?.disconnect() } catch (_: Exception) {} }
    }

    private suspend fun measureUpload(onProgress: suspend (Double, Double?) -> Unit): Double? = withContext(Dispatchers.IO) {
        var conn: HttpURLConnection? = null
        try {
            conn = URL("https://speed.cloudflare.com/__up?r=${UUID.randomUUID()}").openConnection() as HttpURLConnection
            conn.useCaches = false; conn.connectTimeout = 12_000; conn.readTimeout = 15_000
            conn.requestMethod = "POST"; conn.doOutput = true; conn.setFixedLengthStreamingMode(uploadBytes)
            conn.setRequestProperty("Content-Type", "application/octet-stream")
            conn.setRequestProperty("Cache-Control", "no-store"); conn.setRequestProperty("User-Agent", "Peek/1.0 (Android)")
            val start = System.nanoTime()
            val output = conn.outputStream
            val chunk = ByteArray(64 * 1024)
            var sent = 0
            var lastUpdate = 0L
            var timedOut = false
            while (sent < uploadBytes) {
                if (!isActive()) { output.close(); return@withContext null }
                val remaining = uploadBytes - sent
                output.write(chunk, 0, min(chunk.size, remaining))
                sent += min(chunk.size, remaining)
                val elapsed = (System.nanoTime() - start) / 1e9
                if (elapsed > maxTransferSeconds) { timedOut = true; break }
                val now = System.nanoTime()
                if (elapsed > 0.25 && now - lastUpdate > 180_000_000L) {
                    lastUpdate = now
                    onProgress((elapsed / maxTransferSeconds).coerceIn(0.0, 1.0), sent * 8.0 / elapsed / 1_000_000.0)
                }
            }
            try { output.flush() } catch (_: Exception) {}
            val elapsed = (System.nanoTime() - start) / 1e9
            if (timedOut) {
                try { output.close() } catch (_: Exception) {}
                try { conn.disconnect() } catch (_: Exception) {}
                if (sent <= 0 || elapsed <= 0.05) return@withContext null
                return@withContext sent * 8.0 / elapsed / 1_000_000.0
            }
            output.close()
            val code = conn.responseCode
            try { conn.inputStream?.use { it.readBytes() } } catch (_: Exception) {}
            if (code !in 200..299 || sent <= 0 || elapsed <= 0.05) return@withContext null
            sent * 8.0 / elapsed / 1_000_000.0
        } catch (e: CancellationException) { throw e }
        catch (_: Exception) { null }
        finally { try { conn?.disconnect() } catch (_: Exception) {} }
    }

    fun dispose() { scope.cancel() }
}
