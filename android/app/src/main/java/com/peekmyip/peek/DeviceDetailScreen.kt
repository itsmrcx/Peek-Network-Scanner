package com.peekmyip.peek

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp

private fun discoveryLabel(device: LocalDevice): String {
    val order = listOf("TCP", "Bonjour", "SSDP", "NetBIOS", "This device", "Router")
    val known = order.filter { device.discoveryMethods.contains(it) }
    val extras = device.discoveryMethods.filter { it !in order }.sorted()
    val all = known + extras
    return if (all.isEmpty()) "TCP" else all.joinToString(", ")
}

@Composable
fun DeviceDetailScreen(app: AppModel, snapshot: LocalDevice, isDark: Boolean, onBack: () -> Unit, onOpenBle: (BleDevice) -> Unit) {
    val c = LocalPeekPalette.current
    val device = app.devices.firstOrNull { it.identityKey == snapshot.identityKey }
        ?: app.offlineDevices.firstOrNull { it.identityKey == snapshot.identityKey }
        ?: snapshot
    val annotation = app.store.annotation(device.identityKey)
    val trusted = annotation?.isTrusted == true
    val favorite = annotation?.isFavorite == true
    val isNew = device.identityKey in app.newDeviceKeys

    var renameOpen by remember { mutableStateOf(false) }
    var renameText by remember { mutableStateOf("") }
    var showForgetConfirm by remember { mutableStateOf(false) }
    var notesDraft by remember(device.identityKey) { mutableStateOf(annotation?.notes ?: "") }
    val savedNotes = annotation?.notes ?: ""
    val notesChanged = notesDraft != savedNotes

    // Save a pending note when the page closes, mirroring the iOS onDisappear behaviour.
    DisposableEffect(device.identityKey) {
        onDispose {
            val currentNotes = app.store.annotation(device.identityKey)?.notes ?: ""
            if (notesDraft != currentNotes && (notesDraft.isNotEmpty() || currentNotes.isNotEmpty())) {
                app.setNotes(device, notesDraft)
            }
        }
    }

    if (renameOpen) {
        RenameDialog(
            initial = annotation?.userLabel ?: "", onDismiss = { renameOpen = false },
            onSave = { value -> app.rename(device, value); renameOpen = false }
        )
    }
    if (showForgetConfirm) {
        AlertDialog(
            onDismissRequest = { showForgetConfirm = false },
            title = { Text("Forget ${app.displayName(device)}?", style = peekStyle(19f, FontWeight.Bold)) },
            text = { Text("Peek removes your label, notes and confirmation for this device. The next scan treats it as new again.", style = peekStyle(14f)) },
            confirmButton = {
                TextButton(onClick = { showForgetConfirm = false; app.forget(device); onBack() }) {
                    Text("Forget device", color = c.danger, style = peekStyle(15f, FontWeight.Bold))
                }
            },
            dismissButton = { TextButton(onClick = { showForgetConfirm = false }) { Text("Cancel", style = peekStyle(15f, FontWeight.SemiBold)) } },
            containerColor = c.backgroundTop, titleContentColor = c.ink, textContentColor = c.inkSecondary
        )
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize().statusBarsPadding(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 40.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "top") {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(
                    Modifier.heightIn(min = 36.dp).clip(CircleShape).background(c.glassFillSoft).border(1.dp, c.glassStroke, CircleShape)
                        .clickable { onBack() }.padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    PeekIcon("chevron.left", 12.dp, c.ink)
                    Text("Wi-Fi", style = peekStyle(14.5f, FontWeight.SemiBold), color = c.ink)
                }
                Text("Device details", style = peekStyle(13.5f, FontWeight.SemiBold), color = c.inkSecondary, textAlign = TextAlign.Center, maxLines = 1, modifier = Modifier.weight(1f))
                PeekGlassIconButton(
                    if (app.isScanning) "arrow.triangle.2.circlepath" else "arrow.clockwise",
                    { app.startScan() }, size = 38.dp, iconSize = 15.dp, enabled = !app.isScanning
                )
            }
        }

        item(key = "hero") {
            Column(Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    KindIcon(device.kind.symbolName, 60.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(app.displayName(device), style = peekStyle(22f, FontWeight.ExtraBold), color = c.ink)
                        Text(deviceSubtitleLine(device), style = peekStyle(13.5f, FontWeight.Medium), color = c.inkTertiary)
                    }
                }
                FlowChips {
                    if (device.isSelf) Pill("You", color = c.accent, background = c.accentSoft, symbol = "iphone")
                    else if (device.isOnline) Pill("Online now", color = c.accent, background = c.accentSoft, symbol = "dot.radiowaves.left.and.right")
                    else Pill("Offline · not seen in the latest scan", color = c.inkSecondary, background = c.neutralSoft, symbol = "moon.zzz")
                    if (device.isGateway) Pill("Router", color = c.inkSecondary, background = c.neutralSoft, symbol = "wifi.router")
                    if (isNew && !device.isSelf) Pill("New to you", color = c.info, background = c.infoSoft, symbol = "sparkles")
                    if (trusted) Pill("Confirmed", color = c.accent, background = c.accentSoft, symbol = "checkmark.seal.fill")
                    else Pill("Not confirmed yet", color = c.warning, background = c.warningSoft, symbol = "questionmark.circle")
                    if (favorite) Pill("Favourite", color = c.favorite, background = c.favoriteSoft, symbol = "star.fill")
                }
            }
        }

        device.highestRiskPort?.let { risky ->
            item(key = "risk") {
                val tint = riskColor(c, risky.risk)
                val shape = RoundedCornerShape(20.dp)
                Row(
                    Modifier.fillMaxWidth().clip(shape).background(riskSoft(c, risky.risk)).border(1.dp, tint.copy(alpha = .35f), shape).padding(14.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top
                ) {
                    PeekIcon(if (risky.risk == RiskLevel.critical) "exclamationmark.octagon.fill" else "exclamationmark.triangle.fill", 19.dp, tint)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("${risky.service} is open on this device", style = peekStyle(14.5f, FontWeight.Bold), color = c.ink)
                        Text(PortCatalog.info(risky.port).note, style = peekStyle(12.5f), color = c.inkSecondary)
                        Text("Peek only notices that the port answers. It does not log in or test passwords.", style = peekStyle(11.5f, FontWeight.Medium), color = c.inkTertiary)
                    }
                }
            }
        }

        item(key = "actions") {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                PeekButton(
                    if (trusted) "Confirmed" else "Confirm device", { app.toggleTrust(device) }, modifier = Modifier.weight(1f),
                    compact = true, tint = if (trusted) c.accent else c.ink, icon = if (trusted) "checkmark.seal.fill" else "checkmark.seal"
                )
                PeekGlassIconButton(if (favorite) "star.fill" else "star", { app.toggleFavorite(device) }, tint = if (favorite) c.favorite else c.ink)
                PeekGlassIconButton("pencil", { renameText = annotation?.userLabel ?: ""; renameOpen = true }, tint = c.ink)
            }
        }

        item(key = "details") {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionTitle("Details")
                Column(Modifier.glassCard()) {
                    InfoRow("IP address", device.ip, mono = true)
                    ThinDivider()
                    InfoRow("MAC address", device.mac ?: "Not shared by this device", mono = device.mac != null, valueColor = if (device.mac == null) c.inkTertiary else c.ink)
                    device.vendor?.takeIf { it.isNotEmpty() }?.let { ThinDivider(); InfoRow("Maker", it) }
                    device.modelLine?.takeIf { it.isNotEmpty() }?.let { ThinDivider(); InfoRow("Model", it) }
                    device.hostname?.takeIf { it.isNotEmpty() }?.let { ThinDivider(); InfoRow("Hostname", it, mono = true) }
                    device.bonjourName?.takeIf { it.isNotEmpty() }?.let { ThinDivider(); InfoRow("Bonjour name", it) }
                    device.netbiosName?.takeIf { it.isNotEmpty() }?.let { ThinDivider(); InfoRow("NetBIOS name", it) }
                    device.netbiosWorkgroup?.takeIf { it.isNotEmpty() }?.let { ThinDivider(); InfoRow("Workgroup", it) }
                    device.webTitle?.takeIf { it.isNotEmpty() }?.let { ThinDivider(); InfoRow("Web page", it) }
                    device.webServer?.takeIf { it.isNotEmpty() }?.let { ThinDivider(); InfoRow("Web server", it) }
                    device.ssdpServer?.takeIf { it.isNotEmpty() }?.let { ThinDivider(); InfoRow("UPnP server", it) }
                    device.rttMs?.let { ThinDivider(); InfoRow("Response time", Formatters.milliseconds(it)) }
                    ThinDivider()
                    InfoRow("First seen", Formatters.dayAndTime(annotation?.firstSeen ?: device.firstSeen))
                    ThinDivider()
                    InfoRow("Last seen", Formatters.relativeTime(annotation?.lastSeen ?: device.lastSeen))
                    ThinDivider()
                    val times = annotation?.timesSeen ?: 1
                    InfoRow("Seen in scans", "$times time${if (times == 1) "" else "s"}")
                    ThinDivider()
                    InfoRow("Found via", discoveryLabel(device))
                }
            }
        }

        item(key = "ports") {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionTitle("Open ports", if (device.openPorts.isEmpty()) null else "${device.openPorts.size} found")
                if (device.openPorts.isEmpty()) {
                    Row(Modifier.glassCard(), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        PeekIcon("lock.shield.fill", 18.dp, c.accent)
                        Text("None of the common service ports Peek checks answered on this device.", style = peekStyle(13.5f, FontWeight.Medium), color = c.inkSecondary, modifier = Modifier.weight(1f))
                    }
                } else {
                    Column(Modifier.glassCard()) {
                        device.openPorts.sortedBy { it.port }.forEachIndexed { index, open ->
                            if (index > 0) ThinDivider()
                            PortRow(open)
                        }
                    }
                }
            }
        }

        if (device.services.isNotEmpty()) {
            item(key = "services") {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionTitle("Advertised services", "${device.services.size}")
                    Column(Modifier.glassCard()) {
                        device.services.forEachIndexed { index, service ->
                            if (index > 0) ThinDivider()
                            Column(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    KindIcon("dot.radiowaves.left.and.right", 30.dp)
                                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                                        Text(service.friendlyType, style = peekStyle(14f, FontWeight.SemiBold), color = c.ink)
                                        Text("${service.type}${service.port?.let { " · port $it" } ?: ""}", style = TextStyleMonoSmall, color = c.inkTertiary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    }
                                }
                                if (service.name.isNotEmpty() && service.name != app.displayName(device)) {
                                    Text("Announces itself as “${service.name}”", style = peekStyle(12.5f), color = c.inkSecondary)
                                }
                                val txt = service.txt.filter { it.value.isNotEmpty() && it.key.lowercase() != "txtvers" && it.value.length <= 90 }
                                if (txt.isNotEmpty()) {
                                    Column(Modifier.padding(top = 2.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                        for (key in txt.keys.sorted()) {
                                            Text("$key = ${txt[key]}", style = TextStyleMonoSmall, color = c.inkTertiary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        item(key = "notes") {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionTitle("Your notes")
                Column(Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(c.glassFillSoft).border(1.dp, c.glassStroke, RoundedCornerShape(12.dp))
                            .padding(horizontal = 10.dp, vertical = 8.dp)
                    ) {
                        BasicTextField(
                            value = notesDraft, onValueChange = { if (it.length <= 500) notesDraft = it },
                            textStyle = peekStyle(14f).copy(color = c.ink), cursorBrush = SolidColor(c.accent),
                            modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp),
                            decorationBox = { inner ->
                                Box {
                                    if (notesDraft.isEmpty()) Text("Where is it? Who uses it? Anything you want to remember.", style = peekStyle(14f), color = c.inkTertiary)
                                    inner()
                                }
                            }
                        )
                    }
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text("Stored only on this phone", style = peekStyle(11.5f, FontWeight.Medium), color = c.inkTertiary, modifier = Modifier.weight(1f))
                        if (notesChanged) {
                            PeekButton("Save note", { app.setNotes(device, notesDraft); app.showToast("Note saved") }, compact = true)
                        }
                    }
                }
            }
        }

        item(key = "forget") {
            PeekButton(
                "Forget this device", { showForgetConfirm = true }, modifier = Modifier.fillMaxWidth().padding(top = 2.dp),
                kind = PeekButtonKind.Glass, tint = c.danger, icon = "trash"
            )
        }

        item(key = "footnote") {
            Text(
                "Peek guesses the device type from its name, services and open ports. A MAC address only appears when Android lets Peek read it from its ARP table or when the device shares it through Bonjour; newer Android versions often hide it.",
                style = peekStyle(11.5f), color = c.inkTertiary, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp)
            )
        }
    }
}

private fun deviceSubtitleLine(device: LocalDevice): String {
    val parts = ArrayList<String>()
    if (device.isSelf) parts.add("You · this Android phone")
    if (!device.isSelf) parts.add(device.kind.title)
    device.makerLine?.let { parts.add(it) }
    device.modelLine?.let { if (it != device.makerLine) parts.add(it) }
    if (parts.isEmpty()) parts.add("Device on your Wi-Fi")
    return parts.joinToString(" · ")
}

@Composable
private fun RenameDialog(initial: String, onDismiss: () -> Unit, onSave: (String?) -> Unit) {
    val c = LocalPeekPalette.current
    var text by remember { mutableStateOf(initial) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Rename device", style = peekStyle(19f, FontWeight.Bold)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                val shape = RoundedCornerShape(12.dp)
                Box(Modifier.fillMaxWidth().clip(shape).background(c.glassFillSoft).border(1.dp, c.glassStroke, shape).padding(horizontal = 12.dp, vertical = 10.dp)) {
                    BasicTextField(
                        value = text, onValueChange = { if (it.length <= 40) text = it }, singleLine = true,
                        textStyle = peekStyle(15f, FontWeight.Medium).copy(color = c.ink), cursorBrush = SolidColor(c.accent),
                        modifier = Modifier.fillMaxWidth(),
                        decorationBox = { inner ->
                            Box {
                                if (text.isEmpty()) Text("Device name", style = peekStyle(15f, FontWeight.Medium), color = c.inkTertiary)
                                inner()
                            }
                        }
                    )
                }
                Text("A name only you see, for example \"Living room TV\". It never leaves this phone.", style = peekStyle(13f), color = c.inkSecondary)
            }
        },
        confirmButton = { TextButton(onClick = { onSave(text) }) { Text("Save", style = peekStyle(15f, FontWeight.Bold), color = c.accent) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel", style = peekStyle(15f, FontWeight.SemiBold)) } },
        containerColor = c.backgroundTop, titleContentColor = c.ink, textContentColor = c.inkSecondary
    )
}

@Composable
private fun PortRow(open: OpenPort) {
    val c = LocalPeekPalette.current
    Column(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                "${open.port}", style = TextStyleMono.copy(fontWeight = FontWeight.Bold, fontSize = sp(13.5), lineHeight = sp(18.0)), color = c.ink,
                modifier = Modifier.clip(RoundedCornerShape(7.dp)).background(c.ink.copy(alpha = .07f)).padding(horizontal = 7.dp, vertical = 3.dp)
            )
            Text(open.service, style = peekStyle(14.5f, FontWeight.SemiBold), color = c.ink, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            open.latencyMs?.let { Text(Formatters.latencyShort(it), style = peekStyle(11.5f, FontWeight.Medium), color = c.inkTertiary, maxLines = 1) }
            Pill(open.risk.title, color = riskColor(c, open.risk), background = riskSoft(c, open.risk))
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            PeekIcon(open.category.symbolName, 11.dp, c.inkTertiary)
            Text(open.category.title, style = peekStyle(12f, FontWeight.Medium), color = c.inkTertiary)
        }
        open.banner?.takeIf { it.isNotEmpty() }?.let { banner ->
            Text(
                banner, style = TextStyleMonoSmall, color = c.inkSecondary, maxLines = 3, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(8.dp)).background(c.ink.copy(alpha = .05f)).padding(horizontal = 8.dp, vertical = 5.dp)
            )
        }
        if (open.risk.rank >= RiskLevel.medium.rank) {
            Text(PortCatalog.info(open.port).note, style = peekStyle(12f), color = c.inkSecondary)
        }
    }
}
