package com.peekmyip.peek

import android.Manifest
import android.content.Context
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

private fun appVersionLabel(context: Context): String {
    return try {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()
        "${info.versionName ?: "1.0"} ($code)"
    } catch (_: Exception) { "1.3 (10)" }
}

@Composable
fun SettingsScreen(app: AppModel, isDark: Boolean, onChangeTheme: (Boolean) -> Unit, onDone: () -> Unit, onResetEverything: () -> Unit) {
    val c = LocalPeekPalette.current
    val context = LocalContext.current
    val store = app.store
    var alertsOn by remember { mutableStateOf(app.alerts.enabled && app.alerts.permissionGranted() && app.alerts.notificationsAllowed()) }
    var alertsBusy by remember { mutableStateOf(false) }
    var alertsMessage by remember { mutableStateOf<String?>(null) }
    var showResetConfirm by remember { mutableStateOf(false) }

    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        alertsBusy = false
        if (granted) {
            app.alerts.setAlertsEnabled(true)
            alertsOn = true
            alertsMessage = null
        } else {
            alertsOn = false
            alertsMessage = "Peek needs notification permission to alert you about new devices. Android may hide the prompt after a refusal; you can turn notifications on for Peek in system settings."
        }
    }

    fun changeAlerts(enabled: Boolean) {
        alertsMessage = null
        if (!enabled) {
            app.alerts.setAlertsEnabled(false)
            alertsOn = false
            return
        }
        if (Build.VERSION.SDK_INT >= 33 && !app.alerts.permissionGranted()) {
            alertsBusy = true
            permissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            return
        }
        if (!app.alerts.notificationsAllowed()) {
            alertsOn = false
            app.alerts.setAlertsEnabled(false)
            alertsMessage = "Android has notifications switched off for Peek. Turn them on for Peek in system settings, then try again."
            return
        }
        app.alerts.setAlertsEnabled(true)
        alertsOn = true
    }

    val permissionLine = when {
        alertsOn -> "Notifications are allowed"
        alertsMessage != null -> "Notifications are turned off for Peek in Android settings"
        !app.alerts.permissionGranted() -> "Off. Peek asks for permission when you turn alerts on."
        else -> "Off"
    }
    val notificationsBlocked = !alertsOn && !app.alerts.notificationsAllowed()

    if (showResetConfirm) {
        AlertDialog(
            onDismissRequest = { showResetConfirm = false },
            title = { Text("Clear known devices?", style = peekStyle(19f, FontWeight.Bold)) },
            text = {
                Text(
                    "This forgets every label, note, favourite and confirmation, empties the current device list and deletes all saved speed tests. Your next scan becomes a fresh baseline, so nothing counts as new on that first scan.",
                    style = peekStyle(14f)
                )
            },
            confirmButton = {
                TextButton(onClick = { showResetConfirm = false; onResetEverything() }) {
                    Text("Clear everything", color = c.danger, style = peekStyle(15f, FontWeight.Bold))
                }
            },
            dismissButton = { TextButton(onClick = { showResetConfirm = false }) { Text("Cancel", style = peekStyle(15f, FontWeight.SemiBold)) } },
            containerColor = c.backgroundTop, titleContentColor = c.ink, textContentColor = c.inkSecondary
        )
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize().statusBarsPadding(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 40.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "header") {
            Row(Modifier.fillMaxWidth().padding(bottom = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                PeekEyeMark(36.dp, c.ink)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                    Text("Settings", style = peekStyle(21f, FontWeight.Bold), color = c.ink)
                    Text("Version ${appVersionLabel(context)} · made for Android", style = peekStyle(11.5f, FontWeight.Medium), color = c.inkTertiary)
                }
                PeekButton("Done", onDone, compact = true)
            }
        }

        item(key = "appearance") {
            SettingsSection("Appearance") {
                Row(
                    Modifier.fillMaxWidth().clip(CircleShape).background(c.glassFillSoft).border(1.dp, c.glassStroke, CircleShape).padding(5.dp),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    for ((dark, title, symbol) in listOf(Triple(false, "White", "sun.max.fill"), Triple(true, "Dark", "moon.fill"))) {
                        val selected = dark == isDark
                        Row(
                            Modifier.weight(1f).height(42.dp).clip(CircleShape).background(if (selected) c.buttonFill else Color.Transparent)
                                .clickable { onChangeTheme(dark) },
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center
                        ) {
                            PeekIcon(symbol, 14.dp, if (selected) c.buttonInk else c.inkSecondary)
                            Spacer(Modifier.width(7.dp))
                            Text(title, style = peekStyle(14f, FontWeight.SemiBold), color = if (selected) c.buttonInk else c.inkSecondary)
                        }
                    }
                }
                Text(
                    "White keeps the soft sage-grey look with black pill buttons. Dark swaps the backdrop to deep charcoal and flips the buttons and icon tiles to paper-white. Peek remembers your choice.",
                    style = peekStyle(12.5f), color = c.inkSecondary
                )
            }
        }

        item(key = "alerts") {
            SettingsSection("Alerts") {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text("New device alerts", style = peekStyle(15f, FontWeight.SemiBold), color = c.ink)
                        Text("A notification when a scan finds a device Peek hasn't seen before.", style = peekStyle(12.5f), color = c.inkTertiary)
                    }
                    Switch(
                        checked = alertsOn, onCheckedChange = { changeAlerts(it) }, enabled = !alertsBusy,
                        colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = c.accent, uncheckedThumbColor = c.inkTertiary, uncheckedTrackColor = c.neutralSoft)
                    )
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    PeekIcon(if (alertsOn) "bell.badge.fill" else "bell.slash", 12.dp, if (alertsOn) c.accent else c.inkTertiary)
                    Text(permissionLine, style = peekStyle(12f, FontWeight.Medium), color = if (alertsOn) c.accent else c.inkTertiary)
                }
                alertsMessage?.let { message -> Text(message, style = peekStyle(12f, FontWeight.Medium), color = c.warning) }
                if (notificationsBlocked) {
                    PeekButton("Open Android notification settings", { openNotificationSettings(context) }, kind = PeekButtonKind.Glass, compact = true, tint = c.ink, icon = "gearshape")
                }
                Text(
                    "Alerts appear when a finished Wi-Fi scan spots a newcomer. Android pauses scans when Peek is in the background, so Peek can't watch your Wi-Fi while the app is closed.",
                    style = peekStyle(11.5f), color = c.inkTertiary
                )
            }
        }

        item(key = "known") {
            SettingsSection("Known devices") {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    StatTile("${store.knownCount}", "Remembered", modifier = Modifier.weight(1f))
                    StatTile("${store.trustedCount}", "Confirmed", tint = c.accent, modifier = Modifier.weight(1f))
                    StatTile("${store.favoriteCount}", "Favourites", tint = c.warning, modifier = Modifier.weight(1f))
                }
                Text(
                    if (store.hasBaseline) "Your first scan set the baseline. From then on, any gadget Peek hasn't met before is marked New and can raise an alert."
                    else "No baseline yet. The first scan with at least one device becomes the baseline and raises no alerts.",
                    style = peekStyle(12.5f), color = c.inkSecondary
                )
                PeekButton(
                    "Clear known devices & reset", { showResetConfirm = true }, kind = PeekButtonKind.Glass, compact = true, tint = c.danger, icon = "trash",
                    enabled = store.knownCount > 0 || store.hasBaseline || app.speed.history.isNotEmpty(),
                    modifier = Modifier.fillMaxWidth()
                )
                Text(
                    "Labels, notes, favourites, confirmations and speed-test results are saved only on this phone. Resetting removes all of them; uninstalling the app removes them too.",
                    style = peekStyle(11.5f), color = c.inkTertiary
                )
            }
        }

        item(key = "about") {
            SettingsSection("About Peek") {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    PeekMarkTile(62.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text("Peek", style = peekStyle(22f, FontWeight.ExtraBold), color = c.ink)
                        Text("See who's on your Wi-Fi and what's broadcasting around you.", style = peekStyle(13f, FontWeight.Medium), color = c.inkSecondary)
                    }
                }
                Text(
                    "Peek is a local network scanner and Bluetooth Low Energy scanner in one. It finds devices, reads the names and services they share, checks common open ports for risky services and shows how crowded the air around you is. Its palette, glass-card look and the eye mark in the header come from peekmyip.com, the owner's own site; the app icon is the owner's radar artwork.",
                    style = peekStyle(13f), color = c.inkSecondary
                )
                FlowChips {
                    Pill("No account", color = c.accent, background = c.accentSoft, symbol = "person.crop.circle.badge.checkmark")
                    Pill("No ads or tracking", color = c.accent, background = c.accentSoft, symbol = "hand.raised.fill")
                }
                Text(
                    "Results are heuristic. Peek doesn't crack passwords, change settings or touch other devices beyond short, standard network requests.",
                    style = peekStyle(11.5f), color = c.inkTertiary
                )
            }
        }

        item(key = "limits") {
            SettingsSection("What Android lets Peek see") {
                LimitRow("wifi", "Current Wi-Fi only", "Android hides nearby networks from apps. Peek can show the SSID, BSSID and signal of the network this phone is joined to. On Android 13 and newer that needs Location and Nearby Wi-Fi devices permission, and some releases still hide the name or router address.")
                LimitRow("number", "MAC addresses are often hidden", "Peek reads the phone's ARP table when Android allows it, and also uses a MAC address a device shares through Bonjour. On Android 10 and newer many gadgets show a random address instead, and some never appear in the table.")
                LimitRow("antenna.radiowaves.left.and.right", "Bluetooth Low Energy only", "Android exposes BLE advertisers while the app is open and Nearby devices permission is granted. Classic Bluetooth, pairing details and background scanning aren't available.")
                LimitRow("lock.shield", "Only common ports", "Peek checks a curated list of well-known TCP ports and a few UDP discovery protocols. Other ports stay invisible unless you know to look for them.")
                LimitRow("eye.slash", "Silent devices stay hidden", "Gadgets with client isolation, a firewall or a sleep mode won't answer, and guest or public Wi-Fi often blocks device-to-device traffic. Android can also block the ICMP ping Peek uses for quiet phones, so TCP and local discovery protocols do most of the work.")
            }
        }

        item(key = "sources") {
            SettingsSection("Data sources & credits") {
                CreditRow("Inter typeface by Rasmus Andersson, SIL Open Font License.")
                CreditRow("Bluetooth SIG company identifiers and service UUIDs (Assigned Numbers).")
                CreditRow("IEEE MA-L (OUI) public registry for the maker lookup.")
                CreditRow("Speed test: Cloudflare speed endpoints (speed.cloudflare.com).")
                CreditRow("Public IP address: ipify.org.")
                CreditRow("Discovery uses open protocols: ICMP ping where Android allows it, Bonjour/mDNS, SSDP/UPnP, NetBIOS, read-only SNMP and reverse DNS.")
            }
        }
    }
}

@Composable
private fun SettingsSection(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle(title)
        Column(Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(10.dp)) { content() }
    }
}

@Composable
private fun LimitRow(symbol: String, title: String, detail: String) {
    val c = LocalPeekPalette.current
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(11.dp)) {
        KindIcon(symbol, 32.dp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = peekStyle(14f, FontWeight.SemiBold), color = c.ink)
            Text(detail, style = peekStyle(12.5f), color = c.inkSecondary)
        }
    }
}

@Composable
private fun CreditRow(text: String) {
    val c = LocalPeekPalette.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.padding(top = 6.dp).size(5.dp).clip(CircleShape).background(c.accent))
        Text(text, style = peekStyle(12.5f), color = c.inkSecondary, modifier = Modifier.weight(1f))
    }
}
