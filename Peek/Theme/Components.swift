import SwiftUI
import UIKit

// MARK: - Brand mark

/// The eye-with-location-pin mark from peekmyip.com (the owner's own logo), tinted to match the
/// surface behind it. Kept as a crisp 3x template image from the site artwork so the small header
/// badge, Settings title and About tile all show the same eye.
struct PeekEyeMark: View {
    var size: CGFloat = 40
    var tint: Color = PeekColors.ink

    var body: some View {
        Group {
            if let image = UIImage(named: "PeekEyeMark") {
                Image(uiImage: image.withRenderingMode(.alwaysTemplate))
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "eye.fill")
                    .resizable()
                    .scaledToFit()
            }
        }
        .foregroundStyle(tint)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// App mark tile used on About: near-black rounded square with the white eye, like the site header.
struct PeekMarkTile: View {
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x20211F), Color(hex: 0x0A0A0A)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            PeekEyeMark(size: size * 0.8, tint: .white)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.18), radius: size * 0.08, x: 0, y: size * 0.04)
    }
}

// MARK: - Header

/// Near-black rounded header bar with the brand mark in a white ring (like the site header),
/// the screen title, an optional subtitle and a trailing control such as the appearance switch.
struct PeekHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(PeekColors.headerControlFill)
                Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
                PeekEyeMark(size: 25, tint: .white)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.peek(21, .bold))
                    .foregroundStyle(PeekColors.headerInk)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.peek(11.5, .medium))
                        .foregroundStyle(PeekColors.headerMuted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 14)
        .frame(height: 64)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(PeekColors.headerFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(PeekColors.headerStroke, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 14, x: 0, y: 8)
    }
}

extension PeekHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle, trailing: { EmptyView() })
    }
}

// MARK: - Appearance controls

/// Two-part sun / moon switch shown top-right on every main screen. Sits on the dark header:
/// the active half is a white capsule with a near-black glyph, the other half stays translucent.
struct PeekThemeToggle: View {
    @EnvironmentObject private var theme: ThemeController

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ThemeController.Mode.allCases) { mode in
                let selected = theme.mode == mode
                Button {
                    theme.set(mode)
                } label: {
                    Image(systemName: mode.symbol)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(selected ? Color(hex: 0x0A0A0A) : Color.white.opacity(0.7))
                        .frame(width: 34, height: 30)
                        .background {
                            if selected {
                                Capsule(style: .continuous)
                                    .fill(Color.white)
                                    .matchedGeometryEffect(id: "appearance", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode == .light ? "White mode" : "Dark mode")
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(PeekColors.headerControlFill))
        .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: theme.mode)
    }

    @Namespace private var namespace
}

/// Wide white / dark picker used inside the Settings sheet.
struct PeekAppearancePicker: View {
    @EnvironmentObject private var theme: ThemeController

    var body: some View {
        HStack(spacing: 6) {
            ForEach(ThemeController.Mode.allCases) { mode in
                let selected = theme.mode == mode
                Button {
                    theme.set(mode)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: mode.symbol)
                            .font(.system(size: 13, weight: .bold))
                        Text(mode.title)
                            .font(.peek(14, .semibold))
                    }
                    .foregroundStyle(selected ? PeekColors.buttonInk : PeekColors.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(Capsule(style: .continuous).fill(selected ? PeekColors.buttonFill : Color.clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode == .light ? "White mode" : "Dark mode")
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(5)
        .background(Capsule(style: .continuous).fill(PeekColors.glassFillSoft))
        .overlay(Capsule(style: .continuous).strokeBorder(PeekColors.glassStroke, lineWidth: 1))
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: theme.mode)
    }
}

// MARK: - Small building blocks

struct SectionTitle: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text.uppercased())
                .font(.peek(11.5, .bold))
                .tracking(0.9)
                .foregroundStyle(PeekColors.inkSecondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.peek(11.5, .medium))
                    .foregroundStyle(PeekColors.inkTertiary)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// Soft coloured capsule used for statuses such as "New", "Trusted", "Open port".
struct Pill: View {
    let text: String
    var color: Color = PeekColors.inkSecondary
    var background: Color? = nil
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 9, weight: .bold))
            }
            Text(text).font(.peek(11, .semibold)).lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule(style: .continuous).fill(background ?? color.opacity(0.13)))
    }
}

/// A single label/value line inside a details card.
struct InfoRow: View {
    let label: String
    let value: String
    var mono: Bool = false
    var valueColor: Color = PeekColors.ink
    var copyable: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.peek(13.5, .semibold))
                .foregroundStyle(PeekColors.inkSecondary)
                .frame(width: 108, alignment: .leading)
            Text(value)
                .font(mono ? .system(size: 13.5, weight: .medium, design: .monospaced) : .peek(14, .medium))
                .foregroundStyle(valueColor)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }
}

struct ThinDivider: View {
    var body: some View {
        Rectangle()
            .fill(PeekColors.hairline)
            .frame(height: 1)
    }
}

/// Black rounded-square icon tile with a white glyph, like the site's resource icons.
/// Pass a custom tint/background only when colour carries a status meaning.
struct KindIcon: View {
    let symbol: String
    var tint: Color = PeekColors.tileInk
    var background: Color = PeekColors.tileFill
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(background)
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: size, height: size)
    }
}

/// Four rising bars. `filled` of them are coloured, the rest faint.
struct SignalBars: View {
    let bars: Int
    var tint: Color? = nil
    var height: CGFloat = 16

    var body: some View {
        HStack(alignment: .bottom, spacing: 2.5) {
            ForEach(0..<4, id: \.self) { index in
                Capsule()
                    .fill(index < bars ? (tint ?? PeekColors.signal(bars)) : PeekColors.ink.opacity(0.14))
                    .frame(width: height * 0.2, height: height * (0.35 + 0.217 * CGFloat(index)))
            }
        }
        .frame(height: height, alignment: .bottom)
        .accessibilityLabel("Signal \(bars) of 4")
    }
}

/// Wide rounded gauge used by the security score and speed test.
struct ScoreGauge: View {
    let score: Int

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(PeekColors.ink.opacity(0.08))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xE0A100), Color(hex: 0x9BC53D), PeekColors.accent],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(10, proxy.size.width * CGFloat(max(0, min(100, score))) / 100))
                Capsule().fill(Color.white.opacity(0.35)).frame(height: 4).padding(.horizontal, 6).offset(y: -7)
            }
        }
        .frame(height: 14)
    }
}

/// Circular progress used while a BLE device RSSI is shown.
struct CircularGauge: View {
    let fraction: Double
    let tint: Color
    var lineWidth: CGFloat = 9

    var body: some View {
        ZStack {
            Circle().stroke(PeekColors.ink.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.02, min(1, fraction)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

/// Friendly placeholder for empty lists and "not scanned yet" states.
struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            KindIcon(symbol: symbol, size: 58)
            Text(title)
                .font(.peek(18, .bold))
                .foregroundStyle(PeekColors.ink)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.peek(14, .regular))
                .foregroundStyle(PeekColors.inkSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PeekPrimaryButtonStyle(compact: true))
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 26)
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity)
        .glassCard()
    }
}

/// Stat block used in summary rows (Online / Trusted / New): a soft glass tile.
struct StatTile: View {
    let value: String
    let label: String
    var tint: Color = PeekColors.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.peek(24, .extrabold))
                .foregroundStyle(tint)
                .contentTransition(.numericText())
            Text(label)
                .font(.peek(11.5, .medium))
                .foregroundStyle(PeekColors.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassTile(radius: 20)
    }
}

/// Small toast shown above the tab bar for a few seconds.
struct PeekToast: View {
    let text: String
    var symbol: String = "checkmark.circle.fill"
    var tint: Color = Color(hex: 0x3DD06E)

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(text).font(.peek(13.5, .semibold)).foregroundStyle(.white).lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(Capsule(style: .continuous).fill(Color(hex: 0x0A0A0A).opacity(0.94)))
        .shadow(color: Color.black.opacity(0.25), radius: 12, x: 0, y: 6)
        .padding(.horizontal, 24)
    }
}
