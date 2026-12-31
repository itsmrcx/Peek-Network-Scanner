package com.peekmyip.peek

import android.content.Context
import android.net.wifi.WifiManager
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import java.util.Date
import java.util.Locale

data class ScanSummary(
    val devices: List<LocalDevice>,
    val network: NetworkContext,
    val probedHostCount: Int,
    val errorMessage: String?
)

data class ScanConfiguration(
    val discoveryPorts: List<Int> = PortCatalog.discoveryPorts,
    val detailedPorts: List<Int> = PortCatalog.detailedPorts,
    val connectTimeoutMs: Int = 650,
    val bannerTimeoutMs: Int = 1200,
    val useICMP: Boolean = true,
    val icmpTimeoutMs: Int = 800,
    val useBonjour: Boolean = true,
    val bonjourDurationMs: Int = 2600,
    val useSSDP: Boolean = true,
    val useSNMP: Boolean = true,
    val snmpTimeoutMs: Int = 700,
    val useNetBIOS: Boolean = true,
    val useReverseDNS: Boolean = true,
    val maxHosts: Int = 1022,
    val hostOverride: List<String>? = null,
    val selfName: String = ""
)

/** The full Wi-Fi discovery pipeline: TCP sweep, ping, banners, mDNS, SSDP/UPnP, NetBIOS, SNMP and reverse DNS. */
object ScanCoordinator {
    private data class HostFindings(val openPorts: MutableSet<Int> = mutableSetOf(), var minRtt: Double? = null)
    private data class Enrichment(
        var reverseName: String? = null,
        var snmpName: String? = null,
        var snmpDescription: String? = null,
        var netbiosNames: List<NetBiosName> = emptyList(),
        var ssdpReplies: List<ByteArray> = emptyList()
    )

    private fun typePriority(type: String): Int {
        val order = listOf("_airplay", "_googlecast", "_raop", "_sonos", "_spotify-connect", "_hap", "_companion-link", "_ipp", "_printer", "_pdl-datastream", "_uscan", "_workstation", "_smb", "_afpovertcp", "_ssh", "_http", "_https", "_androidtvremote2", "_daap", "_amzn-wplay", "_homekit", "_home-assistant", "_scanner")
        val lower = type.lowercase()
        return order.indexOfFirst { lower.startsWith(it) }.let { if (it < 0) order.size else it }
    }

    private fun mergeBonjour(results: List<BonjourResult>, device: LocalDevice) {
        val sorted = results.sortedBy { typePriority(it.type) }
        val services = device.services.toMutableList()
        for (result in sorted) {
            val service = AdvertisedService(result.name, result.type, result.port, result.txt)
            if (services.none { it.type == service.type && it.name == service.name && it.port == service.port }) services.add(service)
            device.discoveryMethods.add("Bonjour")
            if (device.bonjourName == null) {
                var candidate = result.txt["fn"]?.trim()?.takeIf { it.isNotEmpty() }
                if (candidate == null) {
                    var name = result.name
                    val at = name.lastIndexOf('@')
                    if (at >= 0 && name.contains("@")) name = name.substring(at + 1)
                    val trimmed = name.trim()
                    if (trimmed.isNotEmpty()) candidate = trimmed
                }
                if (candidate != null) device.bonjourName = candidate
            }
            if (device.model == null) result.advertisedModel?.let { device.model = it }
            if (device.vendor == null) result.advertisedManufacturer?.let { device.vendor = it }
            if (device.mac == null) result.advertisedMac?.let { device.mac = it }
        }
        device.services = services.sortedBy { typePriority(it.type) }
    }

    suspend fun scan(
        context: Context,
        configuration: ScanConfiguration = ScanConfiguration(),
        onProgress: (ScanProgress) -> Unit = {}
    ): ScanSummary = coroutineScope {
        val appContext = context.applicationContext
        val network = AndroidNetworkInfo.context(appContext)
        val started = System.currentTimeMillis()
        onProgress(ScanProgress(0.02, "Reading your network"))

        val hosts: List<String>
        val subnet: IPv4Subnet?
        if (configuration.hostOverride != null) {
            hosts = configuration.hostOverride
            subnet = null
        } else {
            val detected = AndroidNetworkInfo.scanSubnet(network)
            val localIP = network.localIP
            if (detected == null || localIP == null) {
                onProgress(ScanProgress(1.0, "No Wi-Fi connection", "Connect to a Wi-Fi network to scan it"))
                return@coroutineScope ScanSummary(emptyList(), network, 0, "Peek isn't connected to a Wi-Fi network. Join Wi-Fi, then scan again.")
            }
            subnet = detected
            val list = detected.scanAddresses(configuration.maxHosts).map { it.string }.toMutableList()
            if (localIP !in list) list.add(0, localIP)
            val gateway = network.gateway
            if (gateway != null && gateway !in list) IPv4Address.parse(gateway)?.let { if (detected.contains(it)) list.add(gateway) }
            hosts = list.distinct().sortedBy { IPv4Address.parse(it)?.raw ?: 0L }
        }
        val hostSet = hosts.toSet()

        val wifiManager = appContext.getSystemService(WifiManager::class.java)
        val multicastLock = try {
            wifiManager?.createMulticastLock("peek-mdns")?.apply { setReferenceCounted(false); acquire() }
        } catch (_: Exception) { null }

        try {
            val icmpDeferred = if (configuration.useICMP) async(Dispatchers.IO) {
                PingProbe.sweep(hosts, timeoutMs = configuration.icmpTimeoutMs, concurrency = 56)
            } else null
            val bonjourDeferred = if (configuration.useBonjour) async {
                BonjourBrowser.browse(network.localIP, durationMs = configuration.bonjourDurationMs)
            } else null
            val multicastDeferred = if (configuration.useSSDP) async(Dispatchers.IO) {
                UdpProbe.ssdpMulticast(timeoutMs = 1500)
            } else null

            // Phase 1: which addresses answer on at least one discovery port?
            val discoveryPorts = configuration.discoveryPorts.distinct().sorted()
            val discoveryTargets = ArrayList<Pair<String, Int>>(hosts.size * discoveryPorts.size)
            for (host in hosts) for (port in discoveryPorts) discoveryTargets.add(host to port)
            val totalDiscovery = maxOf(1, discoveryTargets.size)
            val discoveryHits = withContext(Dispatchers.IO) {
                NioTcpProbe.probe(discoveryTargets, timeoutMs = configuration.connectTimeoutMs, concurrency = 360) { done, _ ->
                    if (done % 16 == 0 || done == totalDiscovery) {
                        val fraction = 0.05 + 0.40 * done.toDouble() / totalDiscovery
                        onProgress(ScanProgress(fraction, "Discovering devices", if (done == 0) "Listening for answers" else "Checking $done of $totalDiscovery ports"))
                    }
                }
            }
            val findings = HashMap<String, HostFindings>()
            for ((host, ports) in discoveryHits) {
                if (!hostSet.contains(host)) continue
                val entry = HostFindings()
                for ((port, hit) in ports) {
                    entry.openPorts.add(port)
                    entry.minRtt = minOf(entry.minRtt ?: hit.latencyMs, hit.latencyMs)
                }
                findings[host] = entry
            }
            onProgress(ScanProgress(0.46, "Discovering devices", if (findings.isEmpty()) "Listening for answers" else "${findings.size} responded so far"))

            // Quiet phones and gadgets often answer only ICMP. Fold those into the same detailed pass.
            onProgress(ScanProgress(0.47, "Discovering devices", "Checking quiet devices with a ping"))
            val icmpTimes = icmpDeferred?.await() ?: emptyMap()
            for ((host, latency) in icmpTimes) {
                if (!hostSet.contains(host)) continue
                val entry = findings.getOrPut(host) { HostFindings() }
                entry.minRtt = minOf(entry.minRtt ?: latency, latency)
            }
            val icmpHosts = icmpTimes.keys.filter { hostSet.contains(it) }.toSet()

            val active = LinkedHashSet<String>()
            active.addAll(findings.keys)
            active.addAll(icmpHosts)
            network.localIP?.let { if (it in hostSet) active.add(it) }
            network.gateway?.let { gw ->
                if (gw in hostSet) active.add(gw)
                else if (subnet != null) IPv4Address.parse(gw)?.let { if (subnet.contains(it)) active.add(gw) }
            }
            val activeHosts = active.sortedBy { IPv4Address.parse(it)?.raw ?: 0L }

            // Phase 2: detailed ports on hosts that answered, plus this phone and the router.
            val detailedPorts = configuration.detailedPorts.distinct().sorted()
            val detailTargets = ArrayList<Pair<String, Int>>(activeHosts.size * detailedPorts.size)
            for (host in activeHosts) for (port in detailedPorts) detailTargets.add(host to port)
            val totalDetail = maxOf(1, detailTargets.size)
            onProgress(ScanProgress(0.50, "Identifying devices", if (activeHosts.isEmpty()) "No hosts answered" else "Inspecting ${activeHosts.size} hosts"))
            val detailHits = if (detailTargets.isEmpty()) emptyMap() else withContext(Dispatchers.IO) {
                NioTcpProbe.probe(detailTargets, timeoutMs = configuration.connectTimeoutMs, concurrency = 128) { done, _ ->
                    if (done % 24 == 0 || done == totalDetail) {
                        val fraction = 0.50 + 0.26 * done.toDouble() / totalDetail
                        onProgress(ScanProgress(fraction, "Identifying devices", "Checking common services · $done of $totalDetail"))
                    }
                }
            }

            data class PendingOpen(val host: String, val port: Int, val latencyMs: Double)
            val pending = ArrayList<PendingOpen>()
            for ((host, ports) in detailHits) for ((port, hit) in ports) pending.add(PendingOpen(host, port, hit.latencyMs))
            val bannerSem = Semaphore(32)
            val openByHost = HashMap<String, MutableList<OpenPort>>()
            val inspected = coroutineScope {
                pending.map { item ->
                    async(Dispatchers.IO) {
                        bannerSem.withPermit {
                            val info = PortCatalog.info(item.port)
                            val kind = PortCatalog.bannerKind(item.port)
                            val banner = if (kind != BannerKind.none) TcpProbe.fetchBanner(item.host, item.port, kind, configuration.bannerTimeoutMs) else null
                            item.host to OpenPort(item.port, info.service, info.risk, info.category, (item.latencyMs * 10).let { Math.round(it) / 10.0 }, banner)
                        }
                    }
                }.awaitAll()
            }
            for ((host, open) in inspected) openByHost.getOrPut(host) { ArrayList() }.add(open)
            var inspectedCount = 0
            for (host in activeHosts) {
                inspectedCount++
                if (inspectedCount == 1 || inspectedCount % 4 == 0 || inspectedCount == activeHosts.size) {
                    onProgress(ScanProgress(0.78 + 0.04 * inspectedCount / maxOf(1, activeHosts.size), "Identifying devices", if (pending.isEmpty()) "Checking common services" else "${pending.size} open services so far"))
                }
            }

            // Phase 3: reverse DNS, SNMP, NetBIOS and per-host SSDP, in parallel across responsive hosts.
            val enrichment = HashMap<String, Enrichment>()
            if (activeHosts.isNotEmpty()) {
                onProgress(ScanProgress(0.83, "Reading names", "Asking devices who they are"))
                val hostSem = Semaphore(24)
                val entries = activeHosts.map { host ->
                    async(Dispatchers.IO) {
                        hostSem.withPermit {
                            val info = Enrichment()
                            coroutineScope {
                                val dns = if (configuration.useReverseDNS) async { TcpProbe.reverseDns(host) } else null
                                val snmp = if (configuration.useSNMP) async { UdpProbe.snmpSystem(host, configuration.snmpTimeoutMs) } else null
                                val netbios = if (configuration.useNetBIOS) async { UdpProbe.netBiosNames(host) } else null
                                val ssdp = if (configuration.useSSDP) async { UdpProbe.ssdpSearch(host) } else null
                                dns?.await()?.let { info.reverseName = it }
                                snmp?.await()?.let { info.snmpName = it.name; info.snmpDescription = it.description }
                                netbios?.await()?.let { info.netbiosNames = it }
                                ssdp?.await()?.let { info.ssdpReplies = it }
                            }
                            host to info
                        }
                    }
                }.awaitAll()
                for ((host, info) in entries) enrichment[host] = info
                onProgress(ScanProgress(0.92, "Finishing up", "Matching names and makers"))
            }

            // Assemble base devices.
            val devicesByIP = LinkedHashMap<String, LocalDevice>()
            for (host in activeHosts) {
                val device = LocalDevice(identityKey = "ip:$host", ip = host)
                device.openPorts = (openByHost[host] ?: emptyList()).sortedBy { it.port }
                device.webTitle = device.openPorts.mapNotNull { open ->
                    if (open.port in PortCatalog.webPorts) BannerParsers.deviceNameFromHttpBanner(open.banner) else null
                }.firstOrNull()
                findings[host]?.let { hit ->
                    hit.minRtt?.let { device.rttMs = it }
                    if (hit.openPorts.isNotEmpty()) device.discoveryMethods.add("TCP")
                }
                if (host in icmpHosts) device.discoveryMethods.add("Ping")
                if (host == network.localIP) {
                    device.isSelf = true
                    device.discoveryMethods.add("This device")
                    LocalDevice.prettyDeviceName(configuration.selfName.ifEmpty { network.hostname })?.let { device.hostname = it }
                }
                if (host == network.gateway && !device.isSelf) {
                    device.isGateway = true
                    device.discoveryMethods.add("Router")
                }
                enrichment[host]?.let { info ->
                    info.reverseName?.trim('.')?.let { raw ->
                        val lower = raw.lowercase()
                        if (raw.isNotEmpty() && raw != host && lower != "localhost" && !lower.startsWith("localhost.")) device.hostname = raw
                    }
                    if (device.hostname == null) {
                        LocalDevice.prettyDeviceName(info.snmpName)?.let { device.hostname = it; device.discoveryMethods.add("SNMP") }
                    }
                    if (info.netbiosNames.isNotEmpty()) {
                        val names = NetBiosCodec.workstation(info.netbiosNames)
                        device.netbiosName = names.first
                        device.netbiosWorkgroup = names.second
                        device.discoveryMethods.add("NetBIOS")
                    }
                    var location: String? = null
                    var server: String? = null
                    for (reply in info.ssdpReplies) {
                        if (location == null) location = SsdpProtocol.location(reply)
                        if (server == null) server = SsdpProtocol.server(reply)
                    }
                    if (location != null || server != null) {
                        device.discoveryMethods.add("SSDP")
                        device.ssdpLocation = location
                        device.ssdpServer = server
                        if (location != null) {
                            UdpProbe.upnpDescription(location)?.let { upnp ->
                                device.ssdpFriendlyName = upnp.friendlyName
                                device.ssdpManufacturer = upnp.manufacturer
                                device.ssdpModel = upnp.modelName
                                device.ssdpModelNumber = upnp.modelNumber
                                device.ssdpUDN = upnp.udn
                            }
                        }
                    }
                }
                devicesByIP[host] = device
            }

            fun onScannedNetwork(ip: String): Boolean {
                if (subnet != null) IPv4Address.parse(ip)?.let { if (subnet.contains(it)) return true }
                if (ip == network.localIP || ip == network.gateway) return true
                return configuration.hostOverride != null
            }

            // Phase 4: merge mDNS and multicast SSDP. These can reveal devices that answered neither TCP nor ping.
            val bonjourResults = bonjourDeferred?.await() ?: emptyList()
            if (bonjourResults.isNotEmpty()) {
                for ((ip, results) in bonjourResults.filter { it.ip != null }.groupBy { it.ip!! }) {
                    if (!onScannedNetwork(ip)) continue
                    val device = devicesByIP[ip] ?: LocalDevice(identityKey = "ip:$ip", ip = ip)
                    mergeBonjour(results, device)
                    devicesByIP[ip] = device
                }
            }
            val multicastReplies = multicastDeferred?.await() ?: emptyList()
            if (multicastReplies.isNotEmpty()) {
                for ((ip, replies) in multicastReplies.groupBy { it.host }) {
                    if (!onScannedNetwork(ip)) continue
                    val device = devicesByIP[ip] ?: LocalDevice(identityKey = "ip:$ip", ip = ip)
                    device.discoveryMethods.add("SSDP")
                    var location: String? = null
                    var server: String? = null
                    for (reply in replies) {
                        if (location == null) location = SsdpProtocol.location(reply.data)
                        if (server == null) server = SsdpProtocol.server(reply.data)
                    }
                    if (server != null && device.ssdpServer == null) device.ssdpServer = server
                    if (location != null) {
                        val isNewLocation = device.ssdpLocation != location
                        device.ssdpLocation = location
                        if (isNewLocation || device.ssdpFriendlyName == null) {
                            UdpProbe.upnpDescription(location)?.let { upnp ->
                                device.ssdpFriendlyName = upnp.friendlyName
                                device.ssdpManufacturer = upnp.manufacturer
                                device.ssdpModel = upnp.modelName
                                device.ssdpModelNumber = upnp.modelNumber
                                device.ssdpUDN = upnp.udn
                            }
                        }
                    }
                    devicesByIP[ip] = device
                }
            }

            // The kernel ARP cache holds the MAC of hosts that answered ping or TCP.
            val arpEntries = withContext(Dispatchers.IO) { ArpProbe.entries() }
            val devices = devicesByIP.values.map { device ->
                if (device.mac == null) arpEntries[device.ip]?.let { device.mac = it; device.discoveryMethods.add("ARP") }
                val bonjourVendor = device.vendor
                if (device.mac != null) OUILookup.vendor(device.mac!!)?.let { device.vendor = it }
                device.vendor = when {
                    device.vendor != null -> device.vendor
                    bonjourVendor != null -> bonjourVendor
                    !device.ssdpManufacturer.isNullOrEmpty() -> device.ssdpManufacturer
                    else -> null
                }
                if (device.vendor == null) {
                    val hints = mutableListOf<String?>(
                        device.hostname, device.bonjourName, device.netbiosName, device.ssdpFriendlyName,
                        device.ssdpServer, device.ssdpModel, device.model, device.webTitle, device.webServer
                    )
                    enrichment[device.ip]?.let { hints.add(it.snmpDescription); hints.add(it.snmpName) }
                    MakerHints.vendor(hints)?.let { device.vendor = it; device.discoveryMethods.add("Name hint") }
                }
                if (device.model == null && !device.ssdpModel.isNullOrEmpty()) device.model = device.ssdpModel
                device.lastSeen = Date()
                device.refreshIdentity()
                device.kind = DeviceClassifier.classify(device)
                device
            }.sortedBy { IPv4Address.parse(it.ip)?.raw ?: 0L }

            val elapsed = (System.currentTimeMillis() - started) / 1000.0
            onProgress(ScanProgress(1.0, "Scan complete", "${devices.size} devices in ${String.format(Locale.US, "%.1f", elapsed)} s"))
            ScanSummary(devices, network, findings.size, null)
        } finally {
            try { multicastLock?.release() } catch (_: Exception) {}
        }
    }
}
