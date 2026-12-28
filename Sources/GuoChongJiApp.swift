import SwiftUI

@main
struct GuoChongJiApp: App {
    @StateObject private var store = ChargeStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack(alignment: .top) {
                TabView(selection: $store.selectedTab) {
                    OverviewView(store: store)
                        .tabItem {
                            Label("概览", systemImage: "bolt.fill")
                        }
                        .tag(0)

                    DrainAnalysisView(store: store)
                        .tabItem {
                            Label("掉电分析", systemImage: "chart.xyaxis.line")
                        }
                        .tag(1)

                    BatteryHealthView(store: store)
                        .tabItem {
                            Label("电池体检", systemImage: "battery.100.bolt")
                        }
                        .tag(2)

                    StatsView(store: store)
                        .tabItem {
                            Label("统计日历", systemImage: "chart.bar.fill")
                        }
                        .tag(3)

                    AutomationView(store: store)
                        .tabItem {
                            Label("自动弹出", systemImage: "gearshape.fill")
                        }
                        .tag(4)
                }
                .tint(store.activeAccentColor)

                if let msg = store.toastMessage {
                    Text(msg)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.88))
                                .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
                        )
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(99)
                }
            }
            .onOpenURL { url in
                store.handleIncomingURL(url)
            }
            .fullScreenCover(isPresented: $store.showFullScreen3D) {
                FullScreenLiquidChargeView(store: store)
            }
            .sheet(isPresented: $store.showThemePicker) {
                ThemePickerSheet(store: store)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    store.handleAppBecameActive()
                } else if newPhase == .background {
                    store.handleAppEnteredBackground()
                }
            }
        }
    }
}
