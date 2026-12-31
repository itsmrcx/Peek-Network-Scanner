import Foundation
import Combine
import CoreBluetooth

/// Scans for Bluetooth Low Energy advertisers using CoreBluetooth.
///
/// iOS only gives apps BLE advertisements (no Classic Bluetooth), only while the app is in the
/// foreground, and hides hardware MAC addresses behind per-app random identifiers.
final class BLEScanner: NSObject, ObservableObject {
    @Published private(set) var state: BLEScanState = .unknown
    @Published private(set) var devices: [BLEDevice] = []
    @Published private(set) var isScanning = false
    /// Incremented every time a new advertiser is seen for the first time in this session.
    @Published private(set) var firstSightings = 0

    /// Created only when the Bluetooth screen is first opened. Making a CBCentralManager during
    /// app launch triggers the Bluetooth permission alert before the UI exists (cold-start black
    /// screen, prompts only showing after a relaunch).
    private var central: CBCentralManager?
    private var records: [UUID: BLEDevice] = [:]
    private var pendingPublish = false
    private var wantsScanning = false
    private var hasAutoStarted = false
    private let defaults = UserDefaults.standard
    private let favoritesKey = "peek.ble.favorites"
    private let historyLimit = 60

    override init() {
        super.init()
    }

    private func ensureCentral() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    var favorites: Set<String> {
        Set(defaults.stringArray(forKey: favoritesKey) ?? [])
    }

    /// Called when the Bluetooth tab first appears. Starts listening unless the user stopped it before.
    func autoStartIfNeeded() {
        guard !hasAutoStarted else { return }
        hasAutoStarted = true
        wantsScanning = true
        ensureCentral()
        if state == .poweredOn {
            startScanning()
        }
    }

    func startScanning() {
        wantsScanning = true
        ensureCentral()
        guard central?.state == .poweredOn else { return }
        guard !isScanning else { return }
        // nil services = every advertiser. Duplicates are allowed so RSSI stays live.
        central?.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        isScanning = true
    }

    func stopScanning() {
        wantsScanning = false
        guard isScanning else { return }
        central?.stopScan()
        isScanning = false
    }

    func toggleScanning() {
        if isScanning { stopScanning() } else { startScanning() }
    }

    func clearResults() {
        records.removeAll()
        devices = []
        firstSightings = 0
        objectWillChange.send()
    }

    func toggleFavorite(_ id: UUID) {
        guard var device = records[id] else { return }
        var set = favorites
        let key = id.uuidString
        if set.contains(key) {
            set.remove(key)
            device.isFavorite = false
        } else {
            set.insert(key)
            device.isFavorite = true
        }
        defaults.set(Array(set), forKey: favoritesKey)
        records[id] = device
        publishNow()
    }

    // MARK: Private

    private func handle(_ peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let rssi = RSSI.intValue
        // 127 is CoreBluetooth's "RSSI not available" placeholder.
        guard rssi != 127, rssi < 0, rssi > -120 else { return }
        let now = Date()
        let id = peripheral.identifier

        var device = records[id] ?? BLEDevice(
            id: id,
            name: nil,
            rssi: rssi,
            smoothedRSSI: Double(rssi),
            txPower: nil,
            connectable: nil,
            firstSeen: now,
            lastSeen: now,
            sightings: 0,
            minRSSI: rssi,
            maxRSSI: rssi,
            isFavorite: favorites.contains(id.uuidString)
        )
        if records[id] == nil { firstSightings += 1 }

        // Prefer the advertisement's local name, fall back to the cached GATT name.
        if let local = advertisementData[CBAdvertisementDataLocalNameKey] as? String, !local.isEmpty {
            device.name = local
        } else if device.name == nil, let cached = peripheral.name, !cached.isEmpty {
            device.name = cached
        }

        let previousSightings = device.sightings
        device.smoothedRSSI = BLESignal.smoothed(previous: device.smoothedRSSI, newRSSI: rssi, previousSightings: previousSightings)
        device.rssi = rssi
        device.sightings = previousSightings + 1
        device.lastSeen = now
        device.minRSSI = previousSightings == 0 ? rssi : min(device.minRSSI, rssi)
        device.maxRSSI = previousSightings == 0 ? rssi : max(device.maxRSSI, rssi)
        // Advertisements arrive several times a second; keep a bounded history for the sparkline.
        device.rssiHistory.append(rssi)
        if device.rssiHistory.count > historyLimit {
            device.rssiHistory.removeFirst(device.rssiHistory.count - historyLimit)
        }

        if let tx = advertisementData[CBAdvertisementDataTxPowerLevelKey] as? NSNumber {
            device.txPower = tx.intValue
        }
        if let connectable = advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber {
            device.connectable = connectable.boolValue
        }
        if let uuids = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] {
            let merged = Set(device.serviceUUIDs).union(uuids.map { $0.uuidString })
            device.serviceUUIDs = Array(merged).sorted()
        }
        if let manufacturer = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data {
            device.manufacturerData = manufacturer
        }
        if let serviceData = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
            for (key, value) in serviceData {
                device.serviceData[key.uuidString] = value
            }
        }

        device.kind = BLESignal.classify(name: device.name, serviceUUIDs: device.serviceUUIDs, manufacturerData: device.manufacturerData)
        records[id] = device
        schedulePublish()
    }

    /// Coalesces the high-frequency advertisement stream into UI updates about twice a second.
    private func schedulePublish() {
        guard !pendingPublish else { return }
        pendingPublish = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            self?.publishNow()
        }
    }

    private func publishNow() {
        pendingPublish = false
        devices = Array(records.values)
    }
}

extension BLEScanner: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let mapped: BLEScanState
        switch central.state {
        case .poweredOn: mapped = .poweredOn
        case .poweredOff: mapped = .poweredOff
        case .unauthorized: mapped = .unauthorized
        case .unsupported: mapped = .unsupported
        case .resetting: mapped = .resetting
        default: mapped = .unknown
        }
        let wasOn = (state == .poweredOn)
        state = mapped
        switch mapped {
        case .poweredOn:
            if wantsScanning || (!hasAutoStarted && !wasOn && devices.isEmpty) {
                startScanning()
            }
        case .poweredOff, .unauthorized, .unsupported, .resetting, .unknown:
            if isScanning {
                central.stopScan()
                isScanning = false
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        handle(peripheral, advertisementData: advertisementData, rssi: RSSI)
    }
}
