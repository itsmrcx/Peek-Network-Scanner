import SwiftUI

/// Remembers the user's white/dark choice and drives the app-wide colour scheme.
@MainActor
final class ThemeController: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case light, dark

        var id: String { rawValue }

        var title: String {
            switch self {
            case .light: return "White"
            case .dark: return "Dark"
            }
        }

        var symbol: String {
            switch self {
            case .light: return "sun.max.fill"
            case .dark: return "moon.fill"
            }
        }

        var scheme: ColorScheme { self == .dark ? .dark : .light }

        var next: Mode { self == .light ? .dark : .light }
    }

    /// UserDefaults key shared by the top-right switch and the Settings picker.
    static let storageKey = "peek.appearance.mode"

    @Published private(set) var mode: Mode
    private let defaults: UserDefaults

    /// Defaults to white mode, the look of peekmyip.com, until the user picks dark.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.mode = Mode(rawValue: defaults.string(forKey: Self.storageKey) ?? "") ?? .light
    }

    var colorScheme: ColorScheme { mode.scheme }

    func set(_ newMode: Mode) {
        guard newMode != mode else { return }
        withAnimation(.easeInOut(duration: 0.25)) {
            mode = newMode
        }
        defaults.set(newMode.rawValue, forKey: Self.storageKey)
    }

    func toggle() {
        set(mode.next)
    }
}
