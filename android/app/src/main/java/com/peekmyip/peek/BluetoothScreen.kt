package com.peekmyip.peek

import android.content.Context
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private enum class BleFilterOption(val title: String) { All("All"), Named("Named"), Favourites("Favourites") }

private enum class BleSortOption(val title: String, val symbol: String) {
    Signal("Strongest signal", "cellularbars"), Name("Name", "textformat.abc"), Recent("Last seen", "clock")
}

@Composable
fun BluetoothScreen(app: AppModel, isDark: Boolean, onChangeTheme: (Boolean) -> Unit, onOpenBle: (BleDevice) -> Unit) {
    val c = LocalPeekPalette.current
    val context = LocalContext.current
    val scanner = app.ble
    var filter by remember { mutableStateOf(BleFilterOption.All) }
    var sort by remember { mutableStateOf(BleSortOption.Signal) }
    var searchText by remember { mutableStateOf("") }
    var sortMenuOpen by remember { mutableStateOf(false) }

    val permissionPrefs = remember { context.applicationContext.getSharedPreferences("peek_permissions", Context.MODE_PRIVATE) }
    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        scanner.onPermissionsChanged()
    }
    LaunchedEffect(Unit) {
        if (!BleScanner.hasPermissions(context) && !permissionPrefs.getBoolean("ble_asked", false)) {
            permissionPrefs.edit().putBoolean("ble_asked", true).apply()
            permissionLauncher.launch(BleScanner.runtimePermissions)
        }
        scanner.autoStartIfNeeded()
    }
    DisposableEffect(Unit) {
        onDispose {
            // Leaving the tab pauses the radio; returning resumes it through autoStartIfNeeded().
            scanner.stopScanning()
        }
    }

    val visible = remember(scanner.devices, filter, sort, searchText, scanner.favorites) {
        val query = searchText.trim().lowercase()
        val filtered = scanner.devices.filter { device ->
            when (filter) {
                BleFilterOption.All -> true
                BleFilterOption.Named -> !device.name.isNullOrEmpty()
                BleFilterOption.Favourites -> device.isFavorite || scanner.favorites.contains(device.id.uppercase())
            }
        }.filter { device ->
            if (query.isEmpty()) true else listOf(device.name ?: "", device.companyName ?: "", device.kind.title).joinToString(" ").lowercase().contains(query)
        }
        when (sort) {
            BleSortOption.Signal -> filtered.sortedByDescending { it.smoothedRssi }
            BleSortOption.Name -> filtered.sortedBy { it.displayName.lowercase() }
            BleSortOption.Recent -> filtered.sortedByDescending { it.lastSeen }
        }
    }

    val subtitle = when {
        scanner.state != BleScanState.PoweredOn -> scanner.state.title
        scanner.isScanning -> if (scanner.devices.isEmpty()) "Scanning for Bluetooth devices" else "${scanner.devices.size} nearby · scanning live"
        else -> "${scanner.devices.size} device${if (scanner.devices.size == 1) "" else "s"} seen"
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize().statusBarsPadding(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 112.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "header") { PeekHeader("Bluetooth", subtitle, isDark, onChangeTheme) }

        if (scanner.state != BleScanState.PoweredOn) {
            item(key = "state") { BleStateCard(scanner.state, context) }
        }
        if (scanner.state == BleScanState.PoweredOn) {
            item(key = "scan") { BleScanCard(scanner) }
        }

        if (scanner.devices.isNotEmpty()) {
            item(key = "search") { SearchField(searchText, { searchText = it }, "Search name, maker or type") }
            item(key = "chips") {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        Modifier.weight(1f).horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        for (item in BleFilterOption.entries) {
                            val count = when (item) {
                                BleFilterOption.All -> scanner.devices.size
                                BleFilterOption.Named -> scanner.devices.count { !it.name.isNullOrEmpty() }
                                BleFilterOption.Favourites -> scanner.devices.count { it.isFavorite || scanner.favorites.contains(it.id.uppercase()) }
                            }
                            FilterChip(item.title, count, filter == item, showCount = item != BleFilterOption.All) { filter = item }
                        }
                    }
                    Box {
                        Box(
                            Modifier.size(46.dp, 36.dp).clip(CircleShape).background(c.glassFillSoft).border(1.dp, c.glassStroke, CircleShape)
                                .clickable { sortMenuOpen = true },
                            contentAlignment = Alignment.Center
                        ) { PeekIcon("arrow.up.arrow.down", 14.dp, c.ink) }
                        DropdownMenu(expanded = sortMenuOpen, onDismissRequest = { sortMenuOpen = false }) {
                            for (option in BleSortOption.entries) {
                                DropdownMenuItem(
                                    text = {
                                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                            PeekIcon(option.symbol, 15.dp, if (option == sort) c.accent else c.ink)
                                            Text(option.title, style = peekStyle(14f, if (option == sort) FontWeight.Bold else FontWeight.Medium), color = c.ink)
                                        }
                                    },
                                    onClick = { sort = option; sortMenuOpen = false }
                                )
                            }
                        }
                    }
                }
            }
            if (visible.isEmpty()) {
                item(key = "noMatches") {
                    EmptyStateView(
                        symbol = "dot.radiowaves.left.and.right", title = "Nothing matches",
                        message = "Try another filter or clear the search. Unnamed devices may appear under \"All\"."
                    )
                }
            } else {
                items(visible.size, key = { "ble-${visible[it].id}" }) { index ->
                    val device = visible[index]
                    BleRow(device, scanner.isFavorite(device.id) || device.isFavorite) { onOpenBle(device) }
                }
            }
        } else if (scanner.state == BleScanState.PoweredOn) {
            item(key = "noDevices") {
                EmptyStateView(
                    symbol = "antenna.radiowaves.left.and.right",
                    title = if (scanner.isScanning) "Listening for Bluetooth devices" else "No Bluetooth devices yet",
                    message = if (scanner.isScanning)
                        "Peek is waiting for nearby gadgets to announce themselves. Headphones, watches, trackers and smart home sensors usually show up within a few seconds."
                    else "Tap Scan to look for nearby Bluetooth Low Energy devices again."
                )
            }
        }

        item(key = "footnote") {
            Text(
                "Android shows Peek Bluetooth Low Energy advertisers while the app is open and the screen is on. Classic Bluetooth devices and BLE gadgets that don't advertise stay invisible. On Android 12 and newer the address shown is usually a random address the gadget rotates, not a fixed hardware address, and scanning needs the Nearby devices permission.",
                style = peekStyle(11.5f), color = c.inkTertiary, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp)
            )
        }
    }
}

@Composable
private fun BleStateCard(state: BleScanState, context: Context) {
    val c = LocalPeekPalette.current
    when (state) {
        BleScanState.PoweredOn -> {}
        BleScanState.Unauthorized, BleScanState.PoweredOff -> Column(
            Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                KindIcon("antenna.radiowaves.left.and.right.slash", 42.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(state.title, style = peekStyle(15.5f, FontWeight.Bold), color = c.ink)
                    Text(state.detail, style = peekStyle(12.5f, FontWeight.Medium), color = c.inkTertiary)
                }
            }
            PeekButton("Open Settings", { openAppSettings(context) }, compact = true, icon = "gearshape")
        }
        BleScanState.Unsupported -> Row(
            Modifier.glassCard(), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            KindIcon("antenna.radiowaves.left.and.right.slash", 42.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(state.title, style = peekStyle(15.5f, FontWeight.Bold), color = c.ink)
                Text(state.detail, style = peekStyle(12.5f, FontWeight.Medium), color = c.inkTertiary)
            }
        }
        BleScanState.Unknown, BleScanState.Resetting -> Row(
            Modifier.glassCard(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            CircularProgressIndicator(color = c.accent, strokeWidth = 2.5.dp, modifier = Modifier.size(22.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(state.title, style = peekStyle(15.5f, FontWeight.Bold), color = c.ink)
                Text(state.detail, style = peekStyle(12.5f, FontWeight.Medium), color = c.inkTertiary)
            }
        }
    }
}

@Composable
private fun BleScanCard(scanner: BleScanner) {
    val c = LocalPeekPalette.current
    Row(
        Modifier.glassCard(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Box(Modifier.size(46.dp), contentAlignment = Alignment.Center) {
            if (scanner.isScanning) RadarRings("dot.radiowaves.left.and.right", size = 46.dp)
            else KindIcon("dot.radiowaves.left.and.right", 46.dp)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                if (scanner.isScanning) "Scanning live" else if (scanner.devices.isEmpty()) "Ready to scan" else "Scan paused",
                style = peekStyle(15.5f, FontWeight.Bold), color = c.ink
            )
            Text(
                if (scanner.isScanning) "Signal strengths refresh about twice a second." else "Tap Scan to refresh signal strengths and look for new gadgets.",
                style = peekStyle(12.5f, FontWeight.Medium), color = c.inkTertiary
            )
        }
        Spacer(Modifier.width(2.dp))
        if (scanner.isScanning) {
            PeekButton("Stop", { scanner.toggleScanning() }, kind = PeekButtonKind.Glass, compact = true, tint = c.ink, icon = "stop.fill")
        } else {
            PeekButton("Scan", { scanner.toggleScanning() }, compact = true, icon = "arrow.clockwise")
        }
    }
}

@Composable
private fun bleSubtitle(device: BleDevice): String {
    val company = device.companyName
    return when {
        !company.isNullOrEmpty() -> "$company · ${device.kind.title}"
        device.kind != BleKind.unknown -> device.kind.title
        device.serviceUuids.isNotEmpty() -> "Advertises ${device.serviceUuids.size} service${if (device.serviceUuids.size == 1) "" else "s"}"
        else -> device.kind.title
    }
}

@Composable
fun BleRow(device: BleDevice, isFavorite: Boolean, onClick: () -> Unit) {
    val c = LocalPeekPalette.current
    val bars = device.signalBars
    val tint = signalColor(c, bars)
    Row(
        Modifier.fillMaxWidth().clickable { onClick() }.glassCard(20.dp, 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        KindIcon(device.kind.symbolName, 46.dp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                Text(
                    device.displayName, style = peekStyle(15f, FontWeight.SemiBold).copy(fontStyle = if (device.name.isNullOrEmpty()) FontStyle.Italic else FontStyle.Normal),
                    color = if (device.name.isNullOrEmpty()) c.inkSecondary else c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false)
                )
                if (isFavorite) PeekIcon("star.fill", 12.dp, Color(0xFFF2A900))
            }
            Text(bleSubtitle(device), style = peekStyle(12.5f), color = c.inkTertiary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                BadgeDot(device.proximity, tint, tint.copy(alpha = .13f))
                if (device.connectable == true) BadgeDot("Connectable", c.inkSecondary, c.neutralSoft)
            }
        }
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(5.dp)) {
            SignalBars(bars, tint, 16.dp)
            Text(BleSignal.formattedRssi(Math.round(device.smoothedRssi).toInt()), style = TextStyleMono.copy(fontSize = sp(12.0), lineHeight = sp(16.0), fontWeight = FontWeight.SemiBold), color = c.inkSecondary)
        }
    }
}
