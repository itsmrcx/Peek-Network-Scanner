package com.peekmyip.peek

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.util.Locale

private fun connectableLabel(value: Boolean?): String = when (value) {
    true -> "Yes, it accepts connections"
    false -> "No, it only broadcasts"
    null -> "Not advertised"
}

@Composable
fun BleDetailScreen(app: AppModel, deviceId: String, fallback: BleDevice, onClose: () -> Unit) {
    val c = LocalPeekPalette.current
    val scanner = app.ble
    val device = scanner.devices.firstOrNull { it.id == deviceId } ?: fallback
    val isFavorite = scanner.isFavorite(deviceId) || device.isFavorite
    val bars = device.signalBars
    val tint = signalColor(c, bars)
    val fraction = ((device.smoothedRssi + 100.0) / 70.0).coerceIn(0.0, 1.0).toFloat()
    val manufacturer = remember(device.manufacturerData) { bleManufacturer(device.manufacturerData) }

    LazyColumn(
        modifier = Modifier.fillMaxSize().statusBarsPadding(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 40.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "top") {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("Bluetooth device", style = peekStyle(17f, FontWeight.Bold), color = c.ink, modifier = Modifier.weight(1f))
                PeekGlassIconButton(if (isFavorite) "star.fill" else "star", { scanner.toggleFavorite(deviceId) }, tint = if (isFavorite) c.favorite else c.ink, size = 38.dp)
                Box(Modifier.size(8.dp))
                PeekGlassIconButton("xmark", onClose, tint = c.ink, size = 38.dp)
            }
        }

        item(key = "hero") {
            Row(Modifier.glassCard(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                KindIcon(device.kind.symbolName, 58.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(device.displayName, style = peekStyle(21f, FontWeight.ExtraBold), color = c.ink)
                    val company = device.companyName
                    Text(
                        if (!company.isNullOrEmpty()) "${device.kind.title} · $company" else device.kind.title,
                        style = peekStyle(13.5f, FontWeight.Medium), color = c.inkTertiary
                    )
                }
            }
        }

        item(key = "signal") {
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                SectionTitle("Signal", "live while scanning")
                Column(Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                        CircularGauge(fraction, tint, lineWidth = 10.dp, modifier = Modifier.size(104.dp)) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text("${Math.round(device.smoothedRssi)}", style = peekStyle(28f, FontWeight.ExtraBold), color = c.ink)
                                Text("dBm", style = peekStyle(11f, FontWeight.SemiBold), color = c.inkTertiary)
                            }
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                SignalBars(bars, tint, 16.dp)
                                Text(device.signalQuality, style = peekStyle(15f, FontWeight.Bold), color = tint)
                            }
                            Text(device.proximity, style = peekStyle(17f, FontWeight.Bold), color = c.ink)
                            Text("${BleSignal.distanceLabel(device.estimatedDistanceMeters)} away, roughly", style = peekStyle(12.5f, FontWeight.Medium), color = c.inkSecondary)
                        }
                    }
                    Column {
                        InfoRow("Latest RSSI", BleSignal.formattedRssi(device.rssi)); ThinDivider()
                        InfoRow("Strongest", BleSignal.formattedRssi(device.maxRssi), valueColor = c.accent); ThinDivider()
                        InfoRow("Weakest", BleSignal.formattedRssi(device.minRssi)); ThinDivider()
                        InfoRow("TX power", device.txPower?.let { "$it dBm at 1 m" } ?: "Not advertised (assuming -59 dBm)"); ThinDivider()
                        InfoRow("Connectable", connectableLabel(device.connectable)); ThinDivider()
                        InfoRow("Adverts heard", "${device.sightings}"); ThinDivider()
                        InfoRow("First seen", Formatters.relativeTime(device.firstSeen)); ThinDivider()
                        InfoRow("Last seen", Formatters.relativeTime(device.lastSeen))
                    }
                }
            }
        }

        if (device.rssiHistory.size >= 2) {
            item(key = "history") {
                val values = device.rssiHistory.map { it.toFloat() }
                val low = maxOf(-100f, minOf((values.minOrNull() ?: -90f) - 2f, -50f))
                val high = minOf(-20f, maxOf((values.maxOrNull() ?: -35f) + 2f, -40f))
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionTitle("Signal history", "last ${device.rssiHistory.size} adverts")
                    Box(Modifier.glassCard()) { SignalChart(values, low, high, 110.dp) }
                }
            }
        }

        item(key = "services") {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionTitle("Advertised services", if (device.serviceUuids.isEmpty()) "None" else "${device.serviceUuids.size}")
                if (device.serviceUuids.isEmpty()) {
                    Text(
                        "This device doesn't list any service UUIDs in its advertisement.",
                        style = peekStyle(13.5f, FontWeight.Medium), color = c.inkSecondary, modifier = Modifier.glassCard()
                    )
                } else {
                    Column(Modifier.glassCard()) {
                        device.serviceUuids.forEachIndexed { index, uuid ->
                            if (index > 0) ThinDivider()
                            Row(
                                Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                KindIcon(if (BleSignal.serviceName(uuid) != null) "checkmark.seal.fill" else "puzzlepiece.extension", 32.dp)
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(BleSignal.serviceDisplayName(uuid), style = peekStyle(14f, FontWeight.SemiBold), color = c.ink)
                                    Text(BleSignal.canonicalUuid(uuid), style = TextStyleMonoSmall, color = c.inkTertiary)
                                }
                            }
                        }
                    }
                }
            }
        }

        item(key = "manufacturer") {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionTitle("Manufacturer data")
                Column(Modifier.glassCard()) {
                    if (manufacturer != null) {
                        InfoRow("Company", manufacturer.companyName ?: "Unknown company", valueColor = if (manufacturer.companyName == null) c.inkTertiary else c.ink)
                        ThinDivider()
                        InfoRow("Company ID", String.format(Locale.US, "0x%04X (%d)", manufacturer.companyId, manufacturer.companyId), mono = true)
                        ThinDivider()
                        InfoRow("Payload", if (manufacturer.payload.isEmpty()) "No extra bytes" else BleSignal.hexString(manufacturer.payload), mono = true, valueColor = if (manufacturer.payload.isEmpty()) c.inkTertiary else c.ink)
                    } else {
                        InfoRow("Advertisement", "No manufacturer data in this broadcast", valueColor = c.inkTertiary)
                    }
                    for (key in device.serviceData.keys.sorted()) {
                        ThinDivider()
                        InfoRow(BleSignal.serviceDisplayName(key), BleSignal.hexString(device.serviceData[key] ?: ByteArray(0)), mono = true)
                    }
                }
            }
        }

        item(key = "identity") {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionTitle("Identifier")
                Column(Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(device.id, style = TextStyleMono.copy(fontWeight = FontWeight.SemiBold, fontSize = 14.sp, lineHeight = 19.sp), color = c.ink)
                    Text(
                        "Android shares the Bluetooth address of nearby gadgets with apps that have the Nearby devices permission. On Android 12 and newer this is usually a random address that a gadget rotates from time to time, so the same device can appear under a new identifier later.",
                        style = peekStyle(12f), color = c.inkSecondary
                    )
                }
            }
        }

        item(key = "footnote") {
            Text(
                "Distance is a rough guess from signal strength and advertised transmit power. Walls, bodies and furniture all change it.",
                style = peekStyle(11.5f), color = c.inkTertiary, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp)
            )
        }
    }
}
