package com.peekmyip.peek

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver

fun openAppSettings(context: Context) {
    try {
        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}")).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    } catch (_: Exception) {}
}

fun openNotificationSettings(context: Context) {
    try {
        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
            putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    } catch (_: Exception) { openAppSettings(context) }
}

@Composable
fun PeekApp() {
    val context = LocalContext.current
    val app = remember { AppModel(context) }
    val uiPrefs = remember { context.applicationContext.getSharedPreferences("peek_ui", Context.MODE_PRIVATE) }
    var darkOverride by remember { mutableStateOf(if (uiPrefs.contains("dark")) uiPrefs.getBoolean("dark", false) else null) }
    val isDark = darkOverride ?: isSystemInDarkTheme()
    val setDark: (Boolean) -> Unit = { value ->
        darkOverride = value
        uiPrefs.edit().putBoolean("dark", value).apply()
    }

    var tab by remember { mutableStateOf(PeekTab.Wifi) }
    var selectedDevice by remember { mutableStateOf<LocalDevice?>(null) }
    var selectedBleId by remember { mutableStateOf<String?>(null) }
    var selectedBleFallback by remember { mutableStateOf<BleDevice?>(null) }
    var showSettings by remember { mutableStateOf(false) }

    val view = LocalView.current
    SideEffect {
        val window = (view.context as? Activity)?.window ?: return@SideEffect
        val controller = WindowCompat.getInsetsController(window, view)
        controller.isAppearanceLightStatusBars = !isDark
        controller.isAppearanceLightNavigationBars = !isDark
    }

    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner, app) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> { app.refreshContext(); app.wifi.refresh(); app.ble.refreshState() }
                Lifecycle.Event.ON_STOP -> app.ble.stopScanning()
                else -> {}
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }
    DisposableEffect(app) { onDispose { app.dispose() } }

    val detailOpen = selectedDevice != null || selectedBleId != null
    BackHandler(enabled = showSettings || detailOpen) {
        when {
            showSettings -> showSettings = false
            selectedBleId != null -> { selectedBleId = null; selectedBleFallback = null }
            else -> selectedDevice = null
        }
    }

    val closeBleDetail = { selectedBleId = null; selectedBleFallback = null }

    PeekTheme(isDark) {
        val c = LocalPeekPalette.current
        Box(Modifier.fillMaxSize()) {
            PeekBackground()

            when (tab) {
                PeekTab.Wifi -> WiFiScreen(
                    app = app, isDark = isDark, onChangeTheme = setDark,
                    onOpenDevice = { selectedDevice = it }
                )
                PeekTab.Bluetooth -> BluetoothScreen(
                    app = app, isDark = isDark, onChangeTheme = setDark,
                    onOpenBle = { selectedBleId = it.id; selectedBleFallback = it }
                )
                PeekTab.Security -> SecurityScreen(
                    app = app, isDark = isDark, onChangeTheme = setDark,
                    onScanFromSecurity = { tab = PeekTab.Wifi; app.startScan() }
                )
            }

            if (selectedDevice != null) {
                Box(Modifier.fillMaxSize()) {
                    PeekBackground()
                    DeviceDetailScreen(
                        app = app, snapshot = selectedDevice!!, isDark = isDark,
                        onBack = { selectedDevice = null },
                        onOpenBle = { selectedBleId = it.id; selectedBleFallback = it; selectedDevice = null }
                    )
                }
            }
            if (selectedBleId != null && selectedBleFallback != null) {
                Box(Modifier.fillMaxSize()) {
                    PeekBackground()
                    BleDetailScreen(app = app, deviceId = selectedBleId!!, fallback = selectedBleFallback!!, onClose = closeBleDetail)
                }
            }

            if (!detailOpen) {
                Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().navigationBarsPadding().padding(horizontal = 20.dp, vertical = 6.dp)) {
                    PeekTabBar(selected = tab, onSelect = { tab = it }, onSettings = { showSettings = true })
                }
            }

            androidx.compose.animation.AnimatedVisibility(
                visible = app.toast != null && !showSettings,
                enter = slideInVertically { it / 2 } + fadeIn(),
                exit = slideOutVertically { it / 2 } + fadeOut(),
                modifier = Modifier.align(Alignment.BottomCenter).fillMaxWidth().navigationBarsPadding()
                    .padding(bottom = if (detailOpen) 28.dp else 84.dp, start = 24.dp, end = 24.dp)
            ) {
                Box(contentAlignment = Alignment.Center) { PeekToast(app.toast ?: "") }
            }

            AnimatedVisibility(
                visible = showSettings,
                enter = fadeIn(tween(160)),
                exit = fadeOut(tween(140)),
                modifier = Modifier.fillMaxSize()
            ) {
                Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = if (isDark) .55f else .35f)).clickable(remember { MutableInteractionSource() }, null) { showSettings = false }) {
                    Column(
                        Modifier.align(Alignment.BottomCenter).fillMaxWidth().fillMaxHeight(0.94f)
                            .clip(RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)).background(c.backgroundBottom)
                            .clickable(remember { MutableInteractionSource() }, null) {}
                    ) {
                        Box(Modifier.fillMaxSize()) {
                            PeekBackground()
                            SettingsScreen(
                                app = app, isDark = isDark, onChangeTheme = setDark,
                                onDone = { showSettings = false },
                                onResetEverything = {
                                    app.resetKnownDevices()
                                    app.speed.resetHistory()
                                    showSettings = false
                                }
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun PeekTabBar(selected: PeekTab, onSelect: (PeekTab) -> Unit, onSettings: () -> Unit) {
    val c = LocalPeekPalette.current
    val shape = CircleShape
    // iOS gets its frosted bar from .ultraThinMaterial. Android has no cheap backdrop blur here,
    // so use a more opaque capsule in the same palette to keep labels legible over scrolling rows.
    val barFill = if (c.dark) Color(0xFF181E1B) else Color(0xFFF6F8F6)
    Row(
        Modifier.fillMaxWidth().height(66.dp).shadow(18.dp, shape, clip = false, ambientColor = Color.Black.copy(alpha = .22f), spotColor = Color.Black.copy(alpha = .22f))
            .clip(shape).background(barFill).border(1.dp, c.glassStroke, shape).padding(6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        for (item in PeekTab.entries) {
            val isSelected = item == selected
            val fg = if (isSelected) c.buttonInk else c.inkSecondary
            Column(
                Modifier.weight(1f).height(54.dp).clip(CircleShape).background(if (isSelected) c.buttonFill else Color.Transparent)
                    .clickable { onSelect(item) },
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center
            ) {
                PeekIcon(
                    if (item == PeekTab.Bluetooth) "dot.radiowaves.left.and.right" else if (item == PeekTab.Wifi) "wifi" else "checkmark.shield",
                    19.dp, fg
                )
                Spacer(Modifier.height(4.dp))
                Text(item.title, style = peekStyle(10.5f, if (isSelected) FontWeight.Bold else FontWeight.Medium), color = fg, maxLines = 1, overflow = TextOverflow.Clip)
            }
        }
        Box(Modifier.width(1.dp).height(28.dp).background(c.hairline))
        Box(Modifier.width(46.dp).height(54.dp).clickable { onSettings() }, contentAlignment = Alignment.Center) {
            Box(Modifier.size(40.dp).clip(CircleShape).background(c.glassFillSoft), contentAlignment = Alignment.Center) { PeekIcon("gearshape.fill", 19.dp, c.ink) }
        }
    }
}
