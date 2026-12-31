package com.peekmyip.peek

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanRecord
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import java.util.Date

enum class BleScanState(val title: String, val detail: String) {
    Unknown("Checking Bluetooth", "Peek is waiting for the Bluetooth radio to report in."),
    Resetting("Bluetooth is resetting", "The system is restarting Bluetooth. This usually takes a moment."),
    Unsupported("Bluetooth is not available", "This device has no Bluetooth Low Energy radio Peek can use."),
    Unauthorized("Bluetooth access is off", "Allow Nearby devices for Peek in Settings so it can look for nearby devices."),
    PoweredOff("Bluetooth is off", "Turn Bluetooth on in Settings or Quick Settings to scan for nearby devices."),
    PoweredOn("Bluetooth is ready", "Peek is listening for Bluetooth Low Energy advertisements.")
}

data class BleManufacturerInfo(val companyId: Int, val companyName: String?, val payload: ByteArray)

fun bleManufacturer(data: ByteArray?): BleManufacturerInfo? {
    if (data == null || data.size < 2) return null
    val id = (data[0].toInt() and 0xFF) or ((data[1].toInt() and 0xFF) shl 8)
    return BleManufacturerInfo(id, BleSignal.companyName(data), data.copyOfRange(2, data.size))
}

/** Android BLE scanning. Runtime permissions and the radio state are handled explicitly. */
@SuppressLint("MissingPermission")
class BleScanner(private val context: Context) {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("peek_ble", Context.MODE_PRIVATE)
    private val manager = appContext.getSystemService(BluetoothManager::class.java)
    private val adapter: BluetoothAdapter? = manager?.adapter
    private val mainHandler = Handler(Looper.getMainLooper())

    var state by mutableStateOf(BleScanState.Unknown)
        private set
    var devices by mutableStateOf<List<BleDevice>>(emptyList())
        private set
    var isScanning by mutableStateOf(false)
        private set
    var firstSightings by mutableStateOf(0)
        private set

    private val records = HashMap<String, BleDevice>()
    private var favoritesSet: MutableSet<String> = (prefs.getStringSet("favorites", emptySet()) ?: emptySet()).toMutableSet()
    val favorites: Set<String> get() = favoritesSet.toSet()

    private var wantsScanning = false
    private var hasAutoStarted = false
    private var callbackRegistered = false
    private var pendingPublish = false
    private var lastScanError: String? = null

    private val publishRunnable = Runnable {
        pendingPublish = false
        devices = records.values.map { it.copyForUi() }
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == BluetoothAdapter.ACTION_STATE_CHANGED) refreshState()
        }
    }

    init {
        try {
            ContextCompat.registerReceiver(appContext, receiver, IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED), ContextCompat.RECEIVER_NOT_EXPORTED)
        } catch (_: Exception) {}
        refreshState()
    }

    companion object {
        val runtimePermissions: Array<String> = if (Build.VERSION.SDK_INT >= 31)
            arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        else arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)

        fun hasPermissions(context: Context): Boolean = runtimePermissions.all {
            ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED
        }
    }

    /** Called when the Bluetooth tab opens. It asks the UI to request permissions, then starts listening. */
    fun autoStartIfNeeded() {
        hasAutoStarted = true
        wantsScanning = true
        refreshState()
    }

    fun onPermissionsChanged() {
        refreshState()
    }

    fun refreshState() {
        val bt = adapter
        val next = when {
            bt == null -> BleScanState.Unsupported
            !hasPermissions(appContext) -> BleScanState.Unauthorized
            !bt.isEnabled -> BleScanState.PoweredOff
            else -> BleScanState.PoweredOn
        }
        state = next
        if (next == BleScanState.PoweredOn) {
            if (wantsScanning && !isScanning) beginScanner()
        } else if (isScanning) {
            stopScannerOnly()
        }
    }

    fun startScanning() {
        wantsScanning = true
        refreshState()
    }

    @SuppressLint("MissingPermission")
    private fun beginScanner() {
        if (state != BleScanState.PoweredOn || isScanning) return
        val scanner = adapter?.bluetoothLeScanner
        if (scanner == null) { state = BleScanState.Unsupported; return }
        try {
            val settings = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build()
            scanner.startScan(null, settings, scanCallback)
            isScanning = true
            callbackRegistered = true
            lastScanError = null
        } catch (_: SecurityException) {
            state = BleScanState.Unauthorized
            isScanning = false
        } catch (_: Exception) {
            state = BleScanState.Unsupported
            isScanning = false
        }
    }

    @SuppressLint("MissingPermission")
    private fun stopScannerOnly() {
        if (!isScanning) return
        try { adapter?.bluetoothLeScanner?.stopScan(scanCallback) } catch (_: Exception) {}
        isScanning = false
        callbackRegistered = false
    }

    fun stopScanning() {
        wantsScanning = false
        stopScannerOnly()
    }

    fun toggleScanning() {
        if (isScanning) stopScanning() else startScanning()
    }

    fun clearResults() {
        records.clear()
        devices = emptyList()
        firstSightings = 0
    }

    @Synchronized
    fun toggleFavorite(id: String) {
        val key = id.uppercase()
        if (favoritesSet.contains(key)) favoritesSet.remove(key) else favoritesSet.add(key)
        prefs.edit().putStringSet("favorites", favoritesSet.toSet()).apply()
        records[key]?.let { it.isFavorite = favoritesSet.contains(key) }
        publishNow()
    }

    fun isFavorite(id: String): Boolean = favoritesSet.contains(id.uppercase())

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            handle(result)
        }

        override fun onBatchScanResults(results: MutableList<ScanResult>) {
            results.forEach { handle(it) }
        }

        override fun onScanFailed(errorCode: Int) {
            mainHandler.post {
                lastScanError = "Android couldn't start the Bluetooth scan (code $errorCode)."
                isScanning = false
                callbackRegistered = false
            }
        }
    }

    private fun handle(result: ScanResult) {
        val rssi = result.rssi
        if (rssi >= 0 || rssi <= -120) return
        val address = try { result.device.address?.uppercase() } catch (_: SecurityException) { null } ?: return
        val record = result.scanRecord
        val now = Date()
        val localName = record?.deviceName?.takeIf { it.isNotEmpty() }
        val cachedName = try { result.device.name?.takeIf { it.isNotEmpty() } } catch (_: SecurityException) { null }

        synchronized(records) {
            val existing = records[address]
            val device = existing ?: BleDevice(
                id = address, name = localName ?: cachedName, rssi = rssi, smoothedRssi = rssi.toDouble(),
                firstSeen = now, lastSeen = now, sightings = 0, minRssi = rssi, maxRssi = rssi,
                isFavorite = favoritesSet.contains(address)
            )
            if (existing == null) firstSightings += 1
            if (localName != null) device.name = localName else if (device.name == null && cachedName != null) device.name = cachedName

            val previousSightings = device.sightings
            device.smoothedRssi = BleSignal.smoothed(device.smoothedRssi, rssi, previousSightings)
            device.rssi = rssi
            device.sightings = previousSightings + 1
            device.lastSeen = now
            device.minRssi = if (previousSightings == 0) rssi else minOf(device.minRssi, rssi)
            device.maxRssi = if (previousSightings == 0) rssi else maxOf(device.maxRssi, rssi)
            device.rssiHistory = (device.rssiHistory + rssi).takeLast(60)

            val tx = record?.txPowerLevel
            if (tx != null && tx != Int.MIN_VALUE && tx in -100..30) device.txPower = tx
            device.connectable = result.isConnectable

            if (record != null) {
                val uuids = record.serviceUuids?.mapNotNull { it.uuid?.toString() } ?: emptyList()
                if (uuids.isNotEmpty()) {
                    device.serviceUuids = (device.serviceUuids + uuids).map { BleSignal.canonicalUuid(it) }.distinct().sorted()
                }
                val manufacturer = record.manufacturerSpecificData
                if (manufacturer != null && manufacturer.size() > 0) {
                    val id = manufacturer.keyAt(0)
                    val payload = manufacturer.valueAt(0) ?: ByteArray(0)
                    device.manufacturerData = byteArrayOf((id and 0xFF).toByte(), ((id shr 8) and 0xFF).toByte()) + payload
                }
                val serviceData = record.serviceData
                if (serviceData != null) {
                    val merged = device.serviceData.toMutableMap()
                    for ((uuid, payload) in serviceData) {
                        val key = BleSignal.canonicalUuid(uuid.uuid.toString())
                        merged[key] = payload ?: ByteArray(0)
                    }
                    device.serviceData = merged
                }
            }
            device.kind = BleSignal.classify(device.name, device.serviceUuids)
            records[address] = existing ?: device
        }
        schedulePublish()
    }

    private fun schedulePublish() {
        if (pendingPublish) return
        pendingPublish = true
        mainHandler.postDelayed(publishRunnable, 450)
    }

    private fun publishNow() {
        mainHandler.removeCallbacks(publishRunnable)
        pendingPublish = false
        val snapshot = synchronized(records) { records.values.map { it.copyForUi() } }
        devices = snapshot
    }

    private fun BleDevice.copyForUi(): BleDevice = copy(
        serviceUuids = serviceUuids.toList(), manufacturerData = manufacturerData?.copyOf(),
        serviceData = serviceData.mapValues { it.value.copyOf() }, rssiHistory = rssiHistory.toList()
    )

    fun dispose() {
        stopScannerOnly()
        try { appContext.unregisterReceiver(receiver) } catch (_: Exception) {}
        mainHandler.removeCallbacksAndMessages(null)
    }
}
