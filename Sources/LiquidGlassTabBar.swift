import SwiftUI
import UIKit

/// iOS 26 风格悬浮液态玻璃胶囊底栏（Liquid Glass Floating Tab Bar）
struct LiquidGlassTabBar: View {
    @Binding var selectedTab: Int
    @Namespace private var lensNS
    @Environment(\.colorScheme) private var colorScheme

    private struct TabSpec: Identifiable {
        let id: Int
        let title: String
        let icon: String
    }

    private let tabs: [TabSpec] = [
        TabSpec(id: 0, title: "概况", icon: "bolt"),
        TabSpec(id: 1, title: "掉电分析", icon: "chart.line.uptrend.xyaxis"),
        TabSpec(id: 2, title: "电池体检", icon: "waveform.path.ecg"),
        TabSpec(id: 3, title: "统计日历", icon: "calendar"),
        TabSpec(id: 4, title: "设置", icon: "gearshape")
    ]

    var body: some View {
        let isDark = colorScheme == .dark
        let capsuleTintTop: Color = isDark ? Color.white.opacity(0.14) : Color.white.opacity(0.68)
        let capsuleTintMid: Color = isDark ? Color.white.opacity(0.06) : Color(red: 0.95, green: 0.97, blue: 1.0).opacity(0.42)
        let capsuleTintBot: Color = isDark ? Color.white.opacity(0.10) : Color(red: 0.92, green: 0.95, blue: 0.99).opacity(0.52)
        let rimWhite: Color = isDark ? Color.white.opacity(0.28) : Color.white.opacity(0.95)
        let outerHairline: Color = isDark ? Color.black.opacity(0.45) : Color(red: 0.08, green: 0.12, blue: 0.20).opacity(0.09)
        let dropShadow: Color = isDark ? Color.black.opacity(0.45) : Color(red: 0.05, green: 0.08, blue: 0.15).opacity(0.14)

        return HStack(spacing: 2) {
            ForEach(tabs) { item in
                tabButton(item, isDark: isDark)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .frame(height: 62)
        .background {
            ZStack {
                Capsule()
                    .fill(.ultraThinMaterial)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [capsuleTintTop, capsuleTintMid, capsuleTintBot],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                // 顶部液态玻璃折射弧面高光条
                VStack {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(isDark ? 0.22 : 0.78), Color.white.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(height: 24)
                        .padding(.horizontal, 14)
                        .padding(.top, 1.5)
                    Spacer()
                }
            }
        }
        .overlay(
            Capsule()
                .stroke(rimWhite, lineWidth: 1.1)
        )
        .overlay(
            Capsule()
                .stroke(outerHairline, lineWidth: 0.6)
                .padding(-0.5)
        )
        .shadow(color: dropShadow, radius: 18, x: 0, y: 10)
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    private func tabButton(_ item: TabSpec, isDark: Bool) -> some View {
        let isSelected = selectedTab == item.id
        let activeFg: Color = isDark ? Color.white : Color(red: 0.06, green: 0.07, blue: 0.10)
        let inactiveFg: Color = isDark ? Color.white.opacity(0.56) : Color(red: 0.36, green: 0.39, blue: 0.45)
        let fg: Color = isSelected ? activeFg : inactiveFg
        let iconWeight: Font.Weight = isSelected ? .semibold : .medium

        return Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                selectedTab = item.id
            }
        } label: {
            ZStack {
                if isSelected {
                    activeGlassDroplet(isDark: isDark)
                        .matchedGeometryEffect(id: "liquidTabLens", in: lensNS)
                }

                VStack(spacing: 2.5) {
                    Image(systemName: item.icon)
                        .font(.system(size: 17, weight: iconWeight))
                    Text(item.title)
                        .font(.system(size: 9.5, weight: isSelected ? .bold : .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(fg)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func activeGlassDroplet(isDark: Bool) -> some View {
        let topCol: Color = isDark ? Color.white.opacity(0.24) : Color.white.opacity(0.96)
        let midCol: Color = isDark ? Color.white.opacity(0.14) : Color(red: 0.95, green: 0.97, blue: 1.0).opacity(0.80)
        let botCol: Color = isDark ? Color.white.opacity(0.20) : Color.white.opacity(0.92)
        let borderCol: Color = isDark ? Color.white.opacity(0.32) : Color.white.opacity(0.98)
        let shadowCol: Color = isDark ? Color.black.opacity(0.30) : Color(red: 0.06, green: 0.10, blue: 0.18).opacity(0.12)

        return Capsule()
            .fill(
                LinearGradient(
                    colors: [topCol, midCol, botCol],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(Capsule().stroke(borderCol, lineWidth: 0.9))
            .shadow(color: shadowCol, radius: 7, x: 0, y: 3)
    }
}

/// 匹配 iOS 26 液态玻璃质感的胶囊按钮/标签底板（用于概况页顶部与充电方式按钮）
struct LiquidGlassPillBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let topC: Color = isDark ? Color.white.opacity(0.18) : Color.white.opacity(0.76)
        let botC: Color = isDark ? Color.white.opacity(0.08) : Color(red: 0.96, green: 0.98, blue: 1.0).opacity(0.54)
        let strokeWhite: Color = isDark ? Color.white.opacity(0.28) : Color.white.opacity(0.92)
        let outerStroke: Color = isDark ? Color.black.opacity(0.35) : Color.black.opacity(0.07)
        let shadowCol: Color = isDark ? Color.black.opacity(0.32) : Color(red: 0.06, green: 0.09, blue: 0.15).opacity(0.08)

        return ZStack {
            Capsule().fill(.ultraThinMaterial)
            Capsule().fill(LinearGradient(colors: [topC, botC], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay(Capsule().stroke(strokeWhite, lineWidth: 1.0))
        .overlay(Capsule().stroke(outerStroke, lineWidth: 0.5).padding(-0.4))
        .shadow(color: shadowCol, radius: 10, x: 0, y: 4)
    }
}

/// 「掉电分析 / 电池体检 / 统计日历 / 设置」统一的偏白柔和动漫淡墨底纹背景
struct AiryMangaTabBackground: View {
    let assetName: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let basePaper: Color = isDark ? Color(red: 0.08, green: 0.085, blue: 0.10) : Color(red: 0.968, green: 0.972, blue: 0.980)
        let artOpacity: Double = isDark ? 0.07 : 0.14
        let mistTop: Color = isDark ? basePaper.opacity(0.38) : Color.white.opacity(0.40)
        let mistMid: Color = isDark ? basePaper.opacity(0.18) : Color.white.opacity(0.16)
        let mistBot: Color = isDark ? basePaper.opacity(0.54) : Color(red: 0.96, green: 0.97, blue: 0.99).opacity(0.52)

        return ZStack {
            basePaper

            if let ui = UIImage(named: assetName) {
                GeometryReader { geo in
                    Color.clear
                        .frame(width: geo.size.width, height: geo.size.height)
                        .overlay(alignment: .top) {
                            Image(uiImage: ui)
                                .resizable()
                                .scaledToFill()
                                .padding(.top, 54)
                                .opacity(artOpacity)
                        }
                        .clipped()
                }
            }

            LinearGradient(
                colors: [mistTop, mistMid, mistBot],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

/// 子页面半透白色磨砂卡片修饰器（让偏白淡墨动漫底纹自然透出）
struct FrostedTabCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 20
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        let fillCol: Color = isDark ? Color(white: 0.15).opacity(0.80) : Color.white.opacity(0.78)
        let borderCol: Color = isDark ? Color.white.opacity(0.12) : Color.white.opacity(0.92)
        let hairline: Color = isDark ? Color.clear : Color.black.opacity(0.05)
        let shadowCol: Color = isDark ? Color.black.opacity(0.28) : Color(red: 0.06, green: 0.09, blue: 0.15).opacity(0.055)

        return content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(fillCol)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderCol, lineWidth: 1.0)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(hairline, lineWidth: 0.5)
            )
            .shadow(color: shadowCol, radius: 12, x: 0, y: 5)
    }
}

extension View {
    func frostedTabCard(cornerRadius: CGFloat = 20) -> some View {
        modifier(FrostedTabCardModifier(cornerRadius: cornerRadius))
    }
}
