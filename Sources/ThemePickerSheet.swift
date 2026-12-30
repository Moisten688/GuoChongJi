import SwiftUI
import UIKit

/// 纯白底漫画人物画廊 + 水晶 3D 电池液态配色设置弹窗
struct ThemePickerSheet: View {
    @ObservedObject var store: ChargeStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = store.theme
        let currentStage = store.currentMangaStage()

        return NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    previewBanner(t: t, currentStage: currentStage)
                    liquidColorSection(t: t)
                    characterPoolSection(t: t)
                    gallerySection(t: t, currentStage: currentStage)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("扉页画廊与电池配色")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func previewBanner(t: ThemeSettings, currentStage: EvaMangaStage?) -> some View {
        let showArt = t.preset.isEvaStyle

        return ZStack(alignment: .bottomLeading) {
            Color.white

            if showArt, let st = currentStage, let ui = UIImage(named: st.id) {
                GeometryReader { geo in
                    Color.clear
                        .overlay(alignment: .top) {
                            Image(uiImage: ui)
                                .resizable()
                                .scaledToFill()
                        }
                        .clipped()
                }
            }

            LinearGradient(
                colors: [Color.white.opacity(0.05), Color.white.opacity(0.75), Color.white.opacity(0.95)],
                startPoint: .leading,
                endPoint: .trailing
            )

            HStack(spacing: 14) {
                LiquidBattery3DView(
                    level: max(68, store.liveBatteryPercent),
                    isCharging: true,
                    showCenterLabel: true,
                    interactiveTilt: false,
                    liquidStyle: store.resolvedLiquidStyle,
                    decimalLevelProvider: { date in
                        if store.state.activeSession != nil {
                            return store.smoothChargingPercent(at: date)
                        }
                        return Double(max(68, store.liveBatteryPercent)) + 0.42
                    }
                )
                .frame(width: 82, height: 136)

                VStack(alignment: .leading, spacing: 5) {
                    if let st = currentStage, showArt {
                        Text("\(st.stageCode) · \(st.character)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(red: 0.25, green: 0.28, blue: 0.34))
                    }
                    Text("实时预览效果")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color(red: 0.08, green: 0.09, blue: 0.12))
                    Text(t.pinnedStageId == nil ? "每次插线自动轮换下一页" : "已固定当前人物扉页")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("液态风格：\((t.batteryLiquidStyle ?? .autoByCharacter).label)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(store.activeAccentColor)
                }
                Spacer()
            }
            .padding(14)
        }
        .frame(height: 164)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.06), radius: 10, y: 4)
    }

    private func liquidColorSection(t: ThemeSettings) -> some View {
        let selected = t.batteryLiquidStyle ?? .autoByCharacter

        return VStack(alignment: .leading, spacing: 10) {
            Text("3D 水晶电池液态配色")
                .font(.subheadline.weight(.bold))
            Text("「随角色自动」会在充电时按当前人物自动匹配：绫波丽冰蓝、明日香炽红、美里墨银，未充电时呈现极简墨银水银。")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BatteryLiquidColorStyle.allCases) { style in
                        liquidSwatchPill(style: style, isSelected: selected == style)
                    }
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func liquidSwatchPill(style: BatteryLiquidColorStyle, isSelected: Bool) -> some View {
        let dotColor: Color = {
            switch style {
            case .autoByCharacter: return Color(red: 0.16, green: 0.56, blue: 0.88)
            case .iceBlue:         return Color(red: 0.09, green: 0.58, blue: 0.88)
            case .rubyRed:         return Color(red: 0.88, green: 0.15, blue: 0.22)
            case .emerald:         return Color(red: 0.07, green: 0.68, blue: 0.42)
            case .mercury:         return Color(red: 0.32, green: 0.36, blue: 0.42)
            }
        }()
        let bg: Color = isSelected ? Color(red: 0.09, green: 0.10, blue: 0.13) : Color(.tertiarySystemGroupedBackground)
        let fg: Color = isSelected ? Color.white : Color.primary

        return Button {
            store.updateTheme { $0.batteryLiquidStyle = style }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 9, height: 9)
                Text(style.label)
                    .font(.caption.weight(.bold))
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(bg))
        }
        .buttonStyle(.plain)
    }

    private func characterPoolSection(t: ThemeSettings) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("轮换角色分组")
                .font(.subheadline.weight(.bold))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(AppThemePreset.allCases) { preset in
                    let sel = t.preset == preset
                    let bg: Color = sel ? Color(red: 0.09, green: 0.10, blue: 0.13) : Color(.tertiarySystemGroupedBackground)
                    let fg: Color = sel ? Color.white : Color.primary
                    Button {
                        store.updateTheme {
                            $0.preset = preset
                            $0.pinnedStageId = nil
                            $0.activeSingleIndex = 0
                        }
                    } label: {
                        HStack {
                            Text(preset.title)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(fg)
                            Spacer()
                            if sel {
                                Image(systemName: "checkmark")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(bg))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func gallerySection(t: ThemeSettings, currentStage: EvaMangaStage?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("9 张纯白底漫画人物（点击固定）")
                    .font(.subheadline.weight(.bold))
                Spacer()
                if t.pinnedStageId != nil {
                    Button("恢复自动轮换") {
                        store.enableAutoRotateStages()
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(store.activeAccentColor)
                } else {
                    Text("自动轮换中")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(EvaMangaStage.all) { stage in
                    stageThumbCard(
                        stage: stage,
                        isActive: currentStage?.id == stage.id && t.preset.isEvaStyle,
                        isPinned: t.pinnedStageId == stage.id
                    )
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func stageThumbCard(stage: EvaMangaStage, isActive: Bool, isPinned: Bool) -> some View {
        let strokeCol: Color = isActive ? Color(red: 0.09, green: 0.10, blue: 0.13) : Color.black.opacity(0.10)
        let strokeW: CGFloat = isActive ? 2.2 : 1.0

        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                store.selectMangaStage(stage)
            }
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    if let uiImg = UIImage(named: stage.id) {
                        Color.white
                            .aspectRatio(0.70, contentMode: .fit)
                            .overlay(alignment: .top) {
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .scaledToFill()
                            }
                            .clipped()
                    }
                    if isActive {
                        Text(isPinned ? "已固定" : "当前")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.black.opacity(0.85)))
                            .padding(5)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(strokeCol, lineWidth: strokeW)
                )

                Text(stage.stageCode)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("\(stage.character) · \(stage.title)")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }
}
