package com.peekmyip.peek

import android.content.Context
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

private enum class DeviceFilter(val title: String) {
    All("All"), New("New"), Confirmed("Confirmed"), Unconfirmed("To check"), Favorites("Favourites")
}

private data class ListedDevice(val device: LocalDevice, val isOnThisWiFi: Boolean)

private fun matchesListQuery(app: AppModel, item: ListedDevice, filter: DeviceFilter, searchText: String): Boolean {
    val device = item.device
    val annotation = app.store.annotation(device.identityKey)
    when (filter) {
        DeviceFilter.All -> {}
        DeviceFilter.New -> if (device.identityKey !in app.newDeviceKeys) return false
        DeviceFilter.Confirmed -> if (annotation?.isTrusted != true) return false
        DeviceFilter.Unconfirmed -> if (annotation?.isTrusted == true) return false
        DeviceFilter.Favorites -> if (annotation?.isFavorite != true) return false
    }
    val query = searchText.trim().lowercase()
    if (query.isEmpty()) return true
    val haystack = listOf(
        app.displayName(device), device.ip, device.mac ?: "", device.makerLine ?: "", device.modelLine ?: "",
        device.hostname ?: "", device.netbiosName ?: "", device.bonjourName ?: "", device.webTitle ?: "", device.kind.title
    ).joinToString(" ").lowercase()
    return haystack.contains(query)
}

@Composable
private fun PeekProgressBar(fraction: Float, tint: Color, height: Dp = 7.dp, modifier: Modifier = Modifier) {
    val c = LocalPeekPalette.current
    BoxWithConstraints(modifier.fillMaxWidth().height(height).clip(CircleShape).background(c.ink.copy(alpha = .08f))) {
        Box(
            Modifier.fillMaxHeight().width(maxOf(10.dp, maxWidth * fraction.coerceIn(0f, 1f))).clip(CircleShape).background(tint)
        )
    }
}

@Composable
fun WiFiScreen(app: AppModel, isDark: Boolean, onChangeTheme: (Boolean) -> Unit, onOpenDevice: (LocalDevice) -> Unit) {
    val c = LocalPeekPalette.current
    val context = LocalContext.current
    var searchText by remember { mutableStateOf("") }
    var filter by remember { mutableStateOf(DeviceFilter.All) }
    var publicIP by remember { mutableStateOf<String?>(null) }
    var publicIPFailed by remember { mutableStateOf(false) }
    var publicIPLoading by remember { mutableStateOf(true) }
    var publicIPReload by remember { mutableIntStateOf(0) }

    val permissionPrefs = remember { context.applicationContext.getSharedPreferences("peek_permissions", Context.MODE_PRIVATE) }
    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        app.wifi.refresh(); app.refreshContext()
    }
    LaunchedEffect(Unit) {
        if (!WiFiInfoProvider.hasPermission(context) && !permissionPrefs.getBoolean("wifi_asked", false)) {
            permissionPrefs.edit().putBoolean("wifi_asked", true).apply()
            permissionLauncher.launch(WiFiInfoProvider.runtimePermissions)
        }
        app.wifi.refresh()
        while (true) {
            delay(2500)
            app.wifi.refresh()
        }
    }
    LaunchedEffect(publicIPReload) {
        publicIPLoading = true
        val ip = PublicIp.fetch()
        if (ip != null) {
            publicIP = ip
            publicIPFailed = false
        } else if (publicIP == null) {
            publicIPFailed = true
        }
        publicIPLoading = false
    }

    val listedDevices = app.devices.map { ListedDevice(it, app.isOnCurrentNetwork(it)) }.filter { matchesListQuery(app, it, filter, searchText) }
    val offlineListed = app.offlineDevices.map { ListedDevice(it, false) }.filter { matchesListQuery(app, it, filter, searchText) }

    fun countFor(item: DeviceFilter): Int = when (item) {
        DeviceFilter.All -> listedDevices.size
        DeviceFilter.New -> app.newCount
        DeviceFilter.Confirmed -> listedDevices.count { app.store.annotation(it.device.identityKey)?.isTrusted == true }
        DeviceFilter.Unconfirmed -> listedDevices.count { app.store.annotation(it.device.identityKey)?.isTrusted != true }
        DeviceFilter.Favorites -> listedDevices.count { app.store.annotation(it.device.identityKey)?.isFavorite == true }
    }

    val headerSubtitle = when {
        app.isScanning -> app.progress?.phase ?: "Scanning"
        else -> when (val state = app.wifi.state) {
            is WiFiInfoState.Loaded -> state.link.ssid
            is WiFiInfoState.Limited -> "Connected · ${state.ip}"
            else -> app.network.localIP?.let { "Connected · $it" } ?: "Not connected to Wi-Fi"
        }
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize().statusBarsPadding(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 112.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "header") { PeekHeader("Wi-Fi", headerSubtitle, isDark, onChangeTheme) }
        item(key = "wifiCard") { WiFiCard(app, context) }
        item(key = "scanCard") { ScanCard(app) }

        if (app.devices.isNotEmpty()) {
            item(key = "onTitle") { SectionTitle("On this Wi-Fi", "${listedDevices.size} on this Wi-Fi") }
            item(key = "stats") {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    StatTile("${app.onlineCount}", "Online", modifier = Modifier.weight(1f))
                    StatTile("${app.trustedCount}", "Confirmed", tint = c.accent, modifier = Modifier.weight(1f))
                    StatTile("${app.newCount}", "New", tint = if (app.newCount > 0) c.info else c.ink, modifier = Modifier.weight(1f))
                }
            }
            item(key = "search") { SearchField(searchText, { searchText = it }, "Search name, IP or maker") }
            item(key = "filters") {
                Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (item in DeviceFilter.entries) {
                        FilterChip(item.title, countFor(item), filter == item, showCount = item != DeviceFilter.All) { filter = item }
                    }
                }
            }
            if (listedDevices.isEmpty()) {
                item(key = "emptyList") {
                    EmptyStateView(
                        symbol = "magnifyingglass", title = "No matching devices",
                        message = if (filter == DeviceFilter.All) "Try a different name, IP address or maker." else "No device fits this filter right now."
                    )
                }
            } else {
                items(listedDevices.size, key = { listedDevices[it].device.identityKey }) { index ->
                    val item = listedDevices[index]
                    DeviceRow(app, item.device, item.isOnThisWiFi) { onOpenDevice(item.device) }
                }
            }
            if (offlineListed.isNotEmpty()) {
                item(key = "offlineTitle") { SectionTitle("Not answering now", "${offlineListed.size} saved from before") }
                item(key = "offlineNote") {
                    Text(
                        "Remembered from earlier scans of this Wi-Fi. They did not answer this time, so they are not counted above.",
                        style = peekStyle(11.5f), color = c.inkTertiary, modifier = Modifier.padding(horizontal = 4.dp)
                    )
                }
                items(offlineListed.size, key = { "offline-${offlineListed[it].device.identityKey}" }) { index ->
                    val item = offlineListed[index]
                    DeviceRow(app, item.device, false) { onOpenDevice(item.device) }
                }
            }
            item(key = "footnote") {
                Text(
                    "Bright rows answered on this Wi-Fi just now. Dimmed rows are devices Peek saved earlier that didn't answer this time: they may be asleep, switched off or on another Wi-Fi. Phones in deep sleep and networks with client isolation can stay quiet; Android may also hide hardware addresses and filter mDNS on some networks.",
                    style = peekStyle(11.5f), color = c.inkTertiary, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 2.dp)
                )
            }
        }

        item(key = "connection") { ConnectionCard(app, context, publicIP, publicIPFailed, publicIPLoading) { publicIPReload++ } }
        item(key = "speed") { SpeedCard(app) }
        if (app.speed.history.isNotEmpty()) item(key = "speedHistory") { SpeedHistoryCard(app) }
        item(key = "disclaimer") {
            Text(
                "Peek pings every address in your subnet and listens for TCP, Bonjour, SSDP/UPnP, NetBIOS, SNMP and DNS answers. It never changes your router, and Android hides hardware addresses on newer releases for many gadgets.",
                style = peekStyle(11.5f), color = c.inkTertiary, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp)
            )
        }
    }
}

@Composable
private fun WiFiCard(app: AppModel, context: Context) {
    val c = LocalPeekPalette.current
    val state = app.wifi.state
    Column(Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        when (state) {
            is WiFiInfoState.Unknown -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                CircularProgressIndicator(color = c.accent, strokeWidth = 2.5.dp, modifier = Modifier.size(22.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text("Reading Wi-Fi details", style = peekStyle(15.5f, FontWeight.Bold), color = c.ink)
                    Text("Allow Location and Nearby Wi-Fi devices when Android asks. Peek needs them only to show the network name and signal.", style = peekStyle(12.5f, FontWeight.Medium), color = c.inkTertiary)
                }
            }
            is WiFiInfoState.Loaded -> {
                val link = state.link
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    KindIcon("wifi", 46.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(link.ssid, style = peekStyle(20f, FontWeight.ExtraBold), color = c.ink, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        val secure = link.isSecure
                        val signal = link.signalStrength
                        FlowChips {
                            if (secure != null) {
                                Pill(
                                    if (secure) "Password protected" else "Open network",
                                    color = if (secure) c.accent else c.warning,
                                    background = if (secure) c.accentSoft else c.warningSoft,
                                    symbol = if (secure) "lock.fill" else "lock.open.fill"
                                )
                            }
                            if (signal != null) {
                                Pill(WiFiQuality.label(signal, link.rssiDbm), color = c.inkSecondary, background = c.neutralSoft)
                            }
                        }
                    }
                    Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        SignalBars(WiFiQuality.bars(link.signalStrength, link.rssiDbm), height = 20.dp)
                        Text(Formatters.rssi(link.rssiDbm), style = peekStyle(12f, FontWeight.SemiBold), color = c.inkSecondary, maxLines = 2, textAlign = TextAlign.End, modifier = Modifier.widthIn(min = 54.dp, max = 86.dp))
                    }
                }
                if (app.wifi.history.size >= 2) {
                    val values = app.wifi.history.map { it.rssi.toFloat() }
                    val low = maxOf(-100f, minOf(values.min(), -55f) - 3f)
                    val high = minOf(-20f, maxOf(values.max(), -35f) + 3f)
                    Column(Modifier.padding(top = 2.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("Signal over the last few minutes", style = peekStyle(11.5f, FontWeight.SemiBold), color = c.inkTertiary)
                        SignalChart(values, low, high, 92.dp)
                    }
                }
                Column {
                    InfoRow("BSSID (router)", link.bssid ?: "Not shared by Android", mono = true, valueColor = if (link.bssid == null) c.inkTertiary else c.ink)
                    ThinDivider()
                    InfoRow("Signal", "${Formatters.rssi(link.rssiDbm)} · ${if (app.wifi.history.isEmpty()) "measured now" else "${app.wifi.history.size} samples"}")
                }
                Text(
                    "Android shows only the Wi-Fi network you're connected to, not other networks nearby. RSSI is the raw value Android reports; the strength label is estimated from it.",
                    style = peekStyle(11.5f), color = c.inkTertiary
                )
            }
            is WiFiInfoState.Limited -> Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    KindIcon("wifi", 46.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("Connected to Wi-Fi", style = peekStyle(17f, FontWeight.ExtraBold), color = c.ink)
                        Pill("IP ${state.ip} · name hidden", color = c.inkSecondary, background = c.neutralSoft)
                    }
                }
                Text(
                    "You're online on Wi-Fi, and Peek can scan this network. Android didn't share the network name, router address or signal with this app, so those details stay blank. Your local IP and subnet still let discovery below work normally.",
                    style = peekStyle(12.5f, FontWeight.Medium), color = c.inkSecondary
                )
            }
            is WiFiInfoState.LocationDenied -> PermissionBlock(
                symbol = "location.slash.fill", title = if (Build.VERSION.SDK_INT >= 33) "Location and Nearby Wi-Fi are off" else "Location access is off",
                message = if (Build.VERSION.SDK_INT >= 33)
                    "Android only reveals the Wi-Fi name, BSSID and signal to apps with Location and Nearby Wi-Fi devices permission. Peek never stores your location, and scanning still works from your IP address alone."
                else "Android only reveals the Wi-Fi name, BSSID and signal to apps with location permission. Peek never stores your location, and scanning still works from your IP address alone.",
                context = context, showSettings = true
            )
            is WiFiInfoState.Restricted -> PermissionBlock(
                symbol = "lock.fill", title = "Wi-Fi details are restricted",
                message = "This Android phone doesn't allow Peek to read Wi-Fi details right now (for example because of a work profile or device management policy).",
                context = context, showSettings = false
            )
            is WiFiInfoState.Unavailable -> PermissionBlock(
                symbol = "wifi.slash", title = "Wi-Fi details unavailable", message = state.message, context = context, showSettings = false
            )
        }
    }
}

@Composable
private fun PermissionBlock(symbol: String, title: String, message: String, context: Context, showSettings: Boolean) {
    val c = LocalPeekPalette.current
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            KindIcon(symbol, 42.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = peekStyle(15.5f, FontWeight.Bold), color = c.ink)
                Text(message, style = peekStyle(12.5f, FontWeight.Medium), color = c.inkTertiary)
            }
        }
        if (showSettings) {
            PeekButton("Open Settings", { openAppSettings(context) }, compact = true, icon = "gearshape")
        }
    }
}

@Composable
private fun PublicIPRow(publicIP: String?, failed: Boolean, loading: Boolean, onReload: () -> Unit) {
    val c = LocalPeekPalette.current
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("Public IP", style = peekStyle(13.5f, FontWeight.SemiBold), color = c.inkSecondary, modifier = Modifier.width(108.dp))
        when {
            publicIP != null -> {
                Text(publicIP, style = TextStyleMono, color = c.ink, modifier = Modifier.weight(1f))
                Box(Modifier.size(28.dp).clip(CircleShape).clickable { onReload() }, contentAlignment = Alignment.Center) { PeekIcon("arrow.clockwise", 13.dp, c.accent) }
            }
            failed && !loading -> {
                Text("Couldn't check right now", style = peekStyle(14f, FontWeight.Medium), color = c.inkTertiary, modifier = Modifier.weight(1f))
                Text("Retry", style = peekStyle(13f, FontWeight.SemiBold), color = c.accent, modifier = Modifier.clip(CircleShape).clickable { onReload() }.padding(6.dp))
            }
            else -> Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                CircularProgressIndicator(color = c.accent, strokeWidth = 2.dp, modifier = Modifier.size(15.dp))
                Text("Checking…", style = peekStyle(14f, FontWeight.Medium), color = c.inkTertiary)
            }
        }
    }
}

@Composable
private fun ConnectionCard(app: AppModel, context: Context, publicIP: String?, publicIPFailed: Boolean, publicIPLoading: Boolean, onReloadIP: () -> Unit) {
    val c = LocalPeekPalette.current
    val network = app.network
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle("This connection")
        Column(Modifier.glassCard()) {
            InfoRow("Local IP", network.localIP ?: "Not connected", mono = true)
            ThinDivider()
            InfoRow("Subnet", network.cidr ?: "Not available", mono = true)
            ThinDivider()
            InfoRow("Netmask", network.netmask ?: "Not available", mono = true)
            ThinDivider()
            InfoRow("Gateway", network.gateway ?: "Not found", mono = true, valueColor = if (network.gateway == null) c.inkTertiary else c.ink)
            ThinDivider()
            InfoRow("DNS servers", if (network.dnsServers.isEmpty()) "Not available" else network.dnsServers.joinToString(", "), mono = true)
            ThinDivider()
            InfoRow("Interface", network.interfaceName?.let { "$it${if (network.isWiFi) " (Wi-Fi)" else ""}" } ?: "Not connected")
            ThinDivider()
            InfoRow("This Android phone", AndroidNetworkInfo.selfDeviceName(context))
            ThinDivider()
            PublicIPRow(publicIP, publicIPFailed, publicIPLoading, onReloadIP)
        }
    }
}

@Composable
private fun ScanCard(app: AppModel) {
    val c = LocalPeekPalette.current
    val scanning = app.isScanning
    Column(Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.size(46.dp), contentAlignment = Alignment.Center) {
                if (scanning) RadarRings("wifi") else KindIcon(if (app.devices.isEmpty()) "wifi" else "checkmark.seal.fill", 46.dp)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    when {
                        scanning -> app.progress?.phase ?: "Scanning"
                        app.scannedAt == null -> "Ready to scan"
                        else -> "${app.devices.size} device${if (app.devices.size == 1) "" else "s"} on your network"
                    },
                    style = peekStyle(15.5f, FontWeight.Bold), color = c.ink
                )
                Text(
                    when {
                        scanning -> "Looking for devices on your Wi-Fi. Keep Peek open for the best results."
                        app.lastScanMessage != null -> app.lastScanMessage!!
                        app.scannedAt != null -> "Last scan ${Formatters.relativeTime(app.scannedAt!!)}."
                        else -> "See every phone, laptop, TV and smart gadget on your Wi-Fi."
                    },
                    style = peekStyle(12.5f, FontWeight.Medium), color = c.inkTertiary
                )
            }
            if (scanning) {
                PeekButton("Stop", { app.cancelScan() }, kind = PeekButtonKind.Glass, compact = true, tint = c.ink)
            } else {
                PeekButton(if (app.scannedAt == null) "Scan" else "Scan again", { app.startScan() }, compact = true, icon = "arrow.clockwise")
            }
        }
        if (scanning) {
            val fraction = app.progressFraction.toFloat()
            BoxWithConstraints(Modifier.fillMaxWidth().height(7.dp).clip(CircleShape).background(c.ink.copy(alpha = .08f))) {
                Box(Modifier.fillMaxHeight().width(maxOf(12.dp, maxWidth * fraction.coerceIn(0f, 1f))).clip(CircleShape).background(Brush.horizontalGradient(listOf(c.accentBright, c.accent))))
            }
            val detail = app.progress?.detail
            if (!detail.isNullOrEmpty()) Text(detail, style = peekStyle(11.5f, FontWeight.Medium), color = c.inkTertiary)
        }
    }
}

@Composable
private fun SpeedMetric(title: String, value: Double?, unit: String, symbol: String, tint: Color, modifier: Modifier = Modifier, digits: Int = 1) {
    val c = LocalPeekPalette.current
    Column(modifier.glassTile(18.dp).padding(horizontal = 10.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            PeekIcon(symbol, 11.dp, tint)
            Text(title.uppercase(), style = peekStyle(10.5f, FontWeight.Bold), color = c.inkTertiary, maxLines = 1)
        }
        Row(verticalAlignment = Alignment.Bottom) {
            Text(
                when { value == null -> "–"; value >= 100 -> String.format(java.util.Locale.US, "%.0f", value); else -> String.format(java.util.Locale.US, "%.${digits}f", value) },
                style = peekStyle(23f, FontWeight.ExtraBold), color = c.ink, maxLines = 1, modifier = Modifier.weight(1f, fill = false)
            )
            Spacer(Modifier.width(3.dp))
            Text(unit, style = peekStyle(10.5f, FontWeight.SemiBold), color = c.inkTertiary, modifier = Modifier.padding(bottom = 4.dp))
        }
    }
}

@Composable
private fun SpeedStatus(app: AppModel) {
    val c = LocalPeekPalette.current
    val phase = app.speed.phase
    when (phase) {
        SpeedTestPhase.Idle -> {}
        SpeedTestPhase.Latency -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            CircularProgressIndicator(color = c.accent, strokeWidth = 2.dp, modifier = Modifier.size(16.dp))
            Text("Checking how quickly the test server answers…", style = peekStyle(13f, FontWeight.Medium), color = c.inkSecondary)
        }
        is SpeedTestPhase.Download -> SpeedProgressBlock("Downloading", phase.progress, app.speed.liveMbps, c.accent)
        is SpeedTestPhase.Upload -> SpeedProgressBlock("Uploading", phase.progress, app.speed.liveMbps, c.info)
        SpeedTestPhase.Finished -> Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            PeekIcon("checkmark.circle.fill", 16.dp, c.accent)
            Text("Test complete. Tap Test again to compare at another time of day.", style = peekStyle(13f, FontWeight.Medium), color = c.inkSecondary)
        }
        is SpeedTestPhase.Failed -> Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PeekIcon("exclamationmark.triangle.fill", 16.dp, c.warning)
            Text(phase.message, style = peekStyle(13f, FontWeight.Medium), color = c.inkSecondary)
        }
    }
}

@Composable
private fun SpeedProgressBlock(label: String, progress: Double, live: Double?, tint: Color) {
    val c = LocalPeekPalette.current
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(label, style = peekStyle(13f, FontWeight.SemiBold), color = c.inkSecondary, modifier = Modifier.weight(1f))
            if (live != null) Text("${Formatters.mbits(live)} Mbps", style = peekStyle(13f, FontWeight.Bold), color = tint)
        }
        PeekProgressBar(progress.toFloat(), tint)
    }
}

@Composable
private fun SpeedCard(app: AppModel) {
    val c = LocalPeekPalette.current
    val speed = app.speed
    val latest = speed.history.firstOrNull()
    Column(Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        SectionTitle("Speed test", "Cloudflare")
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            SpeedMetric("Download", speed.downloadMbps ?: latest?.downloadMbps, "Mbps", "arrow.down", c.accent, Modifier.weight(1f))
            SpeedMetric("Upload", speed.uploadMbps ?: latest?.uploadMbps, "Mbps", "arrow.up", c.info, Modifier.weight(1f))
            SpeedMetric("Latency", speed.latencyMs ?: latest?.latencyMs, "ms", "timer", c.warning, Modifier.weight(1f), digits = 0)
        }
        SpeedStatus(app)
        if (speed.isRunning) {
            PeekButton("Stop test", { speed.cancel() }, Modifier.fillMaxWidth(), kind = PeekButtonKind.Glass, tint = c.ink)
        } else {
            PeekButton(if (speed.history.isEmpty()) "Start test" else "Test again", { speed.start() }, Modifier.fillMaxWidth(), icon = "speedometer")
        }
        Text(
            "Downloads 40 MB and uploads 8 MB to Cloudflare's nearest server (speed.cloudflare.com), for up to 10 seconds each way. Results depend on Wi-Fi, distance and how busy the line is.",
            style = peekStyle(11.5f), color = c.inkTertiary
        )
    }
}

@Composable
private fun SpeedHistoryCard(app: AppModel) {
    val c = LocalPeekPalette.current
    val history = app.speed.history
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle("Recent tests", "${history.size} saved")
        Column(Modifier.glassCard()) {
            history.take(5).forEachIndexed { index, item ->
                if (index > 0) ThinDivider()
                Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(Formatters.relativeTime(item.date), style = peekStyle(13.5f, FontWeight.SemiBold), color = c.ink)
                        Text(Formatters.dayAndTime(item.date), style = peekStyle(11f, FontWeight.Medium), color = c.inkTertiary)
                    }
                    Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text("↓ ${Formatters.mbits(item.downloadMbps)} Mbps", style = peekStyle(13f, FontWeight.Bold), color = c.accent)
                        Text("↑ ${Formatters.mbits(item.uploadMbps)} Mbps · ${Formatters.latencyShort(item.latencyMs)}", style = peekStyle(11.5f, FontWeight.Medium), color = c.inkTertiary)
                    }
                }
            }
        }
    }
}

private fun deviceSubtitle(device: LocalDevice, isOnThisWiFi: Boolean): String {
    val parts = ArrayList<String>()
    if (!isOnThisWiFi) parts.add("Not on this Wi-Fi now")
    if (device.hasFriendlyName) {
        if (!device.isSelf) parts.add(device.kind.title)
        device.makerLine?.let { parts.add(it) }
        device.modelLine?.let { if (it != device.makerLine && it.length <= 28) parts.add(it) }
    } else {
        device.makerLine?.let { parts.add(it) }
        device.modelLine?.let { if (it != device.makerLine && it.length <= 28) parts.add(it) }
    }
    device.hostLine?.let { host ->
        if (host.length <= 28 && host != device.makerLine && host != device.modelLine) parts.add(host)
    }
    if (parts.isEmpty()) parts.add(if (device.isSelf) "On this Wi-Fi" else "No name shared yet")
    return parts.joinToString(" · ")
}

@Composable
fun DeviceRow(app: AppModel, device: LocalDevice, isOnThisWiFi: Boolean, onClick: () -> Unit) {
    val c = LocalPeekPalette.current
    val annotation = app.store.annotation(device.identityKey)
    val name = app.displayName(device)
    val isNew = device.identityKey in app.newDeviceKeys
    val trusted = annotation?.isTrusted == true
    val risky = device.highestRiskPort

    Box(Modifier.fillMaxWidth()) {
        Row(
            Modifier.graphicsLayer { alpha = if (isOnThisWiFi) 1f else 0.55f }.clickable { onClick() }.glassCard(22.dp, 12.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Box {
                KindIcon(device.kind.symbolName, 46.dp)
                if (annotation?.isFavorite == true) {
                    Box(
                        Modifier.align(Alignment.BottomEnd).offset(x = 3.dp, y = 3.dp).size(15.dp).clip(CircleShape).background(Color.White),
                        contentAlignment = Alignment.Center
                    ) { PeekIcon("star.fill", 13.dp, Color(0xFFF2A900)) }
                }
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(name, style = peekStyle(15f, FontWeight.SemiBold), color = c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                    if (!device.isSelf) {
                        if (isNew) Pill("New", color = c.info, background = c.infoSoft)
                        else if (trusted) PeekIcon("checkmark.seal.fill", 13.dp, c.accent)
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    Text(device.ip, style = TextStyleMono.copy(fontSize = sp(12.0), lineHeight = sp(16.0)), color = c.inkSecondary)
                    if (device.isGateway && isOnThisWiFi) BadgeDot("Router", c.inkSecondary, c.neutralSoft)
                    if (risky != null && isOnThisWiFi) {
                        BadgeDot(if (risky.risk == RiskLevel.critical) "${risky.service} open" else "Check ${risky.service}", riskColor(c, risky.risk), riskSoft(c, risky.risk))
                    }
                }
                Text(deviceSubtitle(device, isOnThisWiFi), style = peekStyle(12.5f), color = c.inkTertiary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                when {
                    device.isSelf -> Pill("You", color = c.accent, background = c.accentSoft)
                    !isOnThisWiFi -> Pill("Offline", color = c.inkSecondary, background = c.neutralSoft)
                    device.rttMs != null -> Text(Formatters.latencyShort(device.rttMs), style = peekStyle(11.5f, FontWeight.SemiBold), color = c.inkTertiary)
                }
                PeekIcon("chevron.right", 13.dp, c.inkFaint)
            }
        }
        if (isNew && !device.isSelf && isOnThisWiFi) {
            Box(Modifier.align(Alignment.CenterStart).padding(start = 3.dp).width(3.5.dp).height(30.dp).clip(CircleShape).background(c.info))
        }
    }
}

