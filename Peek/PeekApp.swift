import SwiftUI

@main
struct PeekApp: App {
    @StateObject private var app = AppModel()
    @StateObject private var wifi = WiFiInfoProvider()
    @StateObject private var bluetooth = BLEScanner()
    @StateObject private var speed = SpeedTester()
    @StateObject private var theme = ThemeController()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(app.store)
                .environmentObject(wifi)
                .environmentObject(bluetooth)
                .environmentObject(speed)
                .environmentObject(theme)
                .preferredColorScheme(theme.colorScheme)
                .tint(PeekColors.accent)
        }
    }
}
