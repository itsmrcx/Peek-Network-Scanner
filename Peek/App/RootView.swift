import SwiftUI

/// Root of the app: sage-grey backdrop, the active tab and the floating glass bar with
/// Wi-Fi, Bluetooth, Security and the Settings gear.
struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var bluetooth: BLEScanner
    @EnvironmentObject private var wifi: WiFiInfoProvider
    @EnvironmentObject private var speed: SpeedTester
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: PeekTab = .wifi

    var body: some View {
        ZStack {
            PeekBackground()

            Group {
                switch tab {
                case .wifi:
                    WiFiView()
                case .bluetooth:
                    BluetoothView()
                case .security:
                    SecurityView(selectedTab: $tab)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 0) {
                Spacer()
                if !app.hidesTabBar {
                    PeekTabBar(selection: $tab)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 6)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)

            if let toast = app.toast {
                VStack {
                    Spacer()
                    PeekToast(text: toast)
                        .padding(.bottom, app.hidesTabBar ? 28 : 86)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                .allowsHitTesting(false)
                .animation(.spring(response: 0.4, dampingFraction: 0.82), value: app.toast)
            }
        }
        .sheet(isPresented: $app.showSettings) {
            SettingsView()
                .environmentObject(app)
                .environmentObject(speed)
        }
        .onChange(of: tab) { _, _ in
            withAnimation(.easeOut(duration: 0.2)) { app.hidesTabBar = false }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                app.refreshContext()
                wifi.refresh()
            case .background:
                bluetooth.stopScanning()
                wifi.deactivate()
            default:
                break
            }
        }
    }
}

/// Floating frosted-glass bar: Wi-Fi, Bluetooth and Security tabs, then the Settings gear.
struct PeekTabBar: View {
    @EnvironmentObject private var app: AppModel
    @Binding var selection: PeekTab
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(PeekTab.allCases) { tab in
                let selected = tab == selection
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { selection = tab }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 18, weight: selected ? .bold : .medium))
                            .symbolVariant(selected ? .fill : .none)
                        Text(tab.title)
                            .font(.peek(10.5, selected ? .bold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(selected ? PeekColors.buttonInk : PeekColors.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background {
                        if selected {
                            Capsule(style: .continuous)
                                .fill(PeekColors.buttonFill)
                                .matchedGeometryEffect(id: "tab", in: namespace)
                                .shadow(color: Color.black.opacity(0.18), radius: 8, x: 0, y: 4)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }

            Rectangle()
                .fill(PeekColors.hairline)
                .frame(width: 1, height: 28)
                .padding(.horizontal, 2)

            Button {
                app.showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(PeekColors.ink)
                    .frame(width: 46, height: 54)
                    .background(
                        Circle()
                            .fill(PeekColors.glassFillSoft)
                            .frame(width: 40, height: 40)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(PeekPressableStyle())
            .accessibilityLabel("Settings")
            .accessibilityHint("Opens alerts, appearance and data sources")
        }
        .padding(6)
        .background(
            ZStack {
                Capsule(style: .continuous).fill(.ultraThinMaterial)
                Capsule(style: .continuous).fill(PeekColors.glassFill)
            }
        )
        .overlay(Capsule(style: .continuous).strokeBorder(PeekColors.glassStroke, lineWidth: 1))
        .shadow(color: PeekColors.glassShadow, radius: 20, x: 0, y: 10)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: selection)
    }
}
