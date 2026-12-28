import SwiftUI
import UIKit

/// EVA 黑白漫画风主题背景引擎：
/// - 支持 0 张图时渲染原生高对比日漫分格 + 网点 + 速度线 + 六边形力场网格 + 警戒斜条
/// - 支持 1~8 张自定义相册图片（如明日香/绫波丽）自动组成斜切日漫多格拼贴或单张轮播
struct EvaMangaBackdropView: View {
    let theme: ThemeSettings
    let images: [UIImage]
    let isCharging: Bool
    var isFullScreen: Bool = false

    private var accentNeon: Color {
        switch theme.preset {
        case .evaManga: return Color(red: 0.22, green: 1.00, blue: 0.56) // 初号机荧光绿
        case .evaAsuka: return Color(red: 1.00, green: 0.24, blue: 0.24) // 二号机炽红
        case .evaRei:   return Color(red: 0.35, green: 0.88, blue: 1.00) // 零号机冰蓝
        case .classic:  return Color(red: 0.14, green: 0.90, blue: 0.58)
        }
    }

    private var secondaryAccent: Color {
        switch theme.preset {
        case .evaManga: return Color(red: 0.54, green: 0.26, blue: 0.96) // 初号机紫
        case .evaAsuka: return Color(red: 1.00, green: 0.62, blue: 0.14) // 二号机琥珀橙
        case .evaRei:   return Color(red: 0.88, green: 0.96, blue: 1.00) // 零号机纯白
        case .classic:  return Color(red: 0.06, green: 0.65, blue: 0.90)
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 基础深墨纸底色
                Color(red: 0.05, green: 0.06, blue: 0.08)

                if !images.isEmpty {
                    userMangaPhotosLayer(size: geo.size)
                        .opacity(max(0.22, min(0.92, theme.backdropOpacity)))
                } else {
                    proceduralMangaMechaLayer(size: geo.size)
                }

                // 漫画网点 + 速度线 + 警戒斜条纹理叠加层
                if theme.showHalftoneAndLines && theme.preset.isEvaStyle {
                    mangaTextureOverlay(size: geo.size)
                }

                // 智能暗角遮罩：既清晰展现黑白漫画角色细节，又保证 3D 电池与文字高对比可读
                LinearGradient(
                    colors: [
                        Color.black.opacity(isFullScreen ? 0.34 : 0.42),
                        Color.black.opacity(images.isEmpty ? 0.18 : (isFullScreen ? 0.22 : 0.36)),
                        Color.black.opacity(isFullScreen ? 0.50 : 0.54)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // EVA 主题霓虹氛围边缘微光
                if theme.preset.isEvaStyle {
                    RadialGradient(
                        colors: [
                            accentNeon.opacity(isCharging ? 0.16 : 0.07),
                            secondaryAccent.opacity(isCharging ? 0.10 : 0.04),
                            Color.clear
                        ],
                        center: isFullScreen ? .center : UnitPoint(x: 0.24, y: 0.52),
                        startRadius: 10,
                        endRadius: max(geo.size.width, geo.size.height) * 0.72
                    )
                }

                // 顶部与底部 EVA 警示斜纹装饰条
                if theme.showHalftoneAndLines && theme.preset.isEvaStyle {
                    VStack {
                        hazardStripeBar(height: isFullScreen ? 8 : 5)
                            .opacity(isCharging ? 0.82 : 0.45)
                        Spacer()
                        hazardStripeBar(height: isFullScreen ? 8 : 5)
                            .opacity(isCharging ? 0.72 : 0.38)
                    }
                }
            }
        }
        .clipped()
    }

    // MARK: - 自定义多图日漫分格拼贴（支持 1 / 2 / 3 / 4+ 张明日香与绫波丽图片！）
    @ViewBuilder
    private func userMangaPhotosLayer(size: CGSize) -> some View {
        let count = images.count
        let startIdx = count > 0 ? (theme.activeSingleIndex % count) : 0

        if theme.layout == .single || count == 1 {
            let img = images[startIdx]
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
        } else if count == 2 {
            // 2 张图：经典斜切双分格漫画（例如左上明日香 + 右下绫波丽！）
            let imgA = images[startIdx]
            let imgB = images[(startIdx + 1) % count]
            ZStack {
                Image(uiImage: imgA)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .clipShape(DiagonalPanelShape(isTopLeft: true))

                Image(uiImage: imgB)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .clipShape(DiagonalPanelShape(isTopLeft: false))

                // 粗黑+白日漫分格斜分割线
                Path { p in
                    p.move(to: CGPoint(x: size.width * 0.64, y: 0))
                    p.addLine(to: CGPoint(x: size.width * 0.36, y: size.height))
                }
                .stroke(Color.black, lineWidth: 7)
                Path { p in
                    p.move(to: CGPoint(x: size.width * 0.64, y: 0))
                    p.addLine(to: CGPoint(x: size.width * 0.36, y: size.height))
                }
                .stroke(Color.white.opacity(0.92), lineWidth: 2.5)
            }
        } else if count == 3 {
            // 3 张图：左侧大立格 + 右侧上下双格日漫排布
            let img0 = images[startIdx]
            let img1 = images[(startIdx + 1) % count]
            let img2 = images[(startIdx + 2) % count]
            let gap: CGFloat = 4
            let leftW = size.width * 0.50 - gap * 0.5
            let rightW = size.width - leftW - gap
            let halfH = (size.height - gap) * 0.5

            HStack(spacing: gap) {
                mangaCell(img0, width: leftW, height: size.height)
                VStack(spacing: gap) {
                    mangaCell(img1, width: rightW, height: halfH)
                    mangaCell(img2, width: rightW, height: halfH)
                }
            }
            .background(Color.white.opacity(0.9))
        } else {
            // 4 张及以上：不对称日漫四格拼贴（同时铺满明日香 + 绫波丽！）
            let img0 = images[startIdx]
            let img1 = images[(startIdx + 1) % count]
            let img2 = images[(startIdx + 2) % count]
            let img3 = images[(startIdx + 3) % count]
            let gap: CGFloat = 4
            let topH = size.height * 0.48 - gap * 0.5
            let botH = size.height - topH - gap

            VStack(spacing: gap) {
                HStack(spacing: gap) {
                    mangaCell(img0, width: size.width * 0.56 - gap * 0.5, height: topH)
                    mangaCell(img1, width: size.width * 0.44 - gap * 0.5, height: topH)
                }
                HStack(spacing: gap) {
                    mangaCell(img2, width: size.width * 0.44 - gap * 0.5, height: botH)
                    mangaCell(img3, width: size.width * 0.56 - gap * 0.5, height: botH)
                }
            }
            .background(Color.white.opacity(0.9))
        }
    }

    private func mangaCell(_ img: UIImage, width: CGFloat, height: CGFloat) -> some View {
        Image(uiImage: img)
            .resizable()
            .scaledToFill()
            .frame(width: max(1, width), height: max(1, height))
            .clipped()
            .overlay(
                Rectangle()
                    .stroke(Color.black, lineWidth: 2.2)
            )
    }

    // MARK: - 默认内置原创黑白漫画机甲分格底纹（未选相册图时也有浓郁 EVA 日漫感）
    private func proceduralMangaMechaLayer(size: CGSize) -> some View {
        Canvas { ctx, s in
            // 1. 黑白日漫分格纸底
            ctx.fill(
                Path(CGRect(origin: .zero, size: s)),
                with: .linearGradient(
                    Gradient(colors: [
                        Color(white: 0.14),
                        Color(white: 0.08),
                        Color(white: 0.12)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: s.width, y: s.height)
                )
            )

            // 2. 斜切漫画分格亮灰区块
            var upperPanel = Path()
            upperPanel.move(to: CGPoint(x: 0, y: 0))
            upperPanel.addLine(to: CGPoint(x: s.width * 0.72, y: 0))
            upperPanel.addLine(to: CGPoint(x: s.width * 0.42, y: s.height * 0.52))
            upperPanel.addLine(to: CGPoint(x: 0, y: s.height * 0.36))
            upperPanel.closeSubpath()
            ctx.fill(upperPanel, with: .color(.white.opacity(0.08)))
            ctx.stroke(upperPanel, with: .color(.white.opacity(0.28)), lineWidth: 2)

            var lowerPanel = Path()
            lowerPanel.move(to: CGPoint(x: s.width, y: s.height * 0.32))
            lowerPanel.addLine(to: CGPoint(x: s.width, y: s.height))
            lowerPanel.addLine(to: CGPoint(x: s.width * 0.35, y: s.height))
            lowerPanel.addLine(to: CGPoint(x: s.width * 0.56, y: s.height * 0.46))
            lowerPanel.closeSubpath()
            ctx.fill(lowerPanel, with: .color(.white.opacity(0.05)))
            ctx.stroke(lowerPanel, with: .color(.white.opacity(0.22)), lineWidth: 1.8)

            // 3. 六边形 AT 力场蜂窝网格（EVA 标志性几何视觉元素）
            let hexR: CGFloat = isFullScreen ? 24 : 18
            let dx = hexR * 1.5
            let dy = hexR * sqrt(3.0)
            var hexPath = Path()
            var col = 0
            var x: CGFloat = -hexR
            while x < s.width + hexR {
                let yOffset: CGFloat = (col % 2 == 0) ? 0 : dy * 0.5
                var y: CGFloat = -hexR + yOffset
                while y < s.height + hexR {
                    // 只在右侧和角落稀疏绘制形成漫画网底层次
                    if x > s.width * 0.35 || y < s.height * 0.35 {
                        addHexagon(to: &hexPath, center: CGPoint(x: x, y: y), radius: hexR * 0.92)
                    }
                    y += dy
                }
                x += dx
                col += 1
            }
            ctx.stroke(hexPath, with: .color(accentNeon.opacity(0.14)), lineWidth: 0.9)

            // 4. 漫画集中线 / 速度线（从电池中心向外放射）
            let center = isFullScreen
                ? CGPoint(x: s.width * 0.5, y: s.height * 0.46)
                : CGPoint(x: s.width * 0.25, y: s.height * 0.50)
            let maxR = hypot(s.width, s.height)
            var speedLines = Path()
            for i in 0..<42 {
                let angle = Double(i) / 42.0 * 2.0 * .pi
                let innerR = maxR * (i % 3 == 0 ? 0.24 : 0.34)
                let p1 = CGPoint(x: center.x + CGFloat(cos(angle)) * innerR, y: center.y + CGFloat(sin(angle)) * innerR)
                let p2 = CGPoint(x: center.x + CGFloat(cos(angle)) * maxR, y: center.y + CGFloat(sin(angle)) * maxR)
                speedLines.move(to: p1)
                speedLines.addLine(to: p2)
            }
            ctx.stroke(speedLines, with: .color(.white.opacity(0.10)), lineWidth: 1.0)
        }
        .overlay(alignment: .bottomTrailing) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(theme.preset.shortCode)
                    .font(.system(size: isFullScreen ? 15 : 10, weight: .black, design: .monospaced))
                    .foregroundStyle(accentNeon.opacity(0.32))
                Text(isCharging ? "EXTERNAL POWER SUPPLY" : "INTERNAL BATTERY MODE")
                    .font(.system(size: isFullScreen ? 11 : 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.24))
            }
            .padding(.trailing, 14)
            .padding(.bottom, isFullScreen ? 18 : 12)
        }
    }

    // MARK: - 漫画半调网点（Halftone Dots）+ 锐利墨线边框叠加层
    private func mangaTextureOverlay(size: CGSize) -> some View {
        Canvas { ctx, s in
            // 半调网点纸纹理（上下边缘浓、中间稀，保留主体通透）
            let step: CGFloat = isFullScreen ? 12 : 10
            var dotPath = Path()
            var y: CGFloat = 6
            while y < s.height {
                let edgeFactor = abs((y / max(1, s.height)) - 0.5) * 2.0 // 0 中心 -> 1 边缘
                let r = CGFloat(0.65 + edgeFactor * 1.15)
                var x: CGFloat = (Int(y / step) % 2 == 0) ? 4 : (4 + step * 0.5)
                while x < s.width {
                    dotPath.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                    x += step
                }
                y += step
            }
            ctx.fill(dotPath, with: .color(.white.opacity(images.isEmpty ? 0.08 : 0.11)))
        }
    }

    // MARK: - EVA 警示斜纹条（Caution Hazard Stripes）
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
        .background(Color.black.opacity(0.75))
    }

    private func addHexagon(to path: inout Path, center: CGPoint, radius: CGFloat) {
        for i in 0..<6 {
            let angle = Double(i) * .pi / 3.0
            let pt = CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
    }
}

private struct DiagonalPanelShape: Shape {
    let isTopLeft: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if isTopLeft {
            p.move(to: CGPoint(x: 0, y: 0))
            p.addLine(to: CGPoint(x: rect.width * 0.64, y: 0))
            p.addLine(to: CGPoint(x: rect.width * 0.36, y: rect.height))
            p.addLine(to: CGPoint(x: 0, y: rect.height))
            p.closeSubpath()
        } else {
            p.move(to: CGPoint(x: rect.width * 0.64, y: 0))
            p.addLine(to: CGPoint(x: rect.width, y: 0))
            p.addLine(to: CGPoint(x: rect.width, y: rect.height))
            p.addLine(to: CGPoint(x: rect.width * 0.36, y: rect.height))
            p.closeSubpath()
        }
        return p
    }
}

/// 页面底层的 EVA 黑白漫画背景纸（带柔和漫画角色暗纹 + 半调网点纸质感）
struct MangaPagePaperBackground: View {
    let enabled: Bool
    var preset: AppThemePreset = .evaManga

    var body: some View {
        if enabled {
            let bgAssetName: String = {
                switch preset {
                case .evaAsuka: return "EvaMangaA1"
                case .evaRei:   return "EvaMangaR1"
                default:        return "EvaMangaR2"
                }
            }()
            ZStack {
                Color(.systemGroupedBackground)
                if let ui = UIImage(named: bgAssetName) {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFill()
                        .opacity(0.11)
                        .clipped()
                }
                Canvas { ctx, size in
                    let step: CGFloat = 18
                    var dots = Path()
                    var y: CGFloat = 9
                    while y < size.height {
                        var x: CGFloat = (Int(y / step) % 2 == 0) ? 9 : 18
                        while x < size.width {
                            dots.addEllipse(in: CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8))
                            x += step
                        }
                        y += step
                    }
                    ctx.fill(dots, with: .color(Color.primary.opacity(0.055)))
                }
            }
            .ignoresSafeArea()
        } else {
            Color(.systemGroupedBackground).ignoresSafeArea()
        }
    }
}
