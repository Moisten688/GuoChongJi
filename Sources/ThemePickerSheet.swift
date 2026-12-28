import PhotosUI
import SwiftUI
import UIKit

/// EVA 黑白漫画主题与「明日香 / 绫波丽」自定义多图壁纸墙设置弹窗
struct ThemePickerSheet: View {
    @ObservedObject var store: ChargeStore
    @Environment(\.dismiss) private var dismiss

    @State private var pickedItems: [PhotosPickerItem] = []

    var body: some View {
        let t = store.theme
        let imgs = store.activeBackdropImages()

        return NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // 1. 实时效果预览窗（立刻看到 3D 电池 + 黑白漫画拼贴效果！）
                    ZStack {
                        EvaMangaBackdropView(
                            theme: t,
                            images: imgs,
                            isCharging: true,
                            isFullScreen: false
                        )
                        HStack(spacing: 14) {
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
                            .frame(width: 82, height: 130)

                            VStack(alignment: .leading, spacing: 5) {
                                Text(t.preset.shortCode)
                                    .font(.system(size: 11, weight: .black, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.9))
                                Text("实时主题效果预览")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.white)
                                Text(t.photoFilenames.isEmpty
                                     ? "已内置 4 张黑白日漫插画（\(t.layout.label)），开箱即用！"
                                     : "已使用 \(imgs.count) 张自选壁纸（\(t.layout.label)）")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.82))
                            }
                            Spacer()
                        }
                        .padding(14)
                    }
                    .frame(height: 162)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.primary.opacity(0.15), lineWidth: 1)
                    )

                    // 2. 4 套 EVA / 经典配色方案
                    VStack(alignment: .leading, spacing: 10) {
                        Text("🎨 选择主题配色（同步改变 3D 液态电池与警戒条）")
                            .font(.subheadline.weight(.bold))

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(AppThemePreset.allCases) { preset in
                                presetCard(preset, selected: t.preset == preset)
                            }
                        }
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    // 3. 明日香 / 绫波丽 多图漫画壁纸墙
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("🖼️ 内置黑白漫画画廊（也可追加相册图）")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            Text(t.photoFilenames.isEmpty ? "内置 4 张" : "自选 \(t.photoFilenames.count) 张")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Text("已内置 4 张高对比纯黑白日漫插画（初号机模式显示全部 4 格拼贴，明日香 02 / 绫波丽 00 模式自动切换专属双格！）。如需换自己的图，点下方即可追加。")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        // 当未自定义相册图时，直接预览展示内置的 4 张黑白日漫插画！
                        if t.photoFilenames.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(["EvaMangaA1", "EvaMangaR1", "EvaMangaA2", "EvaMangaR2"], id: \.self) { asset in
                                        if let uiImg = UIImage(named: asset) {
                                            Image(uiImage: uiImg)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 78, height: 104)
                                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .stroke(Color.primary.opacity(0.30), lineWidth: 1.5)
                                                )
                                        }
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }

                        HStack(spacing: 8) {
                            PhotosPicker(
                                selection: $pickedItems,
                                maxSelectionCount: max(1, 8 - t.photoFilenames.count),
                                matching: .images
                            ) {
                                HStack(spacing: 6) {
                                    Image(systemName: "photo.badge.plus")
                                    Text("从相册添加明日香 / 绫波丽图")
                                }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(store.activeAccentColor)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            }
                            .disabled(t.photoFilenames.count >= 8)

                            if !t.photoFilenames.isEmpty {
                                Button("清空") {
                                    store.clearThemeWallpapers()
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.red)
                                .padding(.horizontal, 12)
                                .frame(height: 40)
                                .background(Color.red.opacity(0.10))
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            }
                        }

                        if !t.photoFilenames.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(t.photoFilenames, id: \.self) { fn in
                                        let previewImg = t.mangaFilterEnabled
                                            ? (store.wallpaperMonochromes[fn] ?? store.wallpaperOriginals[fn])
                                            : store.wallpaperOriginals[fn]
                                        if let uiImg = previewImg {
                                            ZStack(alignment: .topTrailing) {
                                                Image(uiImage: uiImg)
                                                    .resizable()
                                                    .scaledToFill()
                                                    .frame(width: 78, height: 104)
                                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                            .stroke(Color.primary.opacity(0.25), lineWidth: 1.5)
                                                    )

                                                Button {
                                                    store.removeThemeWallpaper(filename: fn)
                                                } label: {
                                                    Image(systemName: "xmark.circle.fill")
                                                        .font(.callout)
                                                        .foregroundStyle(.white, .black.opacity(0.8))
                                                        .padding(3)
                                                }
                                            }
                                        }
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    // 4. 黑白漫画滤镜 & 排布微调
                    VStack(alignment: .leading, spacing: 12) {
                        Text("⚙️ 漫画画面微调")
                            .font(.subheadline.weight(.bold))

                        Toggle("一键黑白高对比漫画滤镜（彩图秒变日漫）", isOn: Binding(
                            get: { store.theme.mangaFilterEnabled },
                            set: { v in store.updateTheme { $0.mangaFilterEnabled = v } }
                        ))
                        .font(.footnote)

                        Toggle("漫画网点 + 速度线 + EVA 警戒斜条", isOn: Binding(
                            get: { store.theme.showHalftoneAndLines },
                            set: { v in store.updateTheme { $0.showHalftoneAndLines = v } }
                        ))
                        .font(.footnote)

                        if imgs.count >= 2 {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("多张漫画排布方式")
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
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("漫画背景显眼度")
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
                                in: 0.25...0.88,
                                step: 0.03
                            )
                            .tint(store.activeAccentColor)
                        }
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("🎨 EVA 黑白漫画主题")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onChange(of: pickedItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                Task {
                    var loaded: [UIImage] = []
                    for item in newItems {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let img = UIImage(data: data) {
                            loaded.append(img)
                        }
                    }
                    pickedItems = []
                    if !loaded.isEmpty {
                        store.addThemeWallpapers(loaded)
                    }
                }
            }
        }
    }

    private func presetCard(_ preset: AppThemePreset, selected: Bool) -> some View {
        let swatchColors: [Color] = {
            switch preset {
            case .evaManga: return [Color(red: 0.48, green: 0.22, blue: 0.92), Color(red: 0.20, green: 0.96, blue: 0.56)]
            case .evaAsuka: return [Color(red: 0.92, green: 0.14, blue: 0.20), Color(red: 1.00, green: 0.60, blue: 0.14)]
            case .evaRei:   return [Color(red: 0.10, green: 0.58, blue: 0.90), Color(red: 0.72, green: 0.95, blue: 1.00)]
            case .classic:  return [Color(red: 0.04, green: 0.64, blue: 0.42), Color(red: 0.06, green: 0.65, blue: 0.91)]
            }
        }()

        return Button {
            store.updateTheme { $0.preset = preset }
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
            .background(selected ? swatchColors[0].opacity(0.12) : Color(.tertiarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? swatchColors[0] : Color.clear, lineWidth: 1.8)
            )
        }
        .buttonStyle(.plain)
    }
}
