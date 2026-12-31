package com.peekmyip.peek

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.Date

/** App-wide state: latest scan, derived counts, the local device store and user actions. */
class AppModel(context: Context) {
    val appContext: Context = context.applicationContext
    val store = DeviceStore(appContext)
    val alerts = AlertsManager(appContext)
    val ble = BleScanner(appContext)
    val wifi = WiFiInfoProvider(appContext)
    val speed = SpeedTester(appContext)
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    var devices by mutableStateOf<List<LocalDevice>>(emptyList())
        private set
    var scannedAt by mutableStateOf<Date?>(null)
        private set
    var isScanning by mutableStateOf(false)
        private set
    var progress by mutableStateOf<ScanProgress?>(null)
        private set
    var network by mutableStateOf(AndroidNetworkInfo.context(appContext))
        private set
    var respondedHostCount by mutableStateOf(0)
        private set
    var newDeviceKeys by mutableStateOf<Set<String>>(emptySet())
        private set
    var lastScanMessage by mutableStateOf<String?>(null)
        private set
    var toast by mutableStateOf<String?>(null)

    private var scanJob: Job? = null
    private var scanGeneration = 0
    private var toastJob: Job? = null

    val securityReport: SecurityReport get() = SecurityAudit.evaluate(devices, store.annotations, scannedAt)
    val onlineCount: Int get() = devices.size
    val trustedCount: Int get() = devices.count { store.annotation(it.identityKey)?.isTrusted == true }
    val newCount: Int get() = devices.count { it.identityKey in newDeviceKeys }
    val unknownCount: Int get() = devices.count { !it.hasFriendlyName }
    val progressFraction: Double get() = progress?.fraction ?: 0.0

    fun annotation(device: LocalDevice): DeviceAnnotation? = store.annotation(device.identityKey)

    fun displayName(device: LocalDevice): String {
        val label = store.annotation(device.identityKey)?.userLabel
        return if (!label.isNullOrEmpty()) label else device.resolvedName
    }

    fun isOnCurrentNetwork(device: LocalDevice): Boolean {
        if (!device.isOnline) return false
        val subnet = AndroidNetworkInfo.scanSubnet(network) ?: return true
        val address = IPv4Address.parse(device.ip) ?: return true
        return subnet.contains(address) || device.ip == network.localIP || device.ip == network.gateway
    }

    /** Saved devices on this Wi-Fi that did not answer the latest scan. Never counted in the main list. */
    val offlineDevices: List<LocalDevice>
        get() {
            if (scannedAt == null) return emptyList()
            val onlineKeys = devices.map { it.identityKey }.toSet()
            val onlineIPs = devices.map { it.ip }.toSet()
            val onlineMACs = devices.mapNotNull { it.mac?.uppercase() }.toSet()
            val currentKey = network.networkKey
            val subnet = AndroidNetworkInfo.scanSubnet(network)
            return store.knownDevices.mapNotNull { annotation ->
                if (annotation.key.isEmpty() || annotation.ip.isEmpty()) return@mapNotNull null
                if (annotation.lastNetwork != null) {
                    if (currentKey == null || annotation.lastNetwork != currentKey) return@mapNotNull null
                } else {
                    val address = IPv4Address.parse(annotation.ip) ?: return@mapNotNull null
                    if (subnet == null || !subnet.contains(address)) return@mapNotNull null
                }
                if (annotation.key in onlineKeys) return@mapNotNull null
                if (annotation.ip in onlineIPs) return@mapNotNull null
                if (annotation.mac?.uppercase()?.let { it in onlineMACs } == true) return@mapNotNull null
                knownDevice(annotation)
            }.sortedWith(compareByDescending<LocalDevice> { it.lastSeen }.thenBy { IPv4Address.parse(it.ip)?.raw ?: 0L })
        }

    fun startScan() {
        if (isScanning) return
        scanGeneration += 1
        val generation = scanGeneration
        isScanning = true
        newDeviceKeys = emptySet()
        lastScanMessage = null
        progress = ScanProgress(0.01, "Starting scan")
        scanJob = scope.launch {
            try {
                runScan(generation)
            } catch (_: CancellationException) {
                if (generation == scanGeneration) {
                    isScanning = false
                    progress = null
                }
            } catch (e: Exception) {
                if (generation == scanGeneration) {
                    isScanning = false
                    progress = null
                    lastScanMessage = "The scan couldn't finish. Check Wi-Fi and try again."
                }
            }
        }
    }

    fun cancelScan() {
        scanGeneration += 1
        scanJob?.cancel()
        scanJob = null
        isScanning = false
        progress = null
    }

    private suspend fun runScan(generation: Int) {
        val configuration = ScanConfiguration(selfName = AndroidNetworkInfo.selfDeviceName(appContext))
        val summary = withContext(Dispatchers.IO) {
            ScanCoordinator.scan(appContext, configuration) { update ->
                scope.launch(Dispatchers.Main.immediate) {
                    if (isScanning && generation == scanGeneration) progress = update
                }
            }
        }
        if (generation != scanGeneration || !isScanning) return
        network = summary.network
        respondedHostCount = summary.probedHostCount
        devices = summary.devices
        scannedAt = Date()
        val merge = store.apply(summary.devices, summary.network.networkKey)
        newDeviceKeys = merge.newDevices.map { it.identityKey }.toSet()
        if (merge.newDevices.isNotEmpty()) {
            val names = merge.newDevices.take(2).map { displayName(it) }
            alerts.notifyNewDevices(merge.newDevices.map { displayName(it) })
            showToast("${merge.newDevices.size} new device${if (merge.newDevices.size == 1) "" else "s"}: ${names.joinToString(", ")}")
        }
        lastScanMessage = when {
            summary.errorMessage != null -> summary.errorMessage
            summary.devices.isEmpty() && summary.probedHostCount == 0 ->
                "Nothing answered on this network. Make sure Nearby Wi-Fi devices and Location are allowed for Peek in Settings, and that you're on Wi-Fi rather than a guest or isolated network."
            summary.devices.isEmpty() -> "No devices found on this network."
            else -> null
        }
        isScanning = false
        progress = null
    }

    fun rename(device: LocalDevice, name: String?) {
        store.rename(device.identityKey, name)
        showToast(if (name.isNullOrBlank()) "Name reset" else "Device renamed")
    }

    fun toggleTrust(device: LocalDevice) {
        val current = store.annotation(device.identityKey)?.isTrusted ?: false
        store.setTrusted(device.identityKey, !current)
        showToast(if (current) "${displayName(device)} is no longer confirmed" else "Marked ${displayName(device)} as known")
    }

    fun toggleFavorite(device: LocalDevice) {
        val current = store.annotation(device.identityKey)?.isFavorite ?: false
        store.setFavorite(device.identityKey, !current)
    }

    fun setNotes(device: LocalDevice, notes: String) = store.setNotes(device.identityKey, notes)

    fun forget(device: LocalDevice) {
        store.forget(device.identityKey)
        newDeviceKeys = newDeviceKeys - device.identityKey
        showToast("Removed ${displayName(device)} from known devices")
    }

    fun resetKnownDevices() {
        store.resetAll()
        newDeviceKeys = emptySet()
        devices = emptyList()
        scannedAt = null
        lastScanMessage = null
        showToast("Known devices cleared. The next scan starts a fresh baseline.")
    }

    fun showToast(message: String) {
        toast = message
        toastJob?.cancel()
        toastJob = scope.launch {
            delay(2600)
            toast = null
        }
    }

    fun refreshContext() {
        network = AndroidNetworkInfo.context(appContext)
    }

    fun dispose() {
        scope.cancel()
        speed.dispose()
        ble.dispose()
    }
}

enum class PeekTab(val title: String) { Wifi("Wi-Fi"), Bluetooth("Bluetooth"), Security("Security") }
