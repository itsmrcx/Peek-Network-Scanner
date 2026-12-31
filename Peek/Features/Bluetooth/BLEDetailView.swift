import SwiftUI
import Charts

/// Live details for one Bluetooth advertiser, presented as a sheet from the Bluetooth tab.
struct BLEDetailView: View {
    @EnvironmentObject private var scanner: BLEScanner
    @Environment(\.dismiss) private var dismiss

    let deviceID: UUID
    let fallback: BLEDevice

    /// Always render the freshest advertisement, falling back to the snapshot that opened the sheet.
    private var device: BLEDevice {
        scanner.devices.first(where: { $0.id == deviceID }) ?? fallback
    }

    private var isFavorite: Bool {
        device.isFavorite || scanner.favorites.contains(deviceID.uuidString)
    }

    var body: some View {
        let device = device
        ZStack {
            PeekBackground()
            ScrollView {
                VStack(spacing: 14) {
                    topBar
                    hero(device)
                    signalCard(device)
                    if device.rssiHistory.count >= 2 { historyCard(device) }
                    servicesCard(device)
                    manufacturerCard(device)
                    identityCard(device)
                    Text("Distance is a rough guess from signal strength and advertised transmit power. Walls, bodies and furniture all change it.")
                        .font(.peek(11.5, .regular))
                        .foregroundStyle(PeekColors.inkTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 10)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 36)
            }
        }
        .presentationDragIndicator(.visible)
        .presentationBackground(.clear)
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            Text("Bluetooth device")
                .font(.peek(17, .bold))
                .foregroundStyle(PeekColors.ink)
            Spacer()
            Button {
                scanner.toggleFavorite(deviceID)
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isFavorite ? PeekColors.favorite : PeekColors.ink)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(PeekColors.glassFillSoft))
                    .overlay(Circle().strokeBorder(PeekColors.glassStroke, lineWidth: 1))
            }
            .buttonStyle(PeekPressableStyle())
            .accessibilityLabel(isFavorite ? "Remove from favourites" : "Add to favourites")

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PeekColors.ink)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(PeekColors.glassFillSoft))
                    .overlay(Circle().strokeBorder(PeekColors.glassStroke, lineWidth: 1))
            }
            .buttonStyle(PeekPressableStyle())
            .accessibilityLabel("Close")
        }
    }

    // MARK: Hero

    private func hero(_ device: BLEDevice) -> some View {
        HStack(alignment: .center, spacing: 14) {
            KindIcon(symbol: device.kind.symbolName, size: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text(device.displayName)
                    .font(.peek(21, .extrabold))
                    .foregroundStyle(PeekColors.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle(device))
                    .font(.peek(13.5, .medium))
                    .foregroundStyle(PeekColors.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .glassCard()
    }

    private func subtitle(_ device: BLEDevice) -> String {
        var parts: [String] = []
        parts.append(device.kind.title)
        if let company = device.companyName, !company.isEmpty { parts.append(company) }
        return parts.joined(separator: " · ")
    }

    // MARK: Signal

    private func signalCard(_ device: BLEDevice) -> some View {
        let bars = device.signalBars
        let fraction = max(0, min(1, (device.smoothedRSSI + 100) / 70))
        let tint = PeekColors.signal(bars)
        let distance = device.estimatedDistanceMeters

        return VStack(alignment: .leading, spacing: 14) {
            SectionTitle(text: "Signal", trailing: "live while scanning")
            HStack(spacing: 18) {
                ZStack {
                    CircularGauge(fraction: fraction, tint: tint, lineWidth: 10)
                    VStack(spacing: 0) {
                        Text("\(Int(device.smoothedRSSI.rounded()))")
                            .font(.peek(28, .extrabold))
                            .foregroundStyle(PeekColors.ink)
                            .contentTransition(.numericText())
                        Text("dBm")
                            .font(.peek(11, .semibold))
                            .foregroundStyle(PeekColors.inkTertiary)
                    }
                }
                .frame(width: 104, height: 104)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        SignalBars(bars: bars, height: 16)
                        Text(device.signalQuality)
                            .font(.peek(15, .bold))
                            .foregroundStyle(tint)
                    }
                    Text(device.proximity)
                        .font(.peek(17, .bold))
                        .foregroundStyle(PeekColors.ink)
                    Text("\(BLESignal.distanceLabel(distance)) away, roughly")
                        .font(.peek(12.5, .medium))
                        .foregroundStyle(PeekColors.inkSecondary)
                }
                Spacer(minLength: 0)
            }

            VStack(spacing: 0) {
                InfoRow(label: "Latest RSSI", value: BLESignal.formattedRSSI(device.rssi))
                ThinDivider()
                InfoRow(label: "Strongest", value: BLESignal.formattedRSSI(device.maxRSSI), valueColor: PeekColors.accent)
                ThinDivider()
                InfoRow(label: "Weakest", value: BLESignal.formattedRSSI(device.minRSSI))
                ThinDivider()
                InfoRow(label: "TX power", value: device.txPower.map { "\($0) dBm at 1 m" } ?? "Not advertised (assuming -59 dBm)")
                ThinDivider()
                InfoRow(label: "Connectable", value: connectableLabel(device.connectable))
                ThinDivider()
                InfoRow(label: "Adverts heard", value: "\(device.sightings)")
                ThinDivider()
                InfoRow(label: "First seen", value: Formatters.relativeTime(device.firstSeen))
                ThinDivider()
                InfoRow(label: "Last seen", value: Formatters.relativeTime(device.lastSeen))
            }
        }
        .glassCard()
    }

    private func connectableLabel(_ value: Bool?) -> String {
        switch value {
        case .some(true): return "Yes, it accepts connections"
        case .some(false): return "No, it only broadcasts"
        case .none: return "Not advertised"
        }
    }

    // MARK: History chart

    private func historyCard(_ device: BLEDevice) -> some View {
        let history = device.rssiHistory
        let values = history.map(Double.init)
        let low = max(-100, min((values.min() ?? -90) - 2, -50))
        let high = min(-20, max((values.max() ?? -35) + 2, -40))
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Signal history", trailing: "last \(history.count) adverts")
            Chart {
                ForEach(Array(history.enumerated()), id: \.offset) { index, value in
                    AreaMark(
                        x: .value("Advert", index),
                        yStart: .value("Floor", low),
                        yEnd: .value("RSSI", Double(value))
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(LinearGradient(colors: [PeekColors.accent.opacity(0.32), PeekColors.accent.opacity(0.02)], startPoint: .top, endPoint: .bottom))

                    LineMark(
                        x: .value("Advert", index),
                        y: .value("RSSI", Double(value))
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(PeekColors.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                }
            }
            .chartYScale(domain: low...high)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: [low, (low + high) / 2, high]) { value in
                    AxisGridLine().foregroundStyle(PeekColors.ink.opacity(0.08))
                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text("\(Int(number))")
                                .font(.peek(10, .medium))
                                .foregroundStyle(PeekColors.inkTertiary)
                        }
                    }
                }
            }
            .frame(height: 110)
            .accessibilityLabel("Bluetooth signal history")
        }
        .glassCard()
    }

    // MARK: Services

    private func servicesCard(_ device: BLEDevice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Advertised services", trailing: device.serviceUUIDs.isEmpty ? "None" : "\(device.serviceUUIDs.count)")
            if device.serviceUUIDs.isEmpty {
                Text("This device doesn't list any service UUIDs in its advertisement.")
                    .font(.peek(13.5, .medium))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .glassCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(device.serviceUUIDs.enumerated()), id: \.offset) { index, uuid in
                        if index > 0 { ThinDivider() }
                        HStack(alignment: .top, spacing: 10) {
                            KindIcon(symbol: BLESignal.serviceName(for: uuid) != nil ? "checkmark.seal.fill" : "puzzlepiece.extension", size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(BLESignal.serviceDisplayName(for: uuid))
                                    .font(.peek(14, .semibold))
                                    .foregroundStyle(PeekColors.ink)
                                Text(BLESignal.canonicalUUID(uuid))
                                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                                    .foregroundStyle(PeekColors.inkTertiary)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
                .glassCard()
            }
        }
    }

    // MARK: Manufacturer & service data

    private func manufacturerCard(_ device: BLEDevice) -> some View {
        let info = BLESignal.manufacturerInfo(from: device.manufacturerData)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Manufacturer data")
            VStack(alignment: .leading, spacing: 0) {
                if let info {
                    InfoRow(label: "Company", value: info.companyName ?? "Unknown company", valueColor: info.companyName == nil ? PeekColors.inkTertiary : PeekColors.ink)
                    ThinDivider()
                    InfoRow(label: "Company ID", value: String(format: "0x%04X (%d)", info.companyID, Int(info.companyID)), mono: true)
                    ThinDivider()
                    InfoRow(label: "Payload", value: info.payload.isEmpty ? "No extra bytes" : BLESignal.hexString(info.payload), mono: true, valueColor: info.payload.isEmpty ? PeekColors.inkTertiary : PeekColors.ink)
                } else {
                    InfoRow(label: "Advertisement", value: "No manufacturer data in this broadcast", valueColor: PeekColors.inkTertiary)
                }
                if !device.serviceData.isEmpty {
                    ForEach(device.serviceData.keys.sorted(), id: \.self) { key in
                        if let data = device.serviceData[key] {
                            ThinDivider()
                            InfoRow(label: BLESignal.serviceDisplayName(for: key), value: BLESignal.hexString(data), mono: true)
                        }
                    }
                }
            }
            .glassCard()
        }
    }

    // MARK: Identity

    private func identityCard(_ device: BLEDevice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Identifier")
            VStack(alignment: .leading, spacing: 8) {
                Text(device.id.uuidString)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PeekColors.ink)
                    .textSelection(.enabled)
                Text("iOS gives each app its own random identifier for a Bluetooth device, and it can rotate. Two apps can't use it to recognise the same gadget, and it isn't the hardware address.")
                    .font(.peek(12, .regular))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard()
        }
    }
}
