import SwiftUI

/// Everything Peek knows about one device, plus the user's own label, trust choice and notes.
struct DeviceDetailView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: DeviceStore
    @Environment(\.dismiss) private var dismiss

    let device: LocalDevice

    @State private var showRename = false
    @State private var renameText = ""
    @State private var notesDraft = ""
    @State private var showForgetConfirm = false
    @State private var didLoadNotes = false

    /// Prefer the freshest scan result for this identity, fall back to the snapshot we were pushed with.
    private var current: LocalDevice {
        app.devices.first(where: { $0.identityKey == device.identityKey })
            ?? app.offlineDevices.first(where: { $0.identityKey == device.identityKey })
            ?? device
    }

    private var annotation: DeviceAnnotation? {
        store.annotation(for: device.identityKey)
    }

    var body: some View {
        let device = current
        let trusted = annotation?.isTrusted == true
        let favorite = annotation?.isFavorite == true
        let isNew = app.newDeviceKeys.contains(device.identityKey)

        ScrollView {
            VStack(spacing: 14) {
                topBar

                hero(device: device, trusted: trusted, favorite: favorite, isNew: isNew)

                if let risky = device.highestRiskPort {
                    riskBanner(device: device, port: risky)
                }

                actionRow(device: device, trusted: trusted, favorite: favorite)

                detailsCard(device: device)
                portsCard(device: device)
                if !device.services.isEmpty { servicesCard(device: device) }
                notesCard(device: device)

                Button(role: .destructive) {
                    showForgetConfirm = true
                } label: {
                    Label("Forget this device", systemImage: "trash")
                        .font(.peek(14, .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                }
                .buttonStyle(PeekGlassButtonStyle(tint: PeekColors.danger))

                Text("Peek guesses the device type from its name, services and open ports. A MAC address only appears when the device shares it through Bonjour; iOS does not let apps read it from the network.")
                    .font(.peek(11.5, .regular))
                    .foregroundStyle(PeekColors.inkTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 40)
        }
        .background(PeekBackground())
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .onAppear {
            app.hidesTabBar = true
            if !didLoadNotes {
                notesDraft = store.annotation(for: device.identityKey)?.notes ?? ""
                didLoadNotes = true
            }
        }
        .onDisappear {
            app.hidesTabBar = false
            let currentNotes = store.annotation(for: device.identityKey)?.notes ?? ""
            if notesDraft != currentNotes, !notesDraft.isEmpty || !currentNotes.isEmpty {
                app.setNotes(device, notes: notesDraft)
            }
        }
        .alert("Rename device", isPresented: $showRename) {
            TextField("Device name", text: $renameText)
                .textInputAutocapitalization(.words)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                app.rename(device, to: renameText)
            }
        } message: {
            Text("A name only you see, for example \"Living room TV\". It never leaves this iPhone.")
        }
        .confirmationDialog("Forget \(app.displayName(for: device))?", isPresented: $showForgetConfirm, titleVisibility: .visible) {
            Button("Forget device", role: .destructive) {
                app.forget(device)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Peek removes your label, notes and confirmation for this device. The next scan treats it as new again.")
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold))
                    Text("Wi-Fi").font(.peek(14.5, .semibold))
                }
                .foregroundStyle(PeekColors.ink)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Capsule().fill(PeekColors.glassFillSoft))
                .overlay(Capsule().strokeBorder(PeekColors.glassStroke, lineWidth: 1))
            }
            .buttonStyle(PeekPressableStyle())
            .accessibilityLabel("Back to Wi-Fi")

            Spacer()

            Text("Device details")
                .font(.peek(13.5, .semibold))
                .foregroundStyle(PeekColors.inkSecondary)

            Spacer()

            Button {
                app.startScan()
            } label: {
                Image(systemName: app.isScanning ? "arrow.triangle.2.circlepath" : "arrow.clockwise")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(PeekColors.ink)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(PeekColors.glassFillSoft))
                    .overlay(Circle().strokeBorder(PeekColors.glassStroke, lineWidth: 1))
            }
            .buttonStyle(PeekPressableStyle())
            .disabled(app.isScanning)
            .accessibilityLabel("Scan again")
        }
    }

    // MARK: Hero

    private func hero(device: LocalDevice, trusted: Bool, favorite: Bool, isNew: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                KindIcon(symbol: device.kind.symbolName, size: 60)
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.displayName(for: device))
                        .font(.peek(22, .extrabold))
                        .foregroundStyle(PeekColors.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitleLine(device))
                        .font(.peek(13.5, .medium))
                        .foregroundStyle(PeekColors.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            FlowChips {
                if device.isSelf {
                    Pill(text: "You", color: PeekColors.accent, background: PeekColors.accentSoft, symbol: "iphone")
                } else if device.isOnline {
                    Pill(text: "Online now", color: PeekColors.accent, background: PeekColors.accentSoft, symbol: "dot.radiowaves.left.and.right")
                } else {
                    Pill(text: "Offline · not seen in the latest scan", color: PeekColors.inkSecondary, background: PeekColors.neutralSoft, symbol: "moon.zzz")
                }
                if device.isGateway {
                    Pill(text: "Router", color: PeekColors.inkSecondary, background: PeekColors.neutralSoft, symbol: "wifi.router")
                }
                if isNew && !device.isSelf {
                    Pill(text: "New to you", color: PeekColors.info, background: PeekColors.infoSoft, symbol: "sparkles")
                }
                if trusted {
                    Pill(text: "Confirmed", color: PeekColors.accent, background: PeekColors.accentSoft, symbol: "checkmark.seal.fill")
                } else {
                    Pill(text: "Not confirmed yet", color: PeekColors.warning, background: PeekColors.warningSoft, symbol: "questionmark.circle")
                }
                if favorite {
                    Pill(text: "Favourite", color: PeekColors.favorite, background: PeekColors.favoriteSoft, symbol: "star.fill")
                }
            }
        }
        .glassCard()
    }

    private func subtitleLine(_ device: LocalDevice) -> String {
        var parts: [String] = []
        if device.isSelf { parts.append("You · this iPhone") }
        if !device.isSelf { parts.append(device.kind.title) }
        if let maker = device.makerLine { parts.append(maker) }
        if let model = device.modelLine, model != device.makerLine { parts.append(model) }
        if parts.isEmpty { parts.append("Device on your Wi-Fi") }
        return parts.joined(separator: " · ")
    }

    private func riskBanner(device: LocalDevice, port: OpenPort) -> some View {
        let tint = PeekColors.risk(port.risk)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: port.risk == .critical ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(port.service) is open on this device")
                    .font(.peek(14.5, .bold))
                    .foregroundStyle(PeekColors.ink)
                Text(PortCatalog.info(for: port.port).note)
                    .font(.peek(12.5, .regular))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Peek only notices that the port answers. It does not log in or test passwords.")
                    .font(.peek(11.5, .medium))
                    .foregroundStyle(PeekColors.inkTertiary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(PeekColors.riskSoft(port.risk)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(tint.opacity(0.35), lineWidth: 1))
    }

    // MARK: Actions

    private func actionRow(device: LocalDevice, trusted: Bool, favorite: Bool) -> some View {
        HStack(spacing: 8) {
            Button {
                app.toggleTrust(device)
            } label: {
                Label(trusted ? "Confirmed" : "Confirm device", systemImage: trusted ? "checkmark.seal.fill" : "checkmark.seal")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PeekPrimaryButtonStyle(color: trusted ? PeekColors.accent : PeekColors.ink, compact: true))

            Button {
                app.toggleFavorite(device)
            } label: {
                Image(systemName: favorite ? "star.fill" : "star")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(favorite ? PeekColors.favorite : PeekColors.ink)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(PeekColors.glassFillSoft))
                    .overlay(Circle().strokeBorder(PeekColors.glassStroke, lineWidth: 1))
            }
            .buttonStyle(PeekPressableStyle())
            .accessibilityLabel(favorite ? "Remove from favourites" : "Add to favourites")

            Button {
                renameText = annotation?.userLabel ?? ""
                showRename = true
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(PeekColors.ink)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(PeekColors.glassFillSoft))
                    .overlay(Circle().strokeBorder(PeekColors.glassStroke, lineWidth: 1))
            }
            .buttonStyle(PeekPressableStyle())
            .accessibilityLabel("Rename device")
        }
    }

    // MARK: Details

    private func detailsCard(device: LocalDevice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Details")
            VStack(spacing: 0) {
                InfoRow(label: "IP address", value: device.ip, mono: true)
                ThinDivider()
                InfoRow(label: "MAC address", value: device.mac ?? "Not shared by this device", mono: device.mac != nil, valueColor: device.mac == nil ? PeekColors.inkTertiary : PeekColors.ink)
                if let vendor = device.vendor, !vendor.isEmpty {
                    ThinDivider()
                    InfoRow(label: "Maker", value: vendor)
                }
                if let model = device.modelLine, !model.isEmpty {
                    ThinDivider()
                    InfoRow(label: "Model", value: model)
                }
                if let hostname = device.hostname, !hostname.isEmpty {
                    ThinDivider()
                    InfoRow(label: "Hostname", value: hostname, mono: true)
                }
                if let bonjour = device.bonjourName, !bonjour.isEmpty {
                    ThinDivider()
                    InfoRow(label: "Bonjour name", value: bonjour)
                }
                if let netbios = device.netbiosName, !netbios.isEmpty {
                    ThinDivider()
                    InfoRow(label: "NetBIOS name", value: netbios)
                }
                if let group = device.netbiosWorkgroup, !group.isEmpty {
                    ThinDivider()
                    InfoRow(label: "Workgroup", value: group)
                }
                if let web = device.webTitle, !web.isEmpty {
                    ThinDivider()
                    InfoRow(label: "Web page", value: web)
                }
                if let server = device.webServer, !server.isEmpty {
                    ThinDivider()
                    InfoRow(label: "Web server", value: server)
                }
                if let ssdpServer = device.ssdpServer, !ssdpServer.isEmpty {
                    ThinDivider()
                    InfoRow(label: "UPnP server", value: ssdpServer)
                }
                if let rtt = device.rttMs {
                    ThinDivider()
                    InfoRow(label: "Response time", value: Formatters.milliseconds(rtt))
                }
                ThinDivider()
                InfoRow(label: "First seen", value: Formatters.dayAndTime(annotation?.firstSeen ?? device.firstSeen))
                ThinDivider()
                InfoRow(label: "Last seen", value: Formatters.relativeTime(annotation?.lastSeen ?? device.lastSeen))
                ThinDivider()
                InfoRow(label: "Seen in scans", value: "\((annotation?.timesSeen ?? 1)) time\((annotation?.timesSeen ?? 1) == 1 ? "" : "s")")
                ThinDivider()
                InfoRow(label: "Found via", value: discoveryLabel(device))
            }
            .glassCard()
        }
    }

    private func discoveryLabel(_ device: LocalDevice) -> String {
        let order = ["TCP", "Bonjour", "SSDP", "NetBIOS", "This device", "Router"]
        let known = order.filter { device.discoveryMethods.contains($0) }
        let extras = device.discoveryMethods.subtracting(order).sorted()
        let all = known + extras
        return all.isEmpty ? "TCP" : all.joined(separator: ", ")
    }

    // MARK: Ports

    private func portsCard(device: LocalDevice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Open ports", trailing: device.openPorts.isEmpty ? nil : "\(device.openPorts.count) found")
            if device.openPorts.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield.fill").foregroundStyle(PeekColors.accent)
                    Text("None of the common service ports Peek checks answered on this device.")
                        .font(.peek(13.5, .medium))
                        .foregroundStyle(PeekColors.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .glassCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(device.openPorts.sorted { $0.port < $1.port }.enumerated()), id: \.element.id) { index, open in
                        if index > 0 { ThinDivider() }
                        portRow(open)
                    }
                }
                .glassCard()
            }
        }
    }

    private func portRow(_ open: OpenPort) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                Text("\(open.port)")
                    .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(PeekColors.ink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(PeekColors.ink.opacity(0.07)))
                Text(open.service)
                    .font(.peek(14.5, .semibold))
                    .foregroundStyle(PeekColors.ink)
                Spacer(minLength: 4)
                if let latency = open.latencyMs {
                    Text(Formatters.latencyShort(latency))
                        .font(.peek(11.5, .medium))
                        .foregroundStyle(PeekColors.inkTertiary)
                }
                Pill(text: open.risk.title, color: PeekColors.risk(open.risk), background: PeekColors.riskSoft(open.risk))
            }
            HStack(spacing: 6) {
                Image(systemName: open.category.symbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(PeekColors.inkTertiary)
                Text(open.category.title)
                    .font(.peek(12, .medium))
                    .foregroundStyle(PeekColors.inkTertiary)
            }
            if let banner = open.banner, !banner.isEmpty {
                Text(banner)
                    .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .lineLimit(3)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(PeekColors.ink.opacity(0.05)))
            }
            if open.risk >= .medium {
                Text(PortCatalog.info(for: open.port).note)
                    .font(.peek(12, .regular))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: Bonjour services

    private func servicesCard(device: LocalDevice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Advertised services", trailing: "\(device.services.count)")
            VStack(spacing: 0) {
                ForEach(Array(device.services.enumerated()), id: \.element.id) { index, service in
                    if index > 0 { ThinDivider() }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            KindIcon(symbol: "dot.radiowaves.left.and.right", size: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(service.friendlyType)
                                    .font(.peek(14, .semibold))
                                    .foregroundStyle(PeekColors.ink)
                                Text("\(service.type)\(service.port.map { " · port \($0)" } ?? "")")
                                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                                    .foregroundStyle(PeekColors.inkTertiary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        if !service.name.isEmpty, service.name != app.displayName(for: device) {
                            Text("Announces itself as “\(service.name)”")
                                .font(.peek(12.5, .regular))
                                .foregroundStyle(PeekColors.inkSecondary)
                        }
                        let txt = service.txt.filter { !$0.value.isEmpty && $0.key.lowercased() != "txtvers" }
                        if !txt.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(txt.keys.sorted(), id: \.self) { key in
                                    if let value = txt[key], value.count <= 90 {
                                        Text("\(key) = \(value)")
                                            .font(.system(size: 11, weight: .regular, design: .monospaced))
                                            .foregroundStyle(PeekColors.inkTertiary)
                                            .lineLimit(2)
                                    }
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            .glassCard()
        }
    }

    // MARK: Notes

    private func notesCard(device: LocalDevice) -> some View {
        let saved = annotation?.notes ?? ""
        let changed = notesDraft != saved
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Your notes")
            VStack(alignment: .leading, spacing: 10) {
                TextField("Where is it? Who uses it? Anything you want to remember.", text: $notesDraft, axis: .vertical)
                    .font(.peek(14, .regular))
                    .foregroundStyle(PeekColors.ink)
                    .lineLimit(3...8)
                    .textFieldStyle(.plain)
                HStack {
                    Text("Stored only on this iPhone")
                        .font(.peek(11.5, .medium))
                        .foregroundStyle(PeekColors.inkTertiary)
                    Spacer()
                    if changed {
                        Button("Save note") {
                            app.setNotes(device, notes: notesDraft)
                            app.showToast("Note saved")
                        }
                        .buttonStyle(PeekPrimaryButtonStyle(compact: true))
                    }
                }
            }
            .glassCard()
        }
    }
}

/// Simple wrapping row of chips. Uses a flexible layout so pills break onto new lines.
struct FlowChips<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 16.0, *) {
            FlowLayout(spacing: 6, lineSpacing: 6) {
                content()
            }
        } else {
            HStack(spacing: 6) { content() }
        }
    }
}

@available(iOS 16.0, *)
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, maxWidth == .infinity ? widest : maxWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
