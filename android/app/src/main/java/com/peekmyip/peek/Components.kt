package com.peekmyip.peek

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.StartOffset
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.FlowRowScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccountCircle
import androidx.compose.material.icons.rounded.ArrowBackIosNew
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Circle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Contrast
import androidx.compose.material.icons.rounded.DarkMode
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.DirectionsCar
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Extension
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Headphones
import androidx.compose.material.icons.rounded.Help
import androidx.compose.material.icons.rounded.HelpOutline
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.Keyboard
import androidx.compose.material.icons.rounded.Laptop
import androidx.compose.material.icons.rounded.LightMode
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.LocationOff
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.LockOpen
import androidx.compose.material.icons.rounded.Notifications
import androidx.compose.material.icons.rounded.NotificationsOff
import androidx.compose.material.icons.rounded.Numbers
import androidx.compose.material.icons.rounded.PanTool
import androidx.compose.material.icons.rounded.Print
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Report
import androidx.compose.material.icons.rounded.Router
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Security
import androidx.compose.material.icons.rounded.Sensors
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.SettingsInputAntenna
import androidx.compose.material.icons.rounded.SignalCellularAlt
import androidx.compose.material.icons.rounded.Smartphone
import androidx.compose.material.icons.rounded.SortByAlpha
import androidx.compose.material.icons.rounded.Speaker
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.SportsEsports
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material.icons.rounded.Storage
import androidx.compose.material.icons.rounded.SwapVert
import androidx.compose.material.icons.rounded.Sync
import androidx.compose.material.icons.rounded.Tablet
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material.icons.rounded.Tv
import androidx.compose.material.icons.rounded.Verified
import androidx.compose.material.icons.rounded.Videocam
import androidx.compose.material.icons.rounded.VisibilityOff
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material.icons.rounded.Watch
import androidx.compose.material.icons.rounded.Wifi
import androidx.compose.material.icons.rounded.WifiOff
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.layout.offset
import androidx.compose.material3.Text

@Composable
fun peek(): PeekPalette = LocalPeekPalette.current

/** Fractional type size helper for the Inter styles, e.g. sp(13.5). */
fun sp(value: Double): androidx.compose.ui.unit.TextUnit = androidx.compose.ui.unit.TextUnit(value.toFloat(), androidx.compose.ui.unit.TextUnitType.Sp)

fun iconFor(name: String): ImageVector = when (name) {
    "wifi" -> Icons.Rounded.Wifi
    "wifi.router" -> Icons.Rounded.Router
    "wifi.slash" -> Icons.Rounded.WifiOff
    "dot.radiowaves.left.and.right" -> Icons.Rounded.Sensors
    "antenna.radiowaves.left.and.right", "antenna.radiowaves.left.and.right.slash" -> Icons.Rounded.SettingsInputAntenna
    "checkmark.shield" -> Icons.Rounded.Security
    "gearshape", "gearshape.fill" -> Icons.Rounded.Settings
    "sun.max.fill" -> Icons.Rounded.LightMode
    "moon.fill" -> Icons.Rounded.DarkMode
    "circle.lefthalf.filled" -> Icons.Rounded.Contrast
    "magnifyingglass" -> Icons.Rounded.Search
    "xmark.circle.fill" -> Icons.Rounded.Cancel
    "xmark" -> Icons.Rounded.Close
    "arrow.clockwise" -> Icons.Rounded.Refresh
    "arrow.triangle.2.circlepath" -> Icons.Rounded.Sync
    "stop.fill" -> Icons.Rounded.Stop
    "chevron.left" -> Icons.Rounded.ArrowBackIosNew
    "chevron.right" -> Icons.Rounded.ChevronRight
    "pencil" -> Icons.Rounded.Edit
    "star", "star.fill" -> Icons.Rounded.Star
    "trash" -> Icons.Rounded.Delete
    "checkmark.seal", "checkmark.seal.fill" -> Icons.Rounded.Verified
    "checkmark.circle.fill" -> Icons.Rounded.CheckCircle
    "info.circle.fill" -> Icons.Rounded.Info
    "exclamationmark.triangle.fill" -> Icons.Rounded.Warning
    "exclamationmark.octagon.fill" -> Icons.Rounded.Report
    "questionmark.circle" -> Icons.Rounded.HelpOutline
    "questionmark.circle.fill" -> Icons.Rounded.Help
    "lock.fill", "lock.shield", "lock.shield.fill" -> Icons.Rounded.Lock
    "lock.open.fill" -> Icons.Rounded.LockOpen
    "location.slash.fill" -> Icons.Rounded.LocationOff
    "arrow.down" -> Icons.Rounded.ArrowDownward
    "arrow.up" -> Icons.Rounded.ArrowUpward
    "timer" -> Icons.Rounded.Timer
    "speedometer" -> Icons.Rounded.Speed
    "arrow.up.arrow.down" -> Icons.Rounded.SwapVert
    "number" -> Icons.Rounded.Numbers
    "network.badge.shield.half.filled" -> Icons.Rounded.Security
    "bell.badge", "bell.badge.fill" -> Icons.Rounded.Notifications
    "bell.slash" -> Icons.Rounded.NotificationsOff
    "person.crop.circle.badge.checkmark" -> Icons.Rounded.AccountCircle
    "hand.raised.fill" -> Icons.Rounded.PanTool
    "eye.slash" -> Icons.Rounded.VisibilityOff
    "puzzlepiece.extension" -> Icons.Rounded.Extension
    "sparkles" -> Icons.Rounded.AutoAwesome
    "moon.zzz" -> Icons.Rounded.Bedtime
    "iphone" -> Icons.Rounded.Smartphone
    "ipad" -> Icons.Rounded.Tablet
    "laptopcomputer" -> Icons.Rounded.Laptop
    "printer" -> Icons.Rounded.Print
    "tv" -> Icons.Rounded.Tv
    "hifispeaker" -> Icons.Rounded.Speaker
    "video" -> Icons.Rounded.Videocam
    "gamecontroller" -> Icons.Rounded.SportsEsports
    "externaldrive.connected.to.line.below" -> Icons.Rounded.Storage
    "lightbulb" -> Icons.Rounded.Lightbulb
    "applewatch" -> Icons.Rounded.Watch
    "headphones" -> Icons.Rounded.Headphones
    "airtag" -> Icons.Rounded.TrackChanges
    "car" -> Icons.Rounded.DirectionsCar
    "keyboard" -> Icons.Rounded.Keyboard
    "heart" -> Icons.Rounded.Favorite
    "cellularbars" -> Icons.Rounded.SignalCellularAlt
    "textformat.abc" -> Icons.Rounded.SortByAlpha
    "clock" -> Icons.Rounded.Schedule
    else -> Icons.Rounded.Circle
}

@Composable
fun PeekIcon(name: String, size: Dp = 18.dp, tint: Color = LocalPeekPalette.current.ink, modifier: Modifier = Modifier) {
    androidx.compose.material3.Icon(imageVector = iconFor(name), contentDescription = null, tint = tint, modifier = modifier.size(size))
}

@Composable
fun Modifier.glassCard(radius: Dp = 24.dp, padding: Dp = 16.dp): Modifier {
    val c = LocalPeekPalette.current
    val shape = RoundedCornerShape(radius)
    return this.fillMaxWidth()
        .shadow(12.dp, shape, clip = false, ambientColor = c.glassShadow, spotColor = c.glassShadow)
        .clip(shape).background(c.glassFill).border(1.dp, c.glassStroke, shape).padding(padding)
}

@Composable
fun Modifier.glassTile(radius: Dp = 18.dp): Modifier {
    val c = LocalPeekPalette.current
    val shape = RoundedCornerShape(radius)
    return this.clip(shape).background(c.glassFillSoft).border(1.dp, c.glassStroke, shape)
}

@Composable
fun PeekBackground() {
    val c = LocalPeekPalette.current
    Box(
        Modifier.fillMaxSize().background(c.backgroundBottom).then(
            Modifier.graphicsLayer {
                // A radial sage wash from the upper-left, drawn through the layer for a smooth, cheap backdrop.
            }
        )
    ) {
        Canvas(Modifier.fillMaxSize()) {
            drawRect(c.backgroundBottom)
            drawRect(
                brush = Brush.radialGradient(
                    colors = listOf(c.backgroundTop, c.backgroundBottom),
                    center = Offset(size.width * 0.10f, size.height * 0.20f),
                    radius = maxOf(size.width, size.height) * 1.15f
                )
            )
        }
    }
}

@Composable
fun PeekEyeMark(size: Dp = 40.dp, tint: Color = LocalPeekPalette.current.ink, modifier: Modifier = Modifier) {
    androidx.compose.foundation.Image(
        painter = painterResource(R.drawable.peek_eye_mark), contentDescription = null,
        colorFilter = ColorFilter.tint(tint), modifier = modifier.size(size)
    )
}

@Composable
fun PeekMarkTile(size: Dp = 64.dp) {
    val shape = RoundedCornerShape(size * 0.225f)
    Box(
        Modifier.size(size).shadow((size.value * 0.08f).dp, shape, clip = false, ambientColor = Color.Black.copy(alpha = .18f), spotColor = Color.Black.copy(alpha = .18f))
            .clip(shape).background(Brush.linearGradient(listOf(Color(0xFF20211F), Color(0xFF0A0A0A)))).border(1.dp, Color.White.copy(alpha = .14f), shape),
        contentAlignment = Alignment.Center
    ) { PeekEyeMark(size * 0.8f, Color.White) }
}

@Composable
fun PeekHeader(title: String, subtitle: String?, isDark: Boolean? = null, onToggleTheme: ((Boolean) -> Unit)? = null) {
    val c = LocalPeekPalette.current
    Row(
        Modifier.fillMaxWidth().height(64.dp).shadow(12.dp, RoundedCornerShape(24.dp), clip = false, ambientColor = Color.Black.copy(alpha = .18f), spotColor = Color.Black.copy(alpha = .18f))
            .clip(RoundedCornerShape(24.dp)).background(c.headerFill).border(1.dp, Color.White.copy(alpha = .15f), RoundedCornerShape(24.dp)).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            Modifier.size(34.dp).clip(CircleShape).background(Color.White.copy(alpha = .12f)).border(1.5.dp, Color.White.copy(alpha = .9f), CircleShape),
            contentAlignment = Alignment.Center
        ) { PeekEyeMark(24.dp, Color.White) }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.Center) {
            Text(title, style = peekStyle(21f, FontWeight.Bold), color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (!subtitle.isNullOrEmpty()) Text(subtitle, style = peekStyle(11.5f, FontWeight.Medium), color = Color.White.copy(alpha = .62f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(8.dp))
        if (isDark != null && onToggleTheme != null) PeekThemeToggle(isDark, onToggleTheme)
    }
}

@Composable
fun PeekThemeToggle(isDark: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        Modifier.clip(CircleShape).background(Color.White.copy(alpha = .12f)).border(1.dp, Color.White.copy(alpha = .18f), CircleShape).padding(3.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        for (dark in listOf(false, true)) {
            val selected = dark == isDark
            Box(
                Modifier.size(34.dp, 30.dp).clip(CircleShape).background(if (selected) Color.White else Color.Transparent)
                    .clickable { onChange(dark) },
                contentAlignment = Alignment.Center
            ) {
                PeekIcon(if (dark) "moon.fill" else "sun.max.fill", 14.dp, if (selected) Color(0xFF0A0A0A) else Color.White.copy(alpha = .7f))
            }
        }
    }
}

enum class PeekButtonKind { Primary, Glass }

@Composable
fun PeekButton(
    text: String, onClick: () -> Unit, modifier: Modifier = Modifier, kind: PeekButtonKind = PeekButtonKind.Primary,
    compact: Boolean = false, tint: Color? = null, enabled: Boolean = true, icon: String? = null
) {
    val c = LocalPeekPalette.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.97f else 1f, tween(160), label = "buttonScale")
    val bg = if (kind == PeekButtonKind.Primary) (tint ?: c.buttonFill).copy(alpha = if (enabled) 1f else 0.35f) else c.glassFillSoft
    val fg = if (kind == PeekButtonKind.Primary) c.buttonInk else (tint ?: c.ink)
    val shape = CircleShape
    Row(
        modifier.scale(scale).graphicsLayer { alpha = if (enabled && !pressed) 1f else if (enabled) 0.82f else 0.55f }
            .height(if (compact) 40.dp else 52.dp).clip(shape).background(bg)
            .then(if (kind == PeekButtonKind.Glass) Modifier.border(1.dp, c.glassStroke, shape) else Modifier)
            .clickable(interactionSource = interaction, indication = null, enabled = enabled, onClick = onClick)
            .padding(horizontal = if (compact) 18.dp else 24.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center
    ) {
        if (icon != null) { PeekIcon(icon, if (compact) 15.dp else 17.dp, fg); Spacer(Modifier.width(6.dp)) }
        Text(text, style = peekStyle(if (compact) 14f else 16f, FontWeight.SemiBold), color = fg, maxLines = 1)
    }
}

@Composable
fun PeekGlassIconButton(icon: String, onClick: () -> Unit, modifier: Modifier = Modifier, tint: Color? = null, size: Dp = 38.dp, iconSize: Dp = 15.dp, enabled: Boolean = true) {
    val c = LocalPeekPalette.current
    Box(
        modifier.size(size).clip(CircleShape).background(c.glassFillSoft).border(1.dp, c.glassStroke, CircleShape)
            .clickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center
    ) { PeekIcon(icon, iconSize, (tint ?: c.ink).copy(alpha = if (enabled) 1f else .45f)) }
}

@Composable
fun SectionTitle(text: String, trailing: String? = null, modifier: Modifier = Modifier) {
    val c = LocalPeekPalette.current
    Row(modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(text.uppercase(), style = peekStyle(11.5f, FontWeight.Bold).copy(letterSpacing = 0.9.sp), color = c.inkSecondary, modifier = Modifier.weight(1f))
        if (trailing != null) Text(trailing, style = peekStyle(11.5f, FontWeight.Medium), color = c.inkTertiary, textAlign = TextAlign.End)
    }
}

@Composable
fun Pill(text: String, color: Color = LocalPeekPalette.current.inkSecondary, background: Color? = null, symbol: String? = null, modifier: Modifier = Modifier) {
    Row(
        modifier.clip(CircleShape).background(background ?: color.copy(alpha = .13f)).padding(horizontal = 8.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        if (symbol != null) PeekIcon(symbol, 10.dp, color)
        Text(text, style = peekStyle(11f, FontWeight.SemiBold), color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
fun BadgeDot(text: String, color: Color, background: Color, modifier: Modifier = Modifier) {
    Text(
        text, style = peekStyle(10.5f, FontWeight.SemiBold), color = color, maxLines = 1,
        modifier = modifier.clip(CircleShape).background(background).padding(horizontal = 6.dp, vertical = 2.5.dp)
    )
}

@Composable
fun InfoRow(label: String, value: String, mono: Boolean = false, valueColor: Color? = null, labelWidth: Dp = 108.dp) {
    val c = LocalPeekPalette.current
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.Top) {
        Text(label, style = peekStyle(13.5f, FontWeight.SemiBold), color = c.inkSecondary, modifier = Modifier.width(labelWidth).padding(end = 8.dp))
        SelectionContainer(Modifier.weight(1f)) {
            Text(
                value, style = if (mono) TextStyleMono else peekStyle(14f, FontWeight.Medium),
                color = valueColor ?: c.ink
            )
        }
    }
}

val TextStyleMono = androidx.compose.ui.text.TextStyle(fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Medium, fontSize = 13.5.sp, lineHeight = 18.sp)
val TextStyleMonoSmall = androidx.compose.ui.text.TextStyle(fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Normal, fontSize = 11.sp, lineHeight = 15.sp)

@Composable
fun ThinDivider() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(LocalPeekPalette.current.hairline))
}

@Composable
fun KindIcon(symbol: String, size: Dp = 44.dp, tint: Color = LocalPeekPalette.current.tileInk, background: Color = LocalPeekPalette.current.tileFill) {
    Box(Modifier.size(size).clip(RoundedCornerShape(size * 0.3f)).background(background), contentAlignment = Alignment.Center) {
        PeekIcon(symbol, size * 0.43f, tint)
    }
}

@Composable
fun SignalBars(bars: Int, tint: Color? = null, height: Dp = 16.dp) {
    val c = LocalPeekPalette.current
    val fill = tint ?: signalColor(c, bars)
    Row(Modifier.height(height), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        for (index in 0 until 4) {
            Box(Modifier.width(height * 0.2f).height(height * (0.35f + 0.217f * index)).clip(CircleShape).background(if (index < bars) fill else c.ink.copy(alpha = .14f)))
        }
    }
}

@Composable
fun ScoreGauge(score: Int, modifier: Modifier = Modifier) {
    val c = LocalPeekPalette.current
    BoxWithConstraints(modifier.fillMaxWidth().height(14.dp).clip(CircleShape).background(c.ink.copy(alpha = .08f))) {
        val fraction = (score.coerceIn(0, 100)) / 100f
        Box(
            Modifier.align(Alignment.CenterStart).height(14.dp).width(maxOf(10.dp, maxWidth * fraction)).clip(CircleShape)
                .background(Brush.horizontalGradient(listOf(Color(0xFFE0A100), Color(0xFF9BC53D), c.accent)))
        ) {
            Box(Modifier.align(Alignment.TopCenter).fillMaxWidth().height(4.dp).padding(horizontal = 6.dp).offset(y = (-7).dp).clip(CircleShape).background(Color.White.copy(alpha = .35f)))
        }
    }
}

@Composable
fun CircularGauge(fraction: Float, tint: Color, lineWidth: Dp = 9.dp, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit = {}) {
    val c = LocalPeekPalette.current
    val animated by animateFloatAsState(fraction.coerceIn(0f, 1f), tween(350), label = "gauge")
    Box(modifier, contentAlignment = Alignment.Center) {
        Canvas(Modifier.matchParentSize()) {
            val style = Stroke(width = lineWidth.toPx(), cap = StrokeCap.Round)
            drawArc(c.ink.copy(alpha = .08f), -90f, 360f, false, style = style)
            drawArc(tint, -90f, maxOf(7.2f, 360f * animated), false, style = style)
        }
        content()
    }
}

@Composable
fun EmptyStateView(symbol: String, title: String, message: String, actionTitle: String? = null, onAction: (() -> Unit)? = null, modifier: Modifier = Modifier) {
    val c = LocalPeekPalette.current
    Column(modifier.glassCard().padding(vertical = 10.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        KindIcon(symbol, 58.dp)
        Text(title, style = peekStyle(18f, FontWeight.Bold), color = c.ink, textAlign = TextAlign.Center)
        Text(message, style = peekStyle(14f, FontWeight.Normal), color = c.inkSecondary, textAlign = TextAlign.Center, modifier = Modifier.padding(horizontal = 8.dp))
        if (actionTitle != null && onAction != null) {
            PeekButton(actionTitle, onAction, compact = true, modifier = Modifier.padding(top = 4.dp))
        }
    }
}

@Composable
fun StatTile(value: String, label: String, tint: Color? = null, modifier: Modifier = Modifier, dense: Boolean = false) {
    val c = LocalPeekPalette.current
    Column(modifier.glassTile(20.dp).padding(horizontal = if (dense) 11.dp else 14.dp, vertical = 12.dp)) {
        Text(value, style = peekStyle(24f, FontWeight.ExtraBold), color = tint ?: c.ink, maxLines = 1)
        Text(label, style = peekStyle(if (dense) 9.5f else 11.5f, FontWeight.Medium), color = c.inkSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis, softWrap = false)
    }
}

@Composable
fun PeekToast(text: String, modifier: Modifier = Modifier) {
    Row(
        modifier.clip(CircleShape).background(Color(0xFF0A0A0A).copy(alpha = .94f)).padding(horizontal = 16.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        PeekIcon("checkmark.circle.fill", 17.dp, Color(0xFF3DD06E))
        Text(text, style = peekStyle(13.5f, FontWeight.SemiBold), color = Color.White, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
fun SearchField(value: String, onValueChange: (String) -> Unit, placeholder: String, modifier: Modifier = Modifier) {
    val c = LocalPeekPalette.current
    val focus = LocalFocusManager.current
    Row(
        modifier.fillMaxWidth().height(44.dp).glassTile(20.dp).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        PeekIcon("magnifyingglass", 15.dp, c.inkTertiary)
        BasicTextField(
            value = value, onValueChange = onValueChange, singleLine = true, modifier = Modifier.weight(1f),
            textStyle = peekStyle(14f, FontWeight.Medium).copy(color = c.ink),
            cursorBrush = SolidColor(c.accent),
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { focus.clearFocus() }),
            decorationBox = { inner ->
                Box(contentAlignment = Alignment.CenterStart) {
                    if (value.isEmpty()) Text(placeholder, style = peekStyle(14f, FontWeight.Medium), color = c.inkTertiary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    inner()
                }
            }
        )
        if (value.isNotEmpty()) {
            Box(Modifier.clickable { onValueChange("") }.padding(3.dp)) { PeekIcon("xmark.circle.fill", 17.dp, c.inkFaint) }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun FlowChips(content: @Composable () -> Unit) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { content() }
}

@Composable
fun FilterChip(text: String, count: Int, selected: Boolean, showCount: Boolean = true, onClick: () -> Unit) {
    val c = LocalPeekPalette.current
    val shape = CircleShape
    Row(
        Modifier.height(36.dp).clip(shape).background(if (selected) c.buttonFill else c.glassFillSoft)
            .then(if (selected) Modifier else Modifier.border(1.dp, c.glassStroke, shape)).clickable(onClick = onClick).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        Text(text, style = peekStyle(13f, FontWeight.SemiBold), color = if (selected) c.buttonInk else c.inkSecondary, maxLines = 1)
        if (showCount && count > 0) {
            Text(
                count.toString(), style = peekStyle(11f, FontWeight.Bold), color = if (selected) c.buttonInk else c.inkSecondary,
                modifier = Modifier.clip(CircleShape).background(if (selected) c.buttonInk.copy(alpha = .2f) else c.ink.copy(alpha = .08f)).padding(horizontal = 5.dp, vertical = 1.dp)
            )
        }
    }
}

@Composable
fun RadarRings(symbol: String, modifier: Modifier = Modifier, size: Dp = 46.dp, durationMs: Int = 1600) {
    val c = LocalPeekPalette.current
    val transition = rememberInfiniteTransition(label = "radar")
    val first by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(durationMs, easing = LinearEasing), RepeatMode.Restart), label = "radar1")
    val second by transition.animateFloat(0f, 1f, infiniteRepeatable(tween(durationMs, easing = LinearEasing), RepeatMode.Restart, StartOffset(durationMs / 2)), label = "radar2")
    Box(modifier.size(size), contentAlignment = Alignment.Center) {
        Canvas(Modifier.matchParentSize()) {
            val radius = this.size.minDimension / 2f
            drawCircle(c.accentSoft)
            for (p in listOf(first, second)) {
                drawCircle(c.accent.copy(alpha = (1f - p) * .55f), radius = radius * (0.45f + 0.55f * p), style = Stroke(width = 2.dp.toPx()))
            }
        }
        PeekIcon(symbol, size * 0.4f, c.accent)
    }
}

/** Small line + gradient area chart, matching the signal cards on iOS. */
@Composable
fun SignalChart(values: List<Float>, low: Float, high: Float, height: Dp, modifier: Modifier = Modifier) {
    val c = LocalPeekPalette.current
    if (values.isEmpty()) return
    val range = (high - low).coerceAtLeast(1f)
    Row(modifier.fillMaxWidth().height(height), verticalAlignment = Alignment.Top) {
        Column(Modifier.width(32.dp).fillMaxHeight().padding(vertical = 1.dp), verticalArrangement = Arrangement.SpaceBetween) {
            for (label in listOf(high, (low + high) / 2f, low)) {
                Text("${label.toInt()}", style = peekStyle(10f, FontWeight.Medium), color = c.inkTertiary, maxLines = 1)
            }
        }
        Canvas(Modifier.weight(1f).fillMaxHeight().padding(vertical = 2.dp)) {
            val w = size.width
            val h = size.height
            for (i in 0..2) {
                val y = h * i / 2f
                drawLine(c.ink.copy(alpha = .08f), Offset(0f, y), Offset(w, y), strokeWidth = 1.dp.toPx())
            }
            val points = values.mapIndexed { index, value ->
                val x = if (values.size == 1) w / 2f else w * index / (values.size - 1).toFloat()
                val y = h * (1f - ((value - low) / range).coerceIn(0f, 1f))
                Offset(x, y)
            }
            val line = Path()
            line.moveTo(points.first().x, points.first().y)
            for (i in 1 until points.size) {
                val prev = points[i - 1]
                val cur = points[i]
                val midX = (prev.x + cur.x) / 2f
                line.cubicTo(midX, prev.y, midX, cur.y, cur.x, cur.y)
            }
            val area = Path().apply {
                addPath(line)
                lineTo(points.last().x, h)
                lineTo(points.first().x, h)
                close()
            }
            drawPath(area, Brush.verticalGradient(listOf(c.accent.copy(alpha = .35f), c.accent.copy(alpha = .02f)), startY = 0f, endY = h))
            drawPath(line, c.accent, style = Stroke(width = 2.2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }
}

/** Circular arc drawn directly with Canvas, for small custom indicators. */
@Composable
fun ArcIndicator(fraction: Float, tint: Color, lineWidth: Dp = 6.dp, modifier: Modifier = Modifier) {
    val c = LocalPeekPalette.current
    val animated by animateFloatAsState(fraction.coerceIn(0f, 1f), tween(350), label = "arc")
    Canvas(modifier) {
        val style = Stroke(width = lineWidth.toPx(), cap = StrokeCap.Round)
        drawArc(c.ink.copy(alpha = .08f), -90f, 360f, false, style = style)
        drawArc(tint, -90f, maxOf(4f, 360f * animated), false, style = style)
    }
}
