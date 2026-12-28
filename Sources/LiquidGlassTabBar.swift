import SwiftUI
import UIKit

/// iOS 26 风格可左右滑动的悬浮液态玻璃胶囊底栏（Liquid Glass Interactive Sliding Tab Bar）
/// - 点击任意分页：液态玻璃水滴带横向弹性拉伸（果冻形变）平滑滑向目标分页并伴随轻触觉反馈
/// - 按住底栏左右拖动：液态玻璃透镜实时放大膨胀并紧跟手指丝滑滑动，经过每个图标时光学放大+轻震动切换
struct LiquidGlassTabBar: View {
    @Binding var selectedTab: Int
    @Environment(\.colorScheme) private var colorScheme

    @State private var isDragging: Bool = false
    @State private var dragX: CGFloat = 0
    @State private var lastDragX: CGFloat = 0
    @State private var dragVelocityX: CGFloat = 0
    @State private var tapStretchImpulse: CGFloat = 0
    @State private var hoveredTabDuringDrag: Int? = nil

    private let selectionHaptic = UISelectionFeedbackGenerator()
    private let impactHaptic = UIImpactFeedbackGenerator(style: .light)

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
        let capsuleTintTop: Color = isDark ? Color.white.opacity(0.14) : Color.white.opacity(0.62)
        let capsuleTintMid: Color = isDark ? Color.white.opacity(0.06) : Color(red: 0.95, green: 0.97, blue: 1.0).opacity(0.38)
        let capsuleTintBot: Color = isDark ? Color.white.opacity(0.10) : Color(red: 0.92, green: 0.95, blue: 0.99).opacity(0.48)
        let rimWhite: Color = isDark ? Color.white.opacity(0.28) : Color.white.opacity(0.95)
        let outerHairline: Color = isDark ? Color.black.opacity(0.45) : Color(red: 0.08, green: 0.12, blue: 0.20).opacity(0.09)
        let dropShadow: Color = isDark ? Color.black.opacity(0.45) : Color(red: 0.05, green: 0.08, blue: 0.15).opacity(0.14)

        return GeometryReader { geo in
            let innerPad: CGFloat = 6
            let totalW = max(1, geo.size.width)
            let trackW = max(1, totalW - innerPad * 2)
            let slotW = trackW / CGFloat(tabs.count)
            let activeIdx = hoveredTabDuringDrag ?? selectedTab

            // 计算液态玻璃透镜实时中心 X（拖动时紧跟手指并带边缘微阻尼回弹，静止/点击时居中落槽）
            let targetCenterX = innerPad + slotW * (CGFloat(activeIdx) + 0.5)
            let minX = innerPad + slotW * 0.5
            let maxX = totalW - innerPad - slotW * 0.5
            let rawCenterX: CGFloat = isDragging ? rubberBandClamp(dragX, minVal: minX, maxVal: maxX) : targetCenterX

            // 体积守恒果冻形变：滑动速度越快 / 点击跨格越远，玻璃水滴越横向拉长、纵向微收
            let velocityStretch: CGFloat = isDragging ? min(0.22, abs(dragVelocityX) / 38.0) : 0
            let totalStretch: CGFloat = min(0.26, velocityStretch + tapStretchImpulse)
            let lensScaleX: CGFloat = (isDragging ? 1.08 : 1.0) + totalStretch
            let lensScaleY: CGFloat = (isDragging ? 1.10 : 1.0) - totalStretch * 0.28

            ZStack(alignment: .leading) {
                // 1. 底层悬浮玻璃轨道（不裁剪外溢光晕，让滑动时水滴可轻微越界膨胀）
                glassTrackBackground(
                    isDark: isDark,
                    topC: capsuleTintTop,
                    midC: capsuleTintMid,
                    botC: capsuleTintBot,
                    rimWhite: rimWhite,
                    outerHairline: outerHairline,
                    dropShadow: dropShadow
                )

                // 2. 可左右平滑滑动的液态玻璃折射水滴透镜
                liquidGlassDropletLens(
                    isDark: isDark,
                    width: slotW + 2,
                    height: 52,
                    isDragging: isDragging
                )
                .scaleEffect(x: lensScaleX, y: lensScaleY, anchor: .center)
                .position(x: rawCenterX, y: geo.size.height * 0.5)
                .allowsHitTesting(false)

                // 3. 5 个分页图标与文字层（玻璃透镜滑过时实时光学放大与渐亮）
                HStack(spacing: 0) {
                    ForEach(tabs) { item in
                        let tabCenterX = innerPad + slotW * (CGFloat(item.id) + 0.5)
                        let dist = abs(rawCenterX - tabCenterX)
                        let proximity = max(0.0, 1.0 - dist / max(1, slotW * 0.92))
                        tabIconCell(item: item, proximity: proximity, isDark: isDark)
                            .frame(width: slotW, height: geo.size.height)
                    }
                }
                .padding(.horizontal, innerPad)
                .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { val in
                        handleDragChanged(val: val, innerPad: innerPad, slotW: slotW)
                    }
                    .onEnded { val in
                        handleDragEnded(val: val, innerPad: innerPad, slotW: slotW)
                    }
            )
        }
        .frame(height: 62)
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    // MARK: - 交互物理计算（点击果冻滑行 + 手指拖拽液态滑选）
    private func handleDragChanged(val: DragGesture.Value, innerPad: CGFloat, slotW: CGFloat) {
        let movedDist = abs(val.translation.width)
        if !isDragging {
            if movedDist >= 6 {
                selectionHaptic.prepare()
                withAnimation(.interactiveSpring(response: 0.24, dampingFraction: 0.72)) {
                    isDragging = true
                    dragX = val.location.x
                    lastDragX = val.location.x
                    dragVelocityX = 0
                }
            }
            return
        }

        let delta = val.location.x - lastDragX
        lastDragX = val.location.x
        dragVelocityX = dragVelocityX * 0.55 + delta * 0.45
        dragX = val.location.x

        let hovered = slotIndex(for: val.location.x, innerPad: innerPad, slotW: slotW)
        if hovered != (hoveredTabDuringDrag ?? selectedTab) {
            hoveredTabDuringDrag = hovered
            selectionHaptic.selectionChanged()
            withAnimation(.easeOut(duration: 0.14)) {
                selectedTab = hovered
            }
        }
    }

    private func handleDragEnded(val: DragGesture.Value, innerPad: CGFloat, slotW: CGFloat) {
        let targetIdx = slotIndex(for: val.location.x, innerPad: innerPad, slotW: slotW)

        if isDragging {
            impactHaptic.impactOccurred(intensity: 0.65)
            withAnimation(.spring(response: 0.36, dampingFraction: 0.68)) {
                isDragging = false
                hoveredTabDuringDrag = nil
                dragVelocityX = 0
                selectedTab = targetIdx
            }
            return
        }

        // 纯点击：激发一段液态果冻横向拉伸冲量 + 平滑弹射滑向目标分页！
        let jumpSteps = abs(targetIdx - selectedTab)
        if jumpSteps > 0 {
            impactHaptic.impactOccurred(intensity: 0.7)
            let impulse = min(0.24, 0.10 + CGFloat(jumpSteps) * 0.045)
            withAnimation(.easeOut(duration: 0.11)) {
                tapStretchImpulse = impulse
            }
            withAnimation(.spring(response: 0.40, dampingFraction: 0.72)) {
                selectedTab = targetIdx
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.60)) {
                    tapStretchImpulse = 0
                }
            }
        }
    }

    private func slotIndex(for x: CGFloat, innerPad: CGFloat, slotW: CGFloat) -> Int {
        let rel = (x - innerPad) / max(1, slotW)
        return max(0, min(tabs.count - 1, Int(floor(rel))))
    }

    private func rubberBandClamp(_ value: CGFloat, minVal: CGFloat, maxVal: CGFloat) -> CGFloat {
        if value < minVal {
            return minVal - (minVal - value) * 0.22
        }
        if value > maxVal {
            return maxVal + (value - maxVal) * 0.22
        }
        return value
    }

    // MARK: - 视觉层：液态玻璃底座 + 折射透镜水滴 + 图标放大
    private func glassTrackBackground(
        isDark: Bool,
        topC: Color,
        midC: Color,
        botC: Color,
        rimWhite: Color,
        outerHairline: Color,
        dropShadow: Color
    ) -> some View {
        let glossTop = Color.white.opacity(isDark ? 0.20 : 0.76)

        return ZStack {
            Capsule()
                .fill(.ultraThinMaterial)

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [topC, midC, botC],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            // 顶部液态玻璃弧面高光带
            VStack {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [glossTop, Color.white.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: 22)
                    .padding(.horizontal, 14)
                    .padding(.top, 1.5)
                Spacer()
            }
        }
        .overlay(Capsule().stroke(rimWhite, lineWidth: 1.1))
        .overlay(Capsule().stroke(outerHairline, lineWidth: 0.6).padding(-0.5))
        .shadow(color: dropShadow, radius: 18, x: 0, y: 10)
    }

    private func liquidGlassDropletLens(isDark: Bool, width: CGFloat, height: CGFloat, isDragging: Bool) -> some View {
        let topGloss: Color = isDark
            ? Color.white.opacity(isDragging ? 0.34 : 0.24)
            : Color.white.opacity(isDragging ? 0.88 : 0.94)
        let midClear: Color = isDark
            ? Color.white.opacity(isDragging ? 0.12 : 0.14)
            : Color(red: 0.94, green: 0.97, blue: 1.0).opacity(isDragging ? 0.36 : 0.62)
        let botRimGlow: Color = isDark
            ? Color.white.opacity(0.22)
            : Color.white.opacity(isDragging ? 0.76 : 0.88)

        // iOS 26 液态玻璃特征：轻微虹彩/冰白折射边缘高光
        let prismaticRim = LinearGradient(
            colors: [
                Color.white.opacity(0.98),
                Color(red: 0.76, green: 0.92, blue: 1.00).opacity(isDragging ? 0.78 : 0.45),
                Color(red: 0.92, green: 0.86, blue: 1.00).opacity(isDragging ? 0.65 : 0.32),
                Color.white.opacity(0.95)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        let shadowCol: Color = isDark
            ? Color.black.opacity(0.38)
            : Color(red: 0.06, green: 0.10, blue: 0.18).opacity(isDragging ? 0.18 : 0.12)
        let shadowR: CGFloat = isDragging ? 14 : 7
        let shadowY: CGFloat = isDragging ? 6 : 3

        return ZStack {
            Capsule()
                .fill(.ultraThinMaterial)

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [topGloss, midClear, botRimGlow],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            // 玻璃水滴顶部弯月高光反光
            VStack {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.45 : 0.92), Color.white.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: height * 0.42)
                    .padding(.horizontal, 8)
                    .padding(.top, 2)
                Spacer()
            }
        }
        .frame(width: width, height: height)
        .overlay(Capsule().stroke(prismaticRim, lineWidth: isDragging ? 1.5 : 1.0))
        .overlay(
            Capsule()
                .stroke(Color.black.opacity(isDark ? 0.25 : 0.06), lineWidth: 0.5)
                .padding(-0.4)
        )
        .shadow(color: shadowCol, radius: shadowR, x: 0, y: shadowY)
    }

    private func tabIconCell(item: TabSpec, proximity: CGFloat, isDark: Bool) -> some View {
        let isFocused = proximity > 0.55
        let activeFg: Color = isDark ? Color.white : Color(red: 0.05, green: 0.06, blue: 0.09)
        let inactiveFg: Color = isDark ? Color.white.opacity(0.54) : Color(red: 0.36, green: 0.39, blue: 0.45)
        let fg: Color = isFocused ? activeFg : inactiveFg
        let iconWeight: Font.Weight = isFocused ? .semibold : .medium
        let labelWeight: Font.Weight = isFocused ? .bold : .semibold
        let lensMagScale: CGFloat = 1.0 + proximity * (isDragging ? 0.13 : 0.05)

        return VStack(spacing: 2.5) {
            Image(systemName: item.icon)
                .font(.system(size: 17, weight: iconWeight))
            Text(item.title)
                .font(.system(size: 9.5, weight: labelWeight))
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .scaleEffect(lensMagScale)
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
