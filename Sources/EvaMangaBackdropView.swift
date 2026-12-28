import SwiftUI
import UIKit

/// 严格还原贞本义行 EVA 漫画扉页风格的 `[STAGE.22] 明日香攻擊` 章节徽章组件
struct EvaMangaStageBadge: View {
    let stageCode: String
    let title: String
    var lightPaperMode: Bool = true
    var compact: Bool = false

    var body: some View {
        let spacing: CGFloat = compact ? 5 : 7
        let codeSize: CGFloat = compact ? 10 : 12
        let titleSize: CGFloat = compact ? 12 : 15
        let codeHPad: CGFloat = compact ? 4 : 6
        let codeVPad: CGFloat = compact ? 1.5 : 2.5
        let codeStrokeW: CGFloat = compact ? 1.4 : 1.8
        let boxHPad: CGFloat = compact ? 6 : 8
        let boxVPad: CGFloat = compact ? 3.5 : 5

        let inkColor: Color = lightPaperMode ? Color.black : Color.white
        let codeFill: Color = lightPaperMode ? Color.white : Color.black
        let outerFill: Color = lightPaperMode ? Color.white.opacity(0.92) : Color.black.opacity(0.76)
        let outerStroke: Color = lightPaperMode ? Color.black.opacity(0.88) : Color.white.opacity(0.45)
        let shadowColor: Color = Color.black.opacity(lightPaperMode ? 0.16 : 0.45)

        return HStack(spacing: spacing) {
            Text(stageCode)
                .font(.system(size: codeSize, weight: .black, design: .monospaced))
                .tracking(-0.3)
                .foregroundStyle(inkColor)
                .padding(.horizontal, codeHPad)
                .padding(.vertical, codeVPad)
                .background(codeFill)
                .overlay(Rectangle().stroke(inkColor, lineWidth: codeStrokeW))

            Text(title)
                .font(.system(size: titleSize, weight: .bold, design: .serif))
                .foregroundStyle(inkColor)
                .lineLimit(1)
        }
        .padding(.horizontal, boxHPad)
        .padding(.vertical, boxVPad)
        .background(outerFill)
        .overlay(Rectangle().stroke(outerStroke, lineWidth: 1.2))
        .shadow(color: shadowColor, radius: 0, x: 2, y: 2)
    }
}

/// EVA 贞本义行黑白漫画扉页背景引擎：
/// - 完整还原 9 张纯白纸黑墨 `STAGE.XX` 原画扉页，不破坏线条与网点层次
/// - 支持「白纸原画模式」（默认，与 9 张模板一致）与「暗墨夜充护眼模式」
/// - 支持「完整单页扉页」与「多格日漫分镜拼贴」
struct EvaMangaBackdropView: View {
    let theme: ThemeSettings
    let images: [UIImage]
    let isCharging: Bool
    var isFullScreen: Bool = false
    var lightPaperMode: Bool = true

    private var accentNeon: Color {
        switch theme.preset {
        case .evaManga: return Color(red: 0.48, green: 0.24, blue: 0.92)
        case .evaAsuka: return Color(red: 0.92, green: 0.14, blue: 0.20)
        case .evaRei:   return Color(red: 0.08, green: 0.62, blue: 0.92)
        case .classic:  return Color(red: 0.14, green: 0.90, blue: 0.58)
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 纸基底色：白纸原画 vs 暗墨夜充
                if lightPaperMode {
                    Color(white: 0.985)
                } else {
                    Color(red: 0.06, green: 0.065, blue: 0.08)
                }

                if !images.isEmpty {
                    mangaArtworkLayer(size: geo.size)
                        .opacity(effectiveArtworkOpacity)
                        .contrast(lightPaperMode ? 1.06 : 1.12)
                        .brightness(lightPaperMode ? 0.0 : -0.14)
                }

                // 可选漫画网点 + 警戒斜条（默认关闭，保持原画纯净；开启时叠加经典 EVA 元素）
                if theme.showHalftoneAndLines && theme.preset.isEvaStyle {
                    mangaHalftoneOverlay(size: geo.size)
                    VStack {
                        hazardStripeBar(height: isFullScreen ? 7 : 4.5)
                            .opacity(isCharging ? 0.80 : 0.42)
                        Spacer()
                        hazardStripeBar(height: isFullScreen ? 7 : 4.5)
                            .opacity(isCharging ? 0.72 : 0.36)
                    }
                }

                // 轻量化可读性护眼过渡层：白纸模式下绝不压暗原画，只在卡片边缘做柔和纸雾衔接
                if lightPaperMode {
                    if isFullScreen {
                        // 全屏模式仅在极顶/极底保留轻微纸面过渡，中间 80% 完全清晰展示原画！
                        LinearGradient(
                            gradient: Gradient(stops: [
                                .init(color: Color.white.opacity(0.42), location: 0.0),
                                .init(color: Color.white.opacity(0.04), location: 0.18),
                                .init(color: Color.clear, location: 0.50),
                                .init(color: Color.white.opacity(0.06), location: 0.80),
                                .init(color: Color.white.opacity(0.50), location: 1.0)
                            ]),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    } else {
                        // 首页卡片：左侧微微柔白承托 3D 电池，右侧完全锐利展示明日香/绫波丽人物！
                        LinearGradient(
                            gradient: Gradient(stops: [
                                .init(color: Color.white.opacity(0.36), location: 0.0),
                                .init(color: Color.white.opacity(0.14), location: 0.48),
                                .init(color: Color.white.opacity(0.04), location: 1.0)
                            ]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    }
                } else {
                    // 暗墨夜充护眼遮罩
                    LinearGradient(
                        colors: [
                            Color.black.opacity(isFullScreen ? 0.48 : 0.54),
                            Color.black.opacity(isFullScreen ? 0.34 : 0.46),
                            Color.black.opacity(isFullScreen ? 0.60 : 0.62)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        }
        .clipped()
    }

    private var effectiveArtworkOpacity: Double {
        let base = max(0.35, min(1.0, theme.backdropOpacity))
        return lightPaperMode ? base : min(0.72, base * 0.72)
    }

    // MARK: - 单页完整扉页 & 多格日漫分镜渲染（全部顶部对齐防切脸！）
    @ViewBuilder
    private func mangaArtworkLayer(size: CGSize) -> some View {
        let count = images.count

        if theme.layout == .single || count == 1 {
            let img = images[0]
            if isFullScreen {
                // 全屏模式完整展现整页漫画构图（含人物全身与 STAGE.XX 章节标题）
                ZStack {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .opacity(0.16)
                        .blur(radius: 6)
                        .clipped()

                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(width: size.width, height: size.height)
                }
            } else {
                // 首页卡片按顶部对齐铺满，保证明日香/绫波丽面部与眼神始终落在构图黄金位
                Color.clear
                    .frame(width: size.width, height: size.height)
                    .overlay(alignment: .top) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                    }
                    .clipped()
            }
        } else if count == 2 {
            // 双格日漫斜切分镜
            let imgA = images[0]
            let imgB = images[1]
            ZStack {
                topAlignedCell(imgA, width: size.width, height: size.height)
                    .clipShape(DiagonalPanelShape(isTopLeft: true))

                topAlignedCell(imgB, width: size.width, height: size.height)
                    .clipShape(DiagonalPanelShape(isTopLeft: false))

                // 漫画双轨黑墨斜切分格线
                Path { p in
                    p.move(to: CGPoint(x: size.width * 0.62, y: 0))
                    p.addLine(to: CGPoint(x: size.width * 0.38, y: size.height))
                }
                .stroke(Color.black, lineWidth: 7.5)
                Path { p in
                    p.move(to: CGPoint(x: size.width * 0.62, y: 0))
                    p.addLine(to: CGPoint(x: size.width * 0.38, y: size.height))
                }
                .stroke(Color.white, lineWidth: 3.0)
            }
        } else if count == 3 {
            let gap: CGFloat = 5
            let leftW = size.width * 0.50 - gap * 0.5
            let rightW = size.width - leftW - gap
            let halfH = (size.height - gap) * 0.5

            HStack(spacing: gap) {
                framedMangaCell(images[0], width: leftW, height: size.height)
                VStack(spacing: gap) {
                    framedMangaCell(images[1], width: rightW, height: halfH)
                    framedMangaCell(images[2], width: rightW, height: halfH)
                }
            }
            .padding(gap)
            .background(Color.white)
        } else {
            // 经典四格不对称漫画扉页拼贴
            let gap: CGFloat = 5
            let innerW = max(1, size.width - gap * 2)
            let innerH = max(1, size.height - gap * 2)
            let topH = innerH * 0.50 - gap * 0.5
            let botH = innerH - topH - gap

            VStack(spacing: gap) {
                HStack(spacing: gap) {
                    framedMangaCell(images[0], width: innerW * 0.54 - gap * 0.5, height: topH)
                    framedMangaCell(images[1], width: innerW * 0.46 - gap * 0.5, height: topH)
                }
                HStack(spacing: gap) {
                    framedMangaCell(images[2], width: innerW * 0.46 - gap * 0.5, height: botH)
                    framedMangaCell(images[3], width: innerW * 0.54 - gap * 0.5, height: botH)
                }
            }
            .padding(gap)
            .background(Color.white)
        }
    }

    private func topAlignedCell(_ img: UIImage, width: CGFloat, height: CGFloat) -> some View {
        Color.clear
            .frame(width: max(1, width), height: max(1, height))
            .overlay(alignment: .top) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
    }

    private func framedMangaCell(_ img: UIImage, width: CGFloat, height: CGFloat) -> some View {
        topAlignedCell(img, width: width, height: height)
            .overlay(
                Rectangle()
                    .stroke(Color.black, lineWidth: 2.2)
            )
    }

    // MARK: - 可选日漫网点与 EVA 警戒条叠加
    private func mangaHalftoneOverlay(size: CGSize) -> some View {
        Canvas { ctx, s in
            let step: CGFloat = isFullScreen ? 13 : 11
            var dotPath = Path()
            var y: CGFloat = 6
            while y < s.height {
                let edgeFactor = abs((y / max(1, s.height)) - 0.5) * 2.0
                let r = CGFloat(0.55 + edgeFactor * 1.05)
                var x: CGFloat = (Int(y / step) % 2 == 0) ? 4 : (4 + step * 0.5)
                while x < s.width {
                    dotPath.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                    x += step
                }
                y += step
            }
            ctx.fill(dotPath, with: .color((lightPaperMode ? Color.black : Color.white).opacity(0.08)))
        }
    }

    private func hazardStripeBar(height: CGFloat) -> some View {
        Canvas { ctx, s in
            let stripeW: CGFloat = height * 1.9
            var x: CGFloat = -s.height * 2
            var index = 0
            while x < s.width + s.height * 2 {
                if index % 2 == 0 {
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: s.height))
                    p.addLine(to: CGPoint(x: x + s.height, y: 0))
                    p.addLine(to: CGPoint(x: x + s.height + stripeW * 0.55, y: 0))
                    p.addLine(to: CGPoint(x: x + stripeW * 0.55, y: s.height))
                    p.closeSubpath()
                    ctx.fill(p, with: .color(accentNeon))
                }
                x += stripeW
                index += 1
            }
        }
        .frame(height: height)
        .background(Color.black.opacity(0.82))
    }
}

private struct DiagonalPanelShape: Shape {
    let isTopLeft: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if isTopLeft {
            p.move(to: CGPoint(x: 0, y: 0))
            p.addLine(to: CGPoint(x: rect.width * 0.62, y: 0))
            p.addLine(to: CGPoint(x: rect.width * 0.38, y: rect.height))
            p.addLine(to: CGPoint(x: 0, y: rect.height))
            p.closeSubpath()
        } else {
            p.move(to: CGPoint(x: rect.width * 0.62, y: 0))
            p.addLine(to: CGPoint(x: rect.width, y: 0))
            p.addLine(to: CGPoint(x: rect.width, y: rect.height))
            p.addLine(to: CGPoint(x: rect.width * 0.38, y: rect.height))
            p.closeSubpath()
        }
        return p
    }
}

/// 页面底层的 EVA 单行本漫画纸背景（柔淡原画水印 + 细腻网点纸质感）
struct MangaPagePaperBackground: View {
    let enabled: Bool
    var assetName: String? = "EvaStage22"
    var lightPaperMode: Bool = true

    var body: some View {
        if enabled {
            ZStack {
                Color(.systemGroupedBackground)

                if let name = assetName, let ui = UIImage(named: name) {
                    GeometryReader { geo in
                        Image(uiImage: ui)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .opacity(lightPaperMode ? 0.085 : 0.06)
                            .clipped()
                    }
                }

                Canvas { ctx, size in
                    let step: CGFloat = 18
                    var dots = Path()
                    var y: CGFloat = 9
                    while y < size.height {
                        var x: CGFloat = (Int(y / step) % 2 == 0) ? 9 : 18
                        while x < size.width {
                            dots.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                            x += step
                        }
                        y += step
                    }
                    ctx.fill(dots, with: .color(Color.primary.opacity(0.045)))
                }
            }
            .ignoresSafeArea()
        } else {
            Color(.systemGroupedBackground).ignoresSafeArea()
        }
    }
}
