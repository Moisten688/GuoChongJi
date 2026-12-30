import SwiftUI

@main
struct GuoChongJiApp: App {
    @StateObject private var store = ChargeStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ZStack(alignment: .bottom) {
                // 主页面容器（独立切换 5 大分页，完全避免 iOS 26 原生 TabBar 重叠冲突）
                Group {
                    switch store.selectedTab {
                    case 0:
                        OverviewView(store: store)
                    case 1:
                        DrainAnalysisView(store: store)
                    case 2:
                        BatteryHealthView(store: store)
                    case 3:
                        StatsView(store: store)
                    default:
                        AutomationView(store: store)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .tint(store.activeAccentColor)

                // iOS 26 悬浮液态玻璃胶囊底栏
                LiquidGlassTabBar(selectedTab: $store.selectedTab)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                    .zIndex(50)

                // 顶部悬浮轻量 Toast 提示
                if let msg = store.toastMessage {
                    VStack {
                        Text(msg)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(
                                Capsule()
                                    .fill(Color.black.opacity(0.86))
                                    .shadow(color: .black.opacity(0.20), radius: 10, y: 4)
                            )
                            .padding(.top, 58)
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(99)
                }
            }
            .preferredColorScheme(.light)
            .onOpenURL { url in
                store.handleIncomingURL(url)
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
