import SwiftUI
import UIKit

/// EVA 黑白漫画扉页画廊与主题设置弹窗（专为你选定的 9 张贞本义行 STAGE 扉页定制）
struct ThemePickerSheet: View {
    @ObservedObject var store: ChargeStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = store.theme
        let imgs = store.activeBackdropImages()
        let isLight = store.isLightMangaPaper
        let currentStage = store.currentMangaStage()

        return NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    previewCard(t: t, imgs: imgs, isLight: isLight, currentStage: currentStage)
                    presetsSection(t: t)
                    gallerySection(t: t, currentStage: currentStage)
                    styleSection(t: t)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("🎨 EVA 黑白漫画扉页")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func previewCard(t: ThemeSettings, imgs: [UIImage], isLight: Bool, currentStage: EvaMangaStage?) -> some View {
        let corner: CGFloat = t.preset.isEvaStyle ? 12 : 20
        let borderCol: Color = isLight ? Color.black : Color.primary.opacity(0.22)
        let borderW: CGFloat = isLight ? 2.2 : 1.0
        let shadowCol: Color = Color.black.opacity(isLight ? 0.18 : 0.12)
        let shadowR: CGFloat = isLight ? 0 : 8
        let shadowX: CGFloat = isLight ? 3 : 0
        let shadowY: CGFloat = isLight ? 3 : 4
        let fg: Color = isLight ? Color.black : Color.white
        let subFg: Color = isLight ? Color.black.opacity(0.68) : Color.white.opacity(0.78)
        let boxBg: Color = isLight ? Color.white.opacity(0.86) : Color.black.opacity(0.55)
        let boxStroke: Color = isLight ? Color.black.opacity(0.82) : Color.white.opacity(0.32)

        return ZStack {
            if t.preset.isEvaStyle && !imgs.isEmpty {
                EvaMangaBackdropView(
                    theme: t,
                    images: imgs,
                    isCharging: true,
                    isFullScreen: false,
                    lightPaperMode: isLight
                )
            } else {
                LinearGradient(
                    colors: [Color(red: 0.03, green: 0.12, blue: 0.16), Color(red: 0.05, green: 0.24, blue: 0.25)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            HStack(spacing: 12) {
                LiquidBattery3DView(
                    level: max(58, store.liveBatteryPercent),
                    isCharging: true,
                    showCenterLabel: true,
                    interactiveTilt: false,
                    themePreset: t.preset,
                    decimalLevelProvider: { date in
                        store.smoothChargingPercent(at: date)
                    }
                )
                .frame(width: 82, height: 132)

                VStack(alignment: .leading, spacing: 6) {
                    if let st = currentStage, t.preset.isEvaStyle {
                        EvaMangaStageBadge(
                            stageCode: st.stageCode,
                            title: st.title,
                            lightPaperMode: isLight,
                            compact: true
                        )
                    } else {
                        Text(t.preset.shortCode)
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(t.pinnedStageId == nil ? "充电自动轮换扉页" : "已固定当前扉页")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(fg)
                        Text("\(t.layout.label) · \(isLight ? "白纸原画" : "暗墨夜充")")
                            .font(.caption2)
                            .foregroundStyle(subFg)
                    }
                    .padding(8)
                    .background(boxBg)
                    .overlay(Rectangle().stroke(boxStroke, lineWidth: 1.2))
                }
                Spacer()
            }
            .padding(14)
        }
        .frame(height: 168)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(borderCol, lineWidth: borderW))
        .shadow(color: shadowCol, radius: shadowR, x: shadowX, y: shadowY)
    }

    private func presetsSection(t: ThemeSettings) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("🎨 角色模式与 3D 电池配色")
                .font(.subheadline.weight(.bold))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(AppThemePreset.allCases) { preset in
                    presetCard(preset, selected: t.preset == preset)
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func gallerySection(t: ThemeSettings, currentStage: EvaMangaStage?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("📖 9 张黑白漫画扉页（点击任选）")
                    .font(.subheadline.weight(.bold))
                Spacer()
                if t.pinnedStageId != nil {
                    Button("🔀 恢复轮换") {
                        store.enableAutoRotateStages()
                    }
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(store.activeAccentColor.opacity(0.14))
                    .foregroundStyle(store.activeAccentColor)
                    .clipShape(Capsule())
                } else {
                    Text("自动轮换中")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            Text("点选任意一张即可立即显示并固定；点右上角「恢复轮换」则每次插上充电器自动切换下一张。")
                .font(.caption)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(EvaMangaStage.all) { stage in
                    stageThumbCard(stage: stage, isActive: currentStage?.id == stage.id && t.preset.isEvaStyle, isPinned: t.pinnedStageId == stage.id)
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func stageThumbCard(stage: EvaMangaStage, isActive: Bool, isPinned: Bool) -> some View {
        let strokeCol: Color = isActive ? store.activeAccentColor : Color.black.opacity(0.65)
        let strokeW: CGFloat = isActive ? 2.5 : 1.2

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
                            .font(.system(size: 9, weight: .black))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.black)
                            .padding(4)
                    }
                }
                .overlay(Rectangle().stroke(strokeCol, lineWidth: strokeW))

                Text(stage.stageCode)
                    .font(.system(size: 10, weight: .black, design: .monospaced))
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

    private func styleSection(t: ThemeSettings) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("⚙️ 漫画扉页显示风格")
                .font(.subheadline.weight(.bold))

            VStack(alignment: .leading, spacing: 6) {
                Text("纸面风格")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("纸面风格", selection: Binding(
                    get: { store.theme.lightPaperMode ?? true },
                    set: { v in store.updateTheme { $0.lightPaperMode = v } }
                )) {
                    Text("白纸原画（还原扉页）").tag(true)
                    Text("暗墨夜充（护眼模式）").tag(false)
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("扉页排布方式")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("排布", selection: Binding(
                    get: { store.theme.layout },
                    set: { v in store.updateTheme { $0.layout = v } }
                )) {
                    ForEach(MangaBackdropLayout.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }

            Toggle("额外叠加 EVA 警戒斜条与网点", isOn: Binding(
                get: { store.theme.showHalftoneAndLines },
                set: { v in store.updateTheme { $0.showHalftoneAndLines = v } }
            ))
            .font(.footnote)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("漫画原画清晰度")
                        .font(.footnote)
                    Spacer()
                    Text("\(Int(round(t.backdropOpacity * 100)))%")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { store.theme.backdropOpacity },
                        set: { v in store.updateTheme { $0.backdropOpacity = v } }
                    ),
                    in: 0.45...1.0,
                    step: 0.03
                )
                .tint(store.activeAccentColor)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func presetCard(_ preset: AppThemePreset, selected: Bool) -> some View {
        let swatchColors: [Color] = {
            switch preset {
            case .evaManga: return [Color(red: 0.48, green: 0.22, blue: 0.92), Color(red: 0.20, green: 0.96, blue: 0.56)]
            case .evaAsuka: return [Color(red: 0.92, green: 0.14, blue: 0.20), Color(red: 1.00, green: 0.60, blue: 0.14)]
            case .evaRei:   return [Color(red: 0.08, green: 0.58, blue: 0.90), Color(red: 0.72, green: 0.95, blue: 1.00)]
            case .classic:  return [Color(red: 0.04, green: 0.64, blue: 0.42), Color(red: 0.06, green: 0.65, blue: 0.91)]
            }
        }()
        let cardBg: Color = selected ? swatchColors[0].opacity(0.12) : Color(.tertiarySystemGroupedBackground)
        let cardStroke: Color = selected ? swatchColors[0] : Color.primary.opacity(0.12)
        let cardStrokeW: CGFloat = selected ? 2.0 : 1.0

        return Button {
            store.updateTheme {
                $0.preset = preset
                $0.pinnedStageId = nil
                $0.activeSingleIndex = 0
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    LinearGradient(colors: swatchColors, startPoint: .leading, endPoint: .trailing)
                        .frame(width: 34, height: 14)
                        .clipShape(Capsule())
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(swatchColors[0])
                    }
                }
                Text(preset.title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(preset.shortCode)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(cardStroke, lineWidth: cardStrokeW)
            )
        }
        .buttonStyle(.plain)
    }
}
