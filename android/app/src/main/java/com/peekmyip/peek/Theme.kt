package com.peekmyip.peek

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

data class PeekPalette(
    val dark: Boolean,
    val backgroundTop: Color,
    val backgroundBottom: Color,
    val ink: Color,
    val inkSecondary: Color,
    val inkTertiary: Color,
    val inkFaint: Color,
    val accent: Color,
    val accentBright: Color,
    val accentSoft: Color,
    val onAccent: Color,
    val danger: Color,
    val dangerSoft: Color,
    val warning: Color,
    val warningSoft: Color,
    val info: Color,
    val infoSoft: Color,
    val neutralSoft: Color,
    val favorite: Color,
    val favoriteSoft: Color,
    val hairline: Color,
    val glassFill: Color,
    val glassFillSoft: Color,
    val glassStroke: Color,
    val glassShadow: Color,
    val buttonFill: Color,
    val buttonInk: Color,
    val tileFill: Color,
    val tileInk: Color,
    val headerFill: Color,
    val high: Color,
    val highSoft: Color,
    val fairGreen: Color
)

val LightPeekPalette = PeekPalette(
    dark = false,
    backgroundTop = Color(0xFFDCE2DE), backgroundBottom = Color(0xFFB9C3BD),
    ink = Color(0xFF0A0A0A), inkSecondary = Color(0xFF18231D), inkTertiary = Color(0xFF3D4A43), inkFaint = Color(0xFF58655E),
    accent = Color(0xFF137A32), accentBright = Color(0xFF27AE60), accentSoft = Color(0xFFCFE9D9), onAccent = Color.White,
    danger = Color(0xFFA82A20), dangerSoft = Color(0xFFF7D9D5), warning = Color(0xFF864B00), warningSoft = Color(0xFFF7E4C2),
    info = Color(0xFF225F9F), infoSoft = Color(0xFFD5E5F5), neutralSoft = Color(0xFFD1DAD4),
    favorite = Color(0xFF855B00), favoriteSoft = Color(0xFFF7E3A8), hairline = Color(0x240A0A0A),
    glassFill = Color(0xD6FFFFFF), glassFillSoft = Color(0xF0F3F6F3), glassStroke = Color(0xF5FFFFFF), glassShadow = Color(0x38000000),
    buttonFill = Color(0xFF0A0A0A), buttonInk = Color.White, tileFill = Color(0xFF0A0A0A), tileInk = Color.White,
    headerFill = Color(0xFF050505), high = Color(0xFFC2410C), highSoft = Color(0xFFFCE9DD), fairGreen = Color(0xFF6FA32B)
)

val DarkPeekPalette = PeekPalette(
    dark = true,
    backgroundTop = Color(0xFF1C231F), backgroundBottom = Color(0xFF0C100E),
    ink = Color(0xFFF4F5F3), inkSecondary = Color(0xFFC9D0CB), inkTertiary = Color(0xFF93A09A), inkFaint = Color(0xFF66716C),
    accent = Color(0xFF3DD06E), accentBright = Color(0xFF52DF82), accentSoft = Color(0xFF14331F), onAccent = Color(0xFF05140A),
    danger = Color(0xFFFF6B5E), dangerSoft = Color(0xFF3A1B18), warning = Color(0xFFFFB547), warningSoft = Color(0xFF3A2A12),
    info = Color(0xFF6FB2F5), infoSoft = Color(0xFF16283B), neutralSoft = Color(0xFF2A332E),
    favorite = Color(0xFFFFC857), favoriteSoft = Color(0xFF3A2C10), hairline = Color(0x1AFFFFFF),
    glassFill = Color(0x13FFFFFF), glassFillSoft = Color(0x0EFFFFFF), glassStroke = Color(0x24FFFFFF), glassShadow = Color(0x73000000),
    buttonFill = Color(0xFFF2F3F1), buttonInk = Color(0xFF0A0A0A), tileFill = Color(0xFFF2F3F1), tileInk = Color(0xFF0A0A0A),
    headerFill = Color(0xFF030504), high = Color(0xFFFF8A4C), highSoft = Color(0xFF3A2416), fairGreen = Color(0xFF9BD05A)
)

val LocalPeekPalette = staticCompositionLocalOf { LightPeekPalette }

val InterFamily = FontFamily(
    Font(R.font.inter_regular, FontWeight.Normal),
    Font(R.font.inter_medium, FontWeight.Medium),
    Font(R.font.inter_semibold, FontWeight.SemiBold),
    Font(R.font.inter_bold, FontWeight.Bold),
    Font(R.font.inter_extrabold, FontWeight.ExtraBold),
    Font(R.font.inter_black, FontWeight.Black)
)

fun peekStyle(size: Float, weight: FontWeight = FontWeight.Normal): TextStyle = TextStyle(
    fontFamily = InterFamily,
    fontWeight = weight,
    fontSize = size.sp,
    lineHeight = (size * 1.24f).sp
)

fun riskColor(c: PeekPalette, level: RiskLevel): Color = when (level) {
    RiskLevel.critical -> c.danger
    RiskLevel.high -> c.high
    RiskLevel.medium -> c.warning
    RiskLevel.low -> c.info
    RiskLevel.info -> c.inkTertiary
}

fun riskSoft(c: PeekPalette, level: RiskLevel): Color = when (level) {
    RiskLevel.critical -> c.dangerSoft
    RiskLevel.high -> c.highSoft
    RiskLevel.medium -> c.warningSoft
    RiskLevel.low -> c.infoSoft
    RiskLevel.info -> c.neutralSoft
}

fun severityColor(c: PeekPalette, s: AuditSeverity): Color = when (s) {
    AuditSeverity.critical -> c.danger
    AuditSeverity.warning -> c.high
    AuditSeverity.notice -> c.warning
    AuditSeverity.info -> c.info
    AuditSeverity.good -> c.accent
}

fun scoreColor(c: PeekPalette, score: Int): Color = when {
    score >= 90 -> c.accent
    score >= 75 -> c.fairGreen
    score >= 50 -> c.warning
    else -> c.danger
}

fun signalColor(c: PeekPalette, bars: Int): Color = when (bars) {
    4 -> c.accent
    3 -> c.fairGreen
    2 -> c.warning
    else -> c.danger
}

@Composable
fun PeekTheme(isDark: Boolean, content: @Composable () -> Unit) {
    val palette = if (isDark) DarkPeekPalette else LightPeekPalette
    val scheme = if (isDark) darkColorScheme(
        primary = palette.accent, onPrimary = palette.onAccent, background = palette.backgroundBottom,
        surface = palette.backgroundTop, onBackground = palette.ink, onSurface = palette.ink,
        surfaceVariant = palette.neutralSoft, onSurfaceVariant = palette.inkSecondary, outline = palette.inkTertiary,
        error = palette.danger, onError = Color.White
    ) else lightColorScheme(
        primary = palette.accent, onPrimary = palette.onAccent, background = palette.backgroundBottom,
        surface = palette.backgroundTop, onBackground = palette.ink, onSurface = palette.ink,
        surfaceVariant = palette.neutralSoft, onSurfaceVariant = palette.inkSecondary, outline = palette.inkTertiary,
        error = palette.danger, onError = Color.White
    )
    CompositionLocalProvider(LocalPeekPalette provides palette) {
        MaterialTheme(colorScheme = scheme, typography = Typography(), content = content)
    }
}

@Composable
fun defaultIsDark(): Boolean = isSystemInDarkTheme()
