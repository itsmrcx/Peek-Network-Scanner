import SwiftUI
import UIKit

// MARK: - Colours

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// Adapts between light and dark appearance.
    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        adaptive(light: light, lightAlpha: 1, dark: dark, darkAlpha: 1)
    }

    /// Adapts both the colour and its opacity between light and dark appearance.
    static func adaptive(light: UInt32, lightAlpha: Double, dark: UInt32, darkAlpha: Double) -> Color {
        Color(UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let hex = isDark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: isDark ? darkAlpha : lightAlpha
            )
        })
    }
}

/// The visual language of peekmyip.com translated to iOS: a soft sage-grey radial backdrop,
/// frosted white glass cards with generous continuous corners, near-black ink, black pill
/// buttons and black rounded-square icon tiles. Dark mode is the same language in charcoal.
enum PeekColors {
    // Page backdrop: the site's sage radial wash, a step deeper in white mode so white cards and
    // dark labels separate clearly instead of blending into the background.
    static let backgroundTop = Color.adaptive(light: 0xDCE2DE, dark: 0x1C231F)
    static let backgroundBottom = Color.adaptive(light: 0xB9C3BD, dark: 0x0C100E)

    // Ink
    static let ink = Color.adaptive(light: 0x0A0A0A, dark: 0xF4F5F3)
    static let inkSecondary = Color.adaptive(light: 0x18231D, dark: 0xC9D0CB)
    static let inkTertiary = Color.adaptive(light: 0x3D4A43, dark: 0x93A09A)
    static let inkFaint = Color.adaptive(light: 0x58655E, dark: 0x66716C)

    // Brand green (site accent #1a8f3c / #27ae60)
    static let accent = Color.adaptive(light: 0x137A32, dark: 0x3DD06E)
    static let accentBright = Color.adaptive(light: 0x27AE60, dark: 0x52DF82)
    static let accentSoft = Color.adaptive(light: 0xCFE9D9, dark: 0x14331F)
    static let onAccent = Color.adaptive(light: 0xFFFFFF, dark: 0x05140A)

    // Status colours: slightly deeper text and tinted fills keep pills readable on white cards.
    static let danger = Color.adaptive(light: 0xA82A20, dark: 0xFF6B5E)
    static let dangerSoft = Color.adaptive(light: 0xF7D9D5, dark: 0x3A1B18)
    static let warning = Color.adaptive(light: 0x864B00, dark: 0xFFB547)
    static let warningSoft = Color.adaptive(light: 0xF7E4C2, dark: 0x3A2A12)
    static let info = Color.adaptive(light: 0x225F9F, dark: 0x6FB2F5)
    static let infoSoft = Color.adaptive(light: 0xD5E5F5, dark: 0x16283B)
    static let neutralSoft = Color.adaptive(light: 0xD1DAD4, dark: 0x2A332E)
    static let favorite = Color.adaptive(light: 0x855B00, dark: 0xFFC857)
    static let favoriteSoft = Color.adaptive(light: 0xF7E3A8, dark: 0x3A2C10)
    static let hairline = Color.adaptive(light: 0x0A0A0A, lightAlpha: 0.14, dark: 0xFFFFFF, darkAlpha: 0.10)

    // Glass surfaces. White mode uses a much more solid white fill, a bright rim and a firmer
    // shadow so each card lifts off the sage backdrop; tiles are a touch cooler than the cards.
    // Dark mode keeps the softly translucent glass the user already liked.
    static let glassFill = Color.adaptive(light: 0xFFFFFF, lightAlpha: 0.84, dark: 0xFFFFFF, darkAlpha: 0.075)
    static let glassFillSoft = Color.adaptive(light: 0xF3F6F3, lightAlpha: 0.94, dark: 0xFFFFFF, darkAlpha: 0.055)
    static let glassStroke = Color.adaptive(light: 0xFFFFFF, lightAlpha: 0.96, dark: 0xFFFFFF, darkAlpha: 0.14)
    static let glassShadow = Color.adaptive(light: 0x000000, lightAlpha: 0.22, dark: 0x000000, darkAlpha: 0.45)
    static let glassContactShadow = Color.adaptive(light: 0x000000, lightAlpha: 0.10, dark: 0x000000, darkAlpha: 0.0)

    // Monochrome controls: black pill / black rounded-square tile in white mode,
    // inverted to paper-white in dark mode so every control stays legible.
    static let buttonFill = Color.adaptive(light: 0x0A0A0A, dark: 0xF2F3F1)
    static let buttonInk = Color.adaptive(light: 0xFFFFFF, dark: 0x0A0A0A)
    static let tileFill = Color.adaptive(light: 0x0A0A0A, dark: 0xF2F3F1)
    static let tileInk = Color.adaptive(light: 0xFFFFFF, dark: 0x0A0A0A)

    // Near-black header bar (site: rgba(0,0,0,0.85), border rgba(255,255,255,0.15)).
    static let headerFill = Color.adaptive(light: 0x050505, dark: 0x030504)
    static let headerStroke = Color.white.opacity(0.15)
    static let headerInk = Color.white
    static let headerMuted = Color.white.opacity(0.62)
    static let headerControlFill = Color.white.opacity(0.12)

    static func risk(_ level: RiskLevel) -> Color {
        switch level {
        case .critical: return danger
        case .high: return Color.adaptive(light: 0xC2410C, dark: 0xFF8A4C)
        case .medium: return warning
        case .low: return info
        case .info: return inkTertiary
        }
    }

    static func riskSoft(_ level: RiskLevel) -> Color {
        switch level {
        case .critical: return dangerSoft
        case .high: return Color.adaptive(light: 0xFCE9DD, dark: 0x3A2416)
        case .medium: return warningSoft
        case .low: return infoSoft
        case .info: return neutralSoft
        }
    }

    static func severity(_ severity: AuditSeverity) -> Color {
        switch severity {
        case .critical: return danger
        case .warning: return Color.adaptive(light: 0xC2410C, dark: 0xFF8A4C)
        case .notice: return warning
        case .info: return info
        case .good: return accent
        }
    }

    static func scoreColor(_ score: Int) -> Color {
        if score >= 90 { return accent }
        if score >= 75 { return Color.adaptive(light: 0x6FA32B, dark: 0x9BD05A) }
        if score >= 50 { return warning }
        return danger
    }

    static func signal(_ bars: Int) -> Color {
        switch bars {
        case 4: return accent
        case 3: return Color.adaptive(light: 0x6FA32B, dark: 0x9BD05A)
        case 2: return warning
        default: return danger
        }
    }
}

// MARK: - Typography

extension Font {
    /// Inter with a system fallback. PostScript names match the bundled static TTFs.
    static func peek(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .black: name = "Inter-Black"
        case .heavy, .bold: name = "Inter-Bold"
        case .semibold: name = "Inter-SemiBold"
        case .medium: name = "Inter-Medium"
        case .light, .thin, .ultraLight: name = "Inter-Regular"
        default: name = "Inter-Regular"
        }
        return Font.custom(name, fixedSize: size)
    }
}

extension Font.Weight {
    /// Alias used by several screens for the heaviest Inter weight. SwiftUI has no `.extrabold` member.
    static let extrabold: Font.Weight = .heavy
}

extension View {
    /// Frosted white glass card in the style of the reference site: 24 pt continuous corners,
    /// a translucent white fill, a fine white rim and a soft shadow (0 12px 32px rgba(0,0,0,0.08)).
    func glassCard(radius: CGFloat = 24, padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(PeekColors.glassFill)
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(PeekColors.glassStroke, lineWidth: 1)
            )
            .shadow(color: PeekColors.glassShadow, radius: 16, x: 0, y: 9)
            .shadow(color: PeekColors.glassContactShadow, radius: 2, x: 0, y: 1)
    }

    /// Compact glass surface for tiles, chips and fields inside or beside cards.
    func glassTile(radius: CGFloat = 18) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(PeekColors.glassFillSoft)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(PeekColors.glassStroke, lineWidth: 1)
            )
    }

    func glassCardCompact(radius: CGFloat = 20, padding: CGFloat = 12) -> some View {
        glassCard(radius: radius, padding: padding)
    }
}

// MARK: - Background

/// Soft sage-grey radial wash from the top-left, matching the site's
/// `radial-gradient(circle at 10% 20%, #e2e6e3, #cdd2cf)`.
struct PeekBackground: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                PeekColors.backgroundBottom
                RadialGradient(
                    colors: [PeekColors.backgroundTop, PeekColors.backgroundBottom],
                    center: UnitPoint(x: 0.1, y: 0.2),
                    startRadius: 0,
                    endRadius: max(proxy.size.width, proxy.size.height) * 1.15
                )
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Button styles

struct PeekPrimaryButtonStyle: ButtonStyle {
    var color: Color = PeekColors.buttonFill
    var foreground: Color = PeekColors.buttonInk
    var compact: Bool = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.peek(compact ? 14 : 16, .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, compact ? 18 : 24)
            .frame(height: compact ? 40 : 52)
            .background(Capsule(style: .continuous).fill(color.opacity(enabled ? 1 : 0.35)))
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct PeekGlassButtonStyle: ButtonStyle {
    var tint: Color = PeekColors.ink
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.peek(compact ? 13 : 15, .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, compact ? 14 : 18)
            .frame(height: compact ? 38 : 48)
            .background(
                Capsule(style: .continuous)
                    .fill(PeekColors.glassFillSoft)
            )
            .overlay(Capsule(style: .continuous).strokeBorder(PeekColors.glassStroke, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct PeekPressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}
