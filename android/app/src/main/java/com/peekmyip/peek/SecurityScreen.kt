package com.peekmyip.peek

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

@Composable
private fun findingSymbol(severity: AuditSeverity): String = when (severity) {
    AuditSeverity.critical -> "exclamationmark.octagon.fill"
    AuditSeverity.warning -> "exclamationmark.triangle.fill"
    AuditSeverity.notice -> "questionmark.circle.fill"
    AuditSeverity.info -> "info.circle.fill"
    AuditSeverity.good -> "checkmark.circle.fill"
}

@Composable
fun SecurityScreen(app: AppModel, isDark: Boolean, onChangeTheme: (Boolean) -> Unit, onScanFromSecurity: () -> Unit) {
    val c = LocalPeekPalette.current
    val report = app.securityReport
    val subtitle = when {
        app.isScanning -> app.progress?.phase ?: "Scanning"
        app.devices.isEmpty() -> "No scan yet"
        else -> "Score ${report.score} of 100 · ${report.rating.title}"
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize().statusBarsPadding(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 112.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item(key = "header") { PeekHeader("Security", subtitle, isDark, onChangeTheme) }

        if (app.devices.isEmpty() && !app.isScanning) {
            item(key = "empty") {
                EmptyStateView(
                    symbol = "checkmark.shield", title = "Check your network",
                    message = app.lastScanMessage ?: "Peek looks at the devices on your Wi-Fi, the services they expose and whether you've confirmed each one. Run a scan to get a score.",
                    actionTitle = "Scan my network", onAction = onScanFromSecurity
                )
            }
        } else if (app.devices.isEmpty()) {
            item(key = "scanning") {
                Column(
                    Modifier.glassCard().padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    ProgressBar(app.progressFraction.toFloat().coerceIn(0.02f, 1f), c.accent)
                    Text(app.progress?.phase ?: "Scanning", style = peekStyle(16f, FontWeight.Bold), color = c.ink)
                    Text("The security score appears when the scan finishes.", style = peekStyle(13.5f), color = c.inkSecondary, textAlign = TextAlign.Center)
                }
            }
        } else {
            item(key = "score") {
                val tint = scoreColor(c, report.score)
                Column(Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                        CircularGauge(maxOf(0.03f, report.score / 100f), tint, lineWidth = 10.dp, modifier = Modifier.size(104.dp)) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text("${report.score}", style = peekStyle(34f, FontWeight.ExtraBold), color = c.ink)
                                Text("of 100", style = peekStyle(10.5f, FontWeight.SemiBold), color = c.inkTertiary)
                            }
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                            Text(report.rating.title, style = peekStyle(22f, FontWeight.ExtraBold), color = tint)
                            Text(report.rating.summary, style = peekStyle(13.5f, FontWeight.Medium), color = c.inkSecondary)
                        }
                    }
                    ScoreGauge(report.score)
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            report.scannedAt?.let { "Checked ${Formatters.relativeTime(it)}" } ?: "Not checked yet",
                            style = peekStyle(12f, FontWeight.Medium), color = c.inkTertiary, modifier = Modifier.weight(1f)
                        )
                        PeekButton("Scan again", { app.startScan() }, kind = PeekButtonKind.Glass, compact = true, tint = c.ink, icon = "arrow.clockwise", enabled = !app.isScanning)
                    }
                }
            }
            item(key = "summary") {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    StatTile("${report.deviceCount}", "Devices", modifier = Modifier.weight(1f), dense = true)
                    StatTile("${report.deviceCount - report.unconfirmedCount}", "Confirmed", tint = c.accent, modifier = Modifier.weight(1f), dense = true)
                    StatTile("${report.unconfirmedCount}", "To check", tint = if (report.unconfirmedCount > 0) c.warning else c.ink, modifier = Modifier.weight(1f), dense = true)
                    StatTile("${report.exposedPortCount}", "Risky ports", tint = if (report.exposedPortCount > 0) c.danger else c.ink, modifier = Modifier.weight(1f), dense = true)
                }
            }
            item(key = "findingsTitle") {
                SectionTitle("What Peek found", "${report.findings.size} item${if (report.findings.size == 1) "" else "s"}")
            }
            val findings = report.sortedFindings
            if (findings.isEmpty()) {
                item(key = "findingsEmpty") {
                    Row(Modifier.glassCard(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        PeekIcon("checkmark.seal.fill", 18.dp, c.accent)
                        Text("Nothing to report from this scan.", style = peekStyle(13.5f, FontWeight.Medium), color = c.inkSecondary)
                    }
                }
            } else {
                item(key = "findings") {
                    Column(Modifier.glassCard()) {
                        findings.forEachIndexed { index, finding ->
                            if (index > 0) ThinDivider()
                            val tint = severityColor(c, finding.severity)
                            Row(Modifier.fillMaxWidth().padding(vertical = 9.dp), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                Box(Modifier.size(24.dp), contentAlignment = Alignment.TopCenter) { PeekIcon(findingSymbol(finding.severity), 18.dp, tint) }
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                        Text(finding.title, style = peekStyle(14.5f, FontWeight.SemiBold), color = c.ink, modifier = Modifier.weight(1f))
                                        if (finding.severity != AuditSeverity.good) {
                                            Text(finding.severity.title, style = peekStyle(10.5f, FontWeight.Bold), color = tint, maxLines = 1)
                                        }
                                    }
                                    Text(finding.detail, style = peekStyle(12.5f), color = c.inkSecondary)
                                }
                            }
                        }
                    }
                }
            }
            item(key = "checks") {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionTitle("How the score works")
                    Column(Modifier.glassCard(), verticalArrangement = Arrangement.spacedBy(11.dp)) {
                        SecurityCheckRow("number", "Devices you haven't confirmed", "Up to 25 points off when devices on your Wi-Fi are still unconfirmed. Confirm the ones you recognise on their page.")
                        SecurityCheckRow("network.badge.shield.half.filled", "Risky open ports", "Up to 50 points off for services Peek found answering on common ports: remote desktop, Telnet, VNC, file sharing, databases and similar. Critical services cost the most.")
                        SecurityCheckRow("wifi.router", "Router admin page", "A reachable router page is normal at home and costs no points. Peek reminds you to keep a strong, non-default password.")
                        SecurityCheckRow("bell.badge", "New devices", "After the first scan, newcomers show up as New in Devices and can trigger an alert if you turn alerts on in Settings.")
                    }
                }
            }
        }

        item(key = "disclaimer") {
            Text(
                "Peek's score is a friendly heads-up based only on what devices reveal to a scan from this Android phone. It is not a penetration test and can't see inside encrypted traffic, router settings or devices that stay silent.",
                style = peekStyle(11.5f), color = c.inkTertiary, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp)
            )
        }
    }
}

@Composable
private fun ProgressBar(fraction: Float, tint: androidx.compose.ui.graphics.Color) {
    val c = LocalPeekPalette.current
    BoxWithConstraints(Modifier.fillMaxWidth().height(7.dp).clip(CircleShape).background(c.ink.copy(alpha = .08f))) {
        Box(Modifier.fillMaxHeight().width(maxOf(10.dp, maxWidth * fraction.coerceIn(0f, 1f))).clip(CircleShape).background(tint))
    }
}

@Composable
private fun SecurityCheckRow(symbol: String, title: String, detail: String) {
    val c = LocalPeekPalette.current
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(11.dp)) {
        KindIcon(symbol, 32.dp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = peekStyle(14f, FontWeight.SemiBold), color = c.ink)
            Text(detail, style = peekStyle(12.5f), color = c.inkSecondary)
        }
    }
}
