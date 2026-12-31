import SwiftUI

/// Shows the heuristic security report for the latest scan.
struct SecurityView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: DeviceStore
    @Binding var selectedTab: PeekTab

    private var report: SecurityReport { app.securityReport }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                PeekHeader(title: "Security", subtitle: headerSubtitle) {
                    PeekThemeToggle()
                }

                if app.devices.isEmpty && !app.isScanning {
                    notScannedState
                } else if app.devices.isEmpty {
                    scanningState
                } else {
                    scoreCard
                    summaryRow
                    findingsSection
                    checksCard
                }

                disclaimer
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 112)
        }
    }

    private var headerSubtitle: String {
        if app.isScanning { return app.progress?.phase ?? "Scanning" }
        if app.devices.isEmpty { return "No scan yet" }
        return "Score \(report.score) of 100 · \(report.rating.title)"
    }

    // MARK: States

    private var notScannedState: some View {
        EmptyStateView(
            symbol: "checkmark.shield",
            title: "Check your network",
            message: app.lastScanMessage ?? "Peek looks at the devices on your Wi-Fi, the services they expose and whether you've confirmed each one. Run a scan to get a score.",
            actionTitle: "Scan my network",
            action: {
                selectedTab = .wifi
                app.startScan()
            }
        )
    }

    private var scanningState: some View {
        VStack(spacing: 14) {
            ProgressView(value: max(0.02, min(1, app.progressFraction)))
                .tint(PeekColors.accent)
            Text(app.progress?.phase ?? "Scanning")
                .font(.peek(16, .bold))
                .foregroundStyle(PeekColors.ink)
            Text("The security score appears when the scan finishes.")
                .font(.peek(13.5, .regular))
                .foregroundStyle(PeekColors.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .glassCard()
    }

    // MARK: Score

    private var scoreCard: some View {
        let tint = PeekColors.scoreColor(report.score)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(tint.opacity(0.16), lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: max(0.03, CGFloat(report.score) / 100))
                        .stroke(tint, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.7), value: report.score)
                    VStack(spacing: -2) {
                        Text("\(report.score)")
                            .font(.peek(34, .extrabold))
                            .foregroundStyle(PeekColors.ink)
                        Text("of 100")
                            .font(.peek(10.5, .semibold))
                            .foregroundStyle(PeekColors.inkTertiary)
                    }
                }
                .frame(width: 104, height: 104)

                VStack(alignment: .leading, spacing: 5) {
                    Text(report.rating.title)
                        .font(.peek(22, .extrabold))
                        .foregroundStyle(tint)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(report.rating.summary)
                        .font(.peek(13.5, .medium))
                        .foregroundStyle(PeekColors.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            ScoreGauge(score: report.score)

            HStack {
                Text(report.scannedAt.map { "Checked \(Formatters.relativeTime($0))" } ?? "Not checked yet")
                    .font(.peek(12, .medium))
                    .foregroundStyle(PeekColors.inkTertiary)
                Spacer()
                Button {
                    app.startScan()
                } label: {
                    Label("Scan again", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PeekGlassButtonStyle(tint: PeekColors.ink, compact: true))
                .disabled(app.isScanning)
            }
        }
        .glassCard()
    }

    private var summaryRow: some View {
        HStack(spacing: 8) {
            StatTile(value: "\(report.deviceCount)", label: "Devices")
            StatTile(value: "\(report.deviceCount - report.unconfirmedCount)", label: "Confirmed", tint: PeekColors.accent)
            StatTile(value: "\(report.unconfirmedCount)", label: "To check", tint: report.unconfirmedCount > 0 ? PeekColors.warning : PeekColors.ink)
            StatTile(value: "\(report.exposedPortCount)", label: "Risky ports", tint: report.exposedPortCount > 0 ? PeekColors.danger : PeekColors.ink)
        }
    }

    // MARK: Findings

    private var findingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "What Peek found", trailing: "\(report.findings.count) item\(report.findings.count == 1 ? "" : "s")")
            let findings = report.sortedFindings
            if findings.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(PeekColors.accent)
                    Text("Nothing to report from this scan.")
                        .font(.peek(13.5, .medium))
                        .foregroundStyle(PeekColors.inkSecondary)
                }
                .glassCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(findings.enumerated()), id: \.element.id) { index, finding in
                        if index > 0 { ThinDivider() }
                        findingRow(finding)
                    }
                }
                .glassCard()
            }
        }
    }

    private func findingRow(_ finding: AuditFinding) -> some View {
        let tint = PeekColors.severity(finding.severity)
        let symbol: String
        switch finding.severity {
        case .critical: symbol = "exclamationmark.octagon.fill"
        case .warning: symbol = "exclamationmark.triangle.fill"
        case .notice: symbol = "questionmark.circle.fill"
        case .info: symbol = "info.circle.fill"
        case .good: symbol = "checkmark.circle.fill"
        }
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(finding.title)
                        .font(.peek(14.5, .semibold))
                        .foregroundStyle(PeekColors.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if finding.severity != .good {
                        Text(finding.severity.title)
                            .font(.peek(10.5, .bold))
                            .foregroundStyle(tint)
                    }
                }
                Text(finding.detail)
                    .font(.peek(12.5, .regular))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 9)
    }

    // MARK: How it works

    private var checksCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "How the score works")
            VStack(alignment: .leading, spacing: 11) {
                checkRow(symbol: "number", title: "Devices you haven't confirmed", detail: "Up to 25 points off when devices on your Wi-Fi are still unconfirmed. Confirm the ones you recognise on their page.")
                checkRow(symbol: "network.badge.shield.half.filled", title: "Risky open ports", detail: "Up to 50 points off for services Peek found answering on common ports: remote desktop, Telnet, VNC, file sharing, databases and similar. Critical services cost the most.")
                checkRow(symbol: "wifi.router", title: "Router admin page", detail: "A reachable router page is normal at home and costs no points. Peek reminds you to keep a strong, non-default password.")
                checkRow(symbol: "bell.badge", title: "New devices", detail: "After the first scan, newcomers show up as New in Devices and can trigger an alert if you turn alerts on in Settings.")
            }
            .glassCard()
        }
    }

    private func checkRow(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            KindIcon(symbol: symbol, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.peek(14, .semibold))
                    .foregroundStyle(PeekColors.ink)
                Text(detail)
                    .font(.peek(12.5, .regular))
                    .foregroundStyle(PeekColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var disclaimer: some View {
        Text("Peek's score is a friendly heads-up based only on what devices reveal to a scan from this iPhone. It is not a penetration test and can't see inside encrypted traffic, router settings or devices that stay silent. No content or branding from Peek My IP's website is used in this app.")
            .font(.peek(11.5, .regular))
            .foregroundStyle(PeekColors.inkTertiary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
    }
}
