import SwiftUI
import UIKit

/// 3D 立体液态玻璃电池动画组件（纯 SwiftUI Metal Canvas + 3D 透视倾斜 + 液面椭圆 + 双层波浪 + 上升能量气泡）
struct LiquidBattery3DView: View {
    let level: Int            // 0...100
    let isCharging: Bool
    var showCenterLabel: Bool = true
    var interactiveTilt: Bool = true
    var themePreset: AppThemePreset = .evaManga
    var decimalLevelProvider: ((Date) -> Double)? = nil

    @State private var dragTiltX: Double = 0
    @State private var dragTiltY: Double = 0

    private func clampedFraction(for exactLevel: Double) -> Double {
        max(0.03, min(1.0, exactLevel / 100.0))
    }

    private var palette: (top: Color, mid: Color, deep: Color, glow: Color, foam: Color) {
        switch themePreset {
        case .evaAsuka:
            // 二号机 · 明日香：炽热红 + 金橙流光
            return isCharging
                ? (
                    top: Color(red: 1.00, green: 0.62, blue: 0.16),
                    mid: Color(red: 0.96, green: 0.18, blue: 0.22),
                    deep: Color(red: 0.44, green: 0.04, blue: 0.10),
                    glow: Color(red: 1.00, green: 0.26, blue: 0.22),
                    foam: Color(red: 1.00, green: 0.88, blue: 0.62)
                )
                : (
                    top: Color(red: 0.94, green: 0.34, blue: 0.32),
                    mid: Color(red: 0.72, green: 0.12, blue: 0.18),
                    deep: Color(red: 0.30, green: 0.04, blue: 0.09),
                    glow: Color(red: 0.92, green: 0.22, blue: 0.22),
                    foam: Color(red: 1.00, green: 0.76, blue: 0.72)
                )
        case .evaRei:
            // 零号机 · 绫波丽：纯净冰蓝 + 皓白微光
            return isCharging
                ? (
                    top: Color(red: 0.72, green: 0.97, blue: 1.00),
                    mid: Color(red: 0.16, green: 0.74, blue: 0.98),
                    deep: Color(red: 0.04, green: 0.28, blue: 0.56),
                    glow: Color(red: 0.38, green: 0.88, blue: 1.00),
                    foam: Color(red: 0.92, green: 0.99, blue: 1.00)
                )
                : (
                    top: Color(red: 0.52, green: 0.84, blue: 0.98),
                    mid: Color(red: 0.14, green: 0.50, blue: 0.82),
                    deep: Color(red: 0.05, green: 0.18, blue: 0.40),
                    glow: Color(red: 0.26, green: 0.72, blue: 0.98),
                    foam: Color(red: 0.82, green: 0.96, blue: 1.00)
                )
        case .evaManga:
            // 初号机 · 黑白漫画撞色：荧光霓虹绿 + 暗紫深底
            return isCharging
                ? (
                    top: Color(red: 0.38, green: 1.00, blue: 0.58),
                    mid: Color(red: 0.08, green: 0.86, blue: 0.44),
                    deep: Color(red: 0.22, green: 0.10, blue: 0.48),
                    glow: Color(red: 0.24, green: 1.00, blue: 0.58),
                    foam: Color(red: 0.82, green: 1.00, blue: 0.88)
                )
                : (
                    top: Color(red: 0.62, green: 0.42, blue: 1.00),
                    mid: Color(red: 0.38, green: 0.18, blue: 0.82),
                    deep: Color(red: 0.15, green: 0.06, blue: 0.36),
                    glow: Color(red: 0.54, green: 0.32, blue: 0.98),
                    foam: Color(red: 0.86, green: 0.78, blue: 1.00)
                )
        case .classic:
            if !isCharging {
                if level <= 20 {
                    return (
                        top: Color(red: 1.00, green: 0.42, blue: 0.36),
                        mid: Color(red: 0.90, green: 0.22, blue: 0.25),
                        deep: Color(red: 0.45, green: 0.08, blue: 0.14),
                        glow: Color(red: 1.00, green: 0.30, blue: 0.28),
                        foam: Color(red: 1.00, green: 0.72, blue: 0.68)
                    )
                }
                return (
                    top: Color(red: 0.28, green: 0.78, blue: 0.98),
                    mid: Color(red: 0.12, green: 0.52, blue: 0.90),
                    deep: Color(red: 0.05, green: 0.22, blue: 0.52),
                    glow: Color(red: 0.20, green: 0.68, blue: 1.00),
                    foam: Color(red: 0.72, green: 0.93, blue: 1.00)
                )
            }
            if level < 20 {
                return (
                    top: Color(red: 1.00, green: 0.62, blue: 0.20),
                    mid: Color(red: 0.96, green: 0.36, blue: 0.18),
                    deep: Color(red: 0.55, green: 0.12, blue: 0.10),
                    glow: Color(red: 1.00, green: 0.50, blue: 0.20),
                    foam: Color(red: 1.00, green: 0.86, blue: 0.62)
                )
            } else if level < 80 {
                return (
                    top: Color(red: 0.26, green: 0.98, blue: 0.68),
                    mid: Color(red: 0.05, green: 0.78, blue: 0.48),
                    deep: Color(red: 0.02, green: 0.34, blue: 0.26),
                    glow: Color(red: 0.14, green: 0.94, blue: 0.62),
                    foam: Color(red: 0.76, green: 1.00, blue: 0.89)
                )
            } else {
                return (
                    top: Color(red: 0.36, green: 1.00, blue: 0.88),
                    mid: Color(red: 0.04, green: 0.84, blue: 0.66),
                    deep: Color(red: 0.02, green: 0.38, blue: 0.36),
                    glow: Color(red: 0.20, green: 0.98, blue: 0.84),
                    foam: Color(red: 0.82, green: 1.00, blue: 0.96)
                )
            }
        }
    }

    var body: some View {
        if interactiveTilt {
            batteryStage
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { val in
                            dragTiltX = max(-22, min(22, Double(val.translation.width) * 0.22))
                            dragTiltY = max(-14, min(14, -Double(val.translation.height) * 0.16))
                        }
                        .onEnded { _ in
                            withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) {
                                dragTiltX = 0
                                dragTiltY = 0
                            }
                        }
                )
        } else {
            batteryStage
        }
    }

    private var batteryStage: some View {
        TimelineView(.animation(minimumInterval: isCharging ? (1.0 / 60.0) : (1.0 / 24.0))) { timeline in
            let nowDate = timeline.date
            let t = nowDate.timeIntervalSinceReferenceDate
            let exactLevel = isCharging ? (decimalLevelProvider?(nowDate) ?? Double(level)) : Double(level)
            let clampedExact = max(0.0, min(100.0, exactLevel))
            let intPart = min(100, Int(clampedExact))
            let fracPart = intPart >= 100 ? 0 : min(99, max(0, Int((clampedExact - Double(intPart)) * 100.0)))
            let autoYaw = isCharging ? sin(t * 0.85) * 4.5 : sin(t * 0.45) * 1.8
            let autoPitch = isCharging ? cos(t * 0.65) * 2.2 : 0.0

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                ZStack {
                    // 底层立体投影与流体光晕
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [
                                    palette.glow.opacity(isCharging ? (0.48 + 0.14 * sin(t * 2.6)) : 0.22),
                                    palette.glow.opacity(0.08),
                                    Color.clear
                                ],
                                center: .center,
                                startRadius: 2,
                                endRadius: w * 0.62
                            )
                        )
                        .frame(width: w * 1.18, height: h * 0.22)
                        .offset(y: h * 0.44)
                        .blur(radius: 6)

                    // 主体 3D 玻璃液态电池绘制层
                    Canvas { ctx, size in
                        draw3DLiquidBattery(ctx: &ctx, size: size, time: t, fillFrac: clampedFraction(for: clampedExact))
                    }

                    // 中心玻璃态电量读数（充电时精确到两位小数持续跳动！）
                    if showCenterLabel {
                        VStack(spacing: 2) {
                            if isCharging {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: max(13, w * 0.16), weight: .heavy))
                                    .foregroundStyle(
                                        LinearGradient(
                                            colors: [.white, palette.foam],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .shadow(color: palette.glow.opacity(0.85), radius: 8)
                                    .scaleEffect(1.0 + 0.07 * sin(t * 3.8))

                                HStack(alignment: .firstTextBaseline, spacing: 0) {
                                    Text("\(intPart)")
                                        .font(.system(size: max(17, w * 0.23), weight: .heavy, design: .rounded))
                                        .foregroundStyle(.white)
                                    Text(String(format: ".%02d", fracPart))
                                        .font(.system(size: max(11, w * 0.135), weight: .bold, design: .rounded))
                                        .foregroundStyle(palette.foam)
                                    Text("%")
                                        .font(.system(size: max(10, w * 0.115), weight: .bold, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.88))
                                }
                                .monospacedDigit()
                                .shadow(color: .black.opacity(0.62), radius: 5, y: 2)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                                .padding(.horizontal, 6)
                            } else {
                                Text("\(level)%")
                                    .font(.system(size: max(18, w * 0.25), weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.55), radius: 5, y: 2)
                            }
                        }
                        .offset(y: h * 0.04)
                    }
                }
                .rotation3DEffect(.degrees(autoYaw + dragTiltX), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                .rotation3DEffect(.degrees(autoPitch + dragTiltY), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
            }
        }
    }

    private func draw3DLiquidBattery(ctx: inout GraphicsContext, size: CGSize, time: Double, fillFrac: Double) {
        let w = size.width
        let h = size.height

        // 电池几何尺寸比例
        let capW = w * 0.38
        let capH = h * 0.085
        let capX = (w - capW) * 0.5
        let capY = h * 0.02

        let bodyX = w * 0.09
        let bodyY = capY + capH - h * 0.014
        let bodyW = w * 0.82
        let bodyH = h * 0.83
        let bodyR = bodyW * 0.22

        let bodyRect = CGRect(x: bodyX, y: bodyY, width: bodyW, height: bodyH)
        let bodyPath = Path(roundedRect: bodyRect, cornerRadius: bodyR)

        // 1. 顶部 3D 金属正极帽（圆柱高光渐变 + 顶面椭圆）
        let capRect = CGRect(x: capX, y: capY, width: capW, height: capH + h * 0.02)
        let capPath = Path(roundedRect: capRect, cornerRadius: capW * 0.22)
        ctx.fill(
            capPath,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: Color(red: 0.34, green: 0.42, blue: 0.50), location: 0.00),
                    .init(color: Color(red: 0.78, green: 0.85, blue: 0.91), location: 0.24),
                    .init(color: Color(red: 0.98, green: 0.99, blue: 1.00), location: 0.38),
                    .init(color: Color(red: 0.62, green: 0.70, blue: 0.78), location: 0.68),
                    .init(color: Color(red: 0.28, green: 0.35, blue: 0.43), location: 1.00)
                ]),
                startPoint: CGPoint(x: capX, y: capY),
                endPoint: CGPoint(x: capX + capW, y: capY)
            )
        )
        let capTopEllipse = Path(ellipseIn: CGRect(x: capX + capW * 0.08, y: capY + 1, width: capW * 0.84, height: capH * 0.36))
        ctx.fill(capTopEllipse, with: .color(.white.opacity(0.55)))

        // 2. 玻璃外壳内部深色背壁（营造真实透明圆柱空腔景深）
        ctx.fill(
            bodyPath,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: Color(red: 0.06, green: 0.14, blue: 0.20).opacity(0.92), location: 0.0),
                    .init(color: Color(red: 0.03, green: 0.09, blue: 0.14).opacity(0.86), location: 0.5),
                    .init(color: Color(red: 0.07, green: 0.16, blue: 0.22).opacity(0.94), location: 1.0)
                ]),
                startPoint: CGPoint(x: bodyRect.minX, y: bodyRect.midY),
                endPoint: CGPoint(x: bodyRect.maxX, y: bodyRect.midY)
            )
        )

        // 内腔顶部 3D 透视玻璃肩部椭圆环
        let topRimRect = CGRect(x: bodyX + bodyW * 0.07, y: bodyY + bodyH * 0.025, width: bodyW * 0.86, height: bodyW * 0.17)
        ctx.stroke(Path(ellipseIn: topRimRect), with: .color(.white.opacity(0.16)), lineWidth: 1.2)

        // 3. 内部液态腔体（带玻璃壁厚内缩）
        let inset = max(3.5, bodyW * 0.048)
        let innerRect = bodyRect.insetBy(dx: inset, dy: inset)
        let innerR = max(8, bodyR - inset * 0.75)
        let innerPath = Path(roundedRect: innerRect, cornerRadius: innerR)

        // 计算实时液面基准高度
        let liquidBaseY = innerRect.maxY - innerRect.height * CGFloat(fillFrac)
        let waveAmp: CGFloat = isCharging ? max(3.8, innerRect.width * 0.055) : max(1.6, innerRect.width * 0.022)
        let speed = isCharging ? 2.8 : 1.05

        ctx.drawLayer { layer in
            layer.clip(to: innerPath)

            // 3A. 后层深色透视波浪（制造前后液层景深）
            let backWave = makeWavePath(
                in: innerRect,
                baseY: liquidBaseY - waveAmp * 0.35,
                amplitude: waveAmp * 0.85,
                phase: -time * speed * 0.82 + 1.4,
                cycles: 1.15
            )
            layer.fill(
                backWave,
                with: .linearGradient(
                    Gradient(colors: [palette.mid.opacity(0.72), palette.deep.opacity(0.95)]),
                    startPoint: CGPoint(x: innerRect.midX, y: liquidBaseY - waveAmp),
                    endPoint: CGPoint(x: innerRect.midX, y: innerRect.maxY)
                )
            )

            // 3B. 前层发光立体液柱（水平圆柱光照 + 垂直景深渐变）
            let frontWave = makeWavePath(
                in: innerRect,
                baseY: liquidBaseY,
                amplitude: waveAmp,
                phase: time * speed,
                cycles: 1.05
            )
            layer.fill(
                frontWave,
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: palette.top, location: 0.0),
                        .init(color: palette.mid, location: 0.45),
                        .init(color: palette.deep, location: 1.0)
                    ]),
                    startPoint: CGPoint(x: innerRect.midX, y: liquidBaseY - waveAmp),
                    endPoint: CGPoint(x: innerRect.midX, y: innerRect.maxY)
                )
            )

            // 圆柱侧向 3D 体积光阴影（左亮右暗+左侧镜面流光，令液体呈 3D 柱状而非平面）
            layer.fill(
                frontWave,
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color.black.opacity(0.28), location: 0.00),
                        .init(color: Color.white.opacity(0.26), location: 0.24),
                        .init(color: Color.white.opacity(0.06), location: 0.50),
                        .init(color: Color.black.opacity(0.18), location: 0.84),
                        .init(color: Color.black.opacity(0.38), location: 1.00)
                    ]),
                    startPoint: CGPoint(x: innerRect.minX, y: innerRect.midY),
                    endPoint: CGPoint(x: innerRect.maxX, y: innerRect.midY)
                )
            )

            // 3C. 液面 3D 立体椭圆高光面（最关键的 3D 立体感来源！）
            if fillFrac < 0.985 {
                let meniscusH = max(8.0, innerRect.width * 0.175)
                let waveCenterOffset = CGFloat(sin(time * speed + 1.1)) * waveAmp * 0.42
                let meniscusRect = CGRect(
                    x: innerRect.minX + 1.5,
                    y: liquidBaseY - meniscusH * 0.5 + waveCenterOffset,
                    width: innerRect.width - 3.0,
                    height: meniscusH
                )
                let meniscusPath = Path(ellipseIn: meniscusRect)
                layer.fill(
                    meniscusPath,
                    with: .radialGradient(
                        Gradient(colors: [
                            palette.foam.opacity(isCharging ? 0.92 : 0.72),
                            palette.top.opacity(0.75),
                            palette.mid.opacity(0.38)
                        ]),
                        center: CGPoint(x: meniscusRect.minX + meniscusRect.width * 0.36, y: meniscusRect.midY),
                        startRadius: 1,
                        endRadius: meniscusRect.width * 0.62
                    )
                )
                layer.stroke(meniscusPath, with: .color(.white.opacity(isCharging ? 0.72 : 0.42)), lineWidth: 1.1)
            }

            // 3D. 充电态：上升 3D 能量气泡与底部发光核心
            if isCharging {
                let bottomGlowRect = CGRect(
                    x: innerRect.minX,
                    y: innerRect.maxY - innerRect.height * 0.25,
                    width: innerRect.width,
                    height: innerRect.height * 0.28
                )
                layer.fill(
                    Path(ellipseIn: bottomGlowRect),
                    with: .radialGradient(
                        Gradient(colors: [
                            palette.foam.opacity(0.45 + 0.15 * sin(time * 3.0)),
                            palette.glow.opacity(0.18),
                            Color.clear
                        ]),
                        center: CGPoint(x: innerRect.midX, y: innerRect.maxY),
                        startRadius: 2,
                        endRadius: innerRect.width * 0.65
                    )
                )

                // 14 颗程序化立体上升气泡
                let liquidHeight = max(12, innerRect.maxY - liquidBaseY)
                for i in 0..<14 {
                    let seed = Double(i + 1) * 1.6180339
                    let bubbleSpeed = 0.26 + (seed * 0.37).truncatingRemainder(dividingBy: 0.28)
                    let progress = (abs(time) * bubbleSpeed + (seed * 2.13).truncatingRemainder(dividingBy: 1.0)).truncatingRemainder(dividingBy: 1.0)
                    let y = innerRect.maxY - CGFloat(progress) * (liquidHeight - 4)
                    guard y > liquidBaseY + 3 else { continue }

                    let baseXFrac = 0.14 + (seed * 0.71).truncatingRemainder(dividingBy: 0.72)
                    let sway = sin(time * 2.4 + seed * 5.0) * Double(innerRect.width) * 0.055
                    let x = innerRect.minX + innerRect.width * CGFloat(baseXFrac) + CGFloat(sway)
                    let radius = CGFloat(2.2 + (seed * 3.3).truncatingRemainder(dividingBy: 4.0)) * CGFloat(1.0 - progress * 0.22)
                    let alpha = sin(progress * .pi) * 0.82

                    let bRect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    let bPath = Path(ellipseIn: bRect)
                    layer.fill(bPath, with: .color(palette.foam.opacity(alpha * 0.45)))
                    layer.stroke(bPath, with: .color(.white.opacity(alpha * 0.85)), lineWidth: 0.9)

                    // 气泡左上高光点
                    let specR = max(0.8, radius * 0.32)
                    let specRect = CGRect(x: x - radius * 0.45, y: y - radius * 0.45, width: specR * 2, height: specR * 2)
                    layer.fill(Path(ellipseIn: specRect), with: .color(.white.opacity(alpha)))
                }
            }

            // 底部圆柱圆弧折射光带
            let bottomRimRect = CGRect(
                x: innerRect.minX + innerRect.width * 0.08,
                y: innerRect.maxY - innerRect.width * 0.16,
                width: innerRect.width * 0.84,
                height: innerRect.width * 0.15
            )
            layer.stroke(Path(ellipseIn: bottomRimRect), with: .color(palette.foam.opacity(0.32)), lineWidth: 1.2)
        }

        // 4. 最前层 3D 曲面玻璃镜面高光柱（覆于液体上方，呈现厚实玻璃质感）
        ctx.drawLayer { glassLayer in
            glassLayer.clip(to: bodyPath)

            // 左侧主镜面玻璃反光条
            let leftHighlight = CGRect(
                x: bodyX + bodyW * 0.09,
                y: bodyY + bodyH * 0.04,
                width: bodyW * 0.16,
                height: bodyH * 0.90
            )
            glassLayer.fill(
                Path(roundedRect: leftHighlight, cornerRadius: leftHighlight.width * 0.5),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color.white.opacity(0.42), location: 0.0),
                        .init(color: Color.white.opacity(0.16), location: 0.55),
                        .init(color: Color.white.opacity(0.02), location: 1.0)
                    ]),
                    startPoint: CGPoint(x: leftHighlight.minX, y: leftHighlight.midY),
                    endPoint: CGPoint(x: leftHighlight.maxX, y: leftHighlight.midY)
                )
            )

            // 右侧细玻璃边缘折射高光
            let rightRim = CGRect(
                x: bodyX + bodyW * 0.87,
                y: bodyY + bodyH * 0.06,
                width: bodyW * 0.055,
                height: bodyH * 0.86
            )
            glassLayer.fill(
                Path(roundedRect: rightRim, cornerRadius: rightRim.width * 0.5),
                with: .linearGradient(
                    Gradient(colors: [Color.white.opacity(0.05), Color.white.opacity(0.28), Color.white.opacity(0.08)]),
                    startPoint: CGPoint(x: rightRim.midX, y: rightRim.minY),
                    endPoint: CGPoint(x: rightRim.midX, y: rightRim.maxY)
                )
            )

            // 顶部肩部玻璃柔和反光
            let topSheen = CGRect(x: bodyX + bodyW * 0.10, y: bodyY + 2, width: bodyW * 0.80, height: bodyH * 0.09)
            glassLayer.fill(
                Path(ellipseIn: topSheen),
                with: .linearGradient(
                    Gradient(colors: [Color.white.opacity(0.24), Color.clear]),
                    startPoint: CGPoint(x: topSheen.midX, y: topSheen.minY),
                    endPoint: CGPoint(x: topSheen.midX, y: topSheen.maxY)
                )
            )
        }

        // 5. 外部墨线轮廓 + 金属/玻璃双重描边（在白纸漫画扉页上也立体锐利）
        ctx.stroke(bodyPath, with: .color(Color.black.opacity(0.42)), lineWidth: 3.0)
        ctx.stroke(
            bodyPath,
            with: .linearGradient(
                Gradient(colors: [
                    Color.white.opacity(0.75),
                    palette.glow.opacity(isCharging ? 0.62 : 0.32),
                    Color.white.opacity(0.36)
                ]),
                startPoint: CGPoint(x: bodyRect.minX, y: bodyRect.minY),
                endPoint: CGPoint(x: bodyRect.maxX, y: bodyRect.maxY)
            ),
            lineWidth: 1.8
        )
    }

    private func makeWavePath(in rect: CGRect, baseY: CGFloat, amplitude: CGFloat, phase: Double, cycles: Double) -> Path {
        var path = Path()
        let steps = 40
        let startX = rect.minX - 2
        let endX = rect.maxX + 2
        let width = endX - startX

        path.move(to: CGPoint(x: startX, y: rect.maxY + 4))
        for i in 0...steps {
            let frac = Double(i) / Double(steps)
            let x = startX + width * CGFloat(frac)
            let angle = frac * cycles * 2.0 * .pi + phase
            let y = baseY + CGFloat(sin(angle)) * amplitude
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: endX, y: rect.maxY + 4))
        path.closeSubpath()
        return path
    }
}

/// 全屏沉浸式 3D 液态充电动画展示页（集成 9 张贞本义行 EVA 黑白漫画扉页 + 翻页切换 + 手指 3D 旋转）
struct FullScreenLiquidChargeView: View {
    @ObservedObject var store: ChargeStore
    @Environment(\.dismiss) private var dismiss
    @State private var showLocalThemeSheet = false

    var body: some View {
        let active = store.state.activeSession
        let liveEst = store.liveEstimate()
        let isCharging = active != nil
        let theme = store.theme
        let backdropImages = store.activeBackdropImages()
        let useMangaBg = theme.preset.isEvaStyle && !backdropImages.isEmpty
        let isLightPaper = store.isLightMangaPaper && useMangaBg
        let currentStage = store.currentMangaStage()
        let pos = store.currentMangaStagePosition()

        ZStack {
            if useMangaBg {
                EvaMangaBackdropView(
                    theme: theme,
                    images: backdropImages,
                    isCharging: isCharging,
                    isFullScreen: true,
                    lightPaperMode: isLightPaper
                )
                .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: isCharging
                        ? [Color(red: 0.02, green: 0.06, blue: 0.10), Color(red: 0.03, green: 0.13, blue: 0.16), Color(red: 0.02, green: 0.05, blue: 0.09)]
                        : [Color(red: 0.04, green: 0.07, blue: 0.12), Color(red: 0.07, green: 0.12, blue: 0.20), Color(red: 0.03, green: 0.06, blue: 0.10)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }

            VStack(spacing: 14) {
                // 顶部漫画扉页标题栏
                HStack(spacing: 10) {
                    if useMangaBg, let st = currentStage {
                        EvaMangaStageBadge(
                            stageCode: st.stageCode,
                            title: st.title,
                            lightPaperMode: isLightPaper,
                            compact: false
                        )
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.displayDeviceName)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white.opacity(0.95))
                            Text(isCharging ? "⚡ 正在充电 · 3D 液态监测" : "🔋 3D 液态电池预览")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }

                    Spacer()

                    Button {
                        showLocalThemeSheet = true
                    } label: {
                        Text("🎨 扉页")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(isLightPaper ? Color.white.opacity(0.92) : Color.black.opacity(0.50))
                            .foregroundStyle(isLightPaper ? Color.black : Color.white)
                            .overlay(
                                Rectangle()
                                    .stroke(isLightPaper ? Color.black : Color.white.opacity(0.4), lineWidth: 1.4)
                            )
                            .shadow(color: Color.black.opacity(isLightPaper ? 0.16 : 0.35), radius: 0, x: 2, y: 2)
                    }

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.black))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(isLightPaper ? Color.black : Color.black.opacity(0.55))
                            .overlay(
                                Rectangle()
                                    .stroke(isLightPaper ? Color.black : Color.white.opacity(0.4), lineWidth: 1.4)
                            )
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)

                Spacer()

                // 超大 3D 立体液态玻璃电池（支持手指自由 3D 倾斜 + 实时两位小数递增）
                LiquidBattery3DView(
                    level: store.liveBatteryPercent,
                    isCharging: isCharging,
                    showCenterLabel: true,
                    interactiveTilt: true,
                    themePreset: theme.preset,
                    decimalLevelProvider: { date in
                        store.smoothChargingPercent(at: date)
                    }
                )
                .frame(width: 210, height: 345)

                Text(isCharging ? "手指拖动可 3D 旋转 · 整数为系统真值，小数按实时速率递增" : "手指按住电池拖动可 3D 倾斜观察液态流动")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(isLightPaper ? Color.black.opacity(0.82) : Color.white.opacity(0.76))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(isLightPaper ? Color.white.opacity(0.86) : Color.black.opacity(0.42))
                    .overlay(
                        Rectangle()
                            .stroke(isLightPaper ? Color.black.opacity(0.75) : Color.white.opacity(0.22), lineWidth: 1.1)
                    )

                VStack(spacing: 8) {
                    if isCharging {
                        Text(ChargeFormatters.formatClock(liveEst?.elapsedSec ?? 0))
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isLightPaper ? Color.black : Color.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 6)
                            .background(isLightPaper ? Color.white.opacity(0.90) : Color.black.opacity(0.52))
                            .overlay(
                                Rectangle()
                                    .stroke(isLightPaper ? Color.black : Color.white.opacity(0.35), lineWidth: 1.8)
                            )
                            .shadow(color: Color.black.opacity(isLightPaper ? 0.18 : 0.45), radius: 0, x: 3, y: 3)

                        HStack(spacing: 6) {
                            if let s = active?.startLevel {
                                statChip("起始 \(s)%", isLightPaper: isLightPaper)
                            }
                            if let mah = liveEst?.estMahAdded {
                                statChip("+\(mah)mAh", isLightPaper: isLightPaper)
                            }
                            if let eta80 = liveEst?.eta80Text {
                                statChip("80% \(eta80)", isLightPaper: isLightPaper)
                            } else if let eta100 = liveEst?.eta100Text {
                                statChip("充满 \(eta100)", isLightPaper: isLightPaper)
                            }
                            statChip("🌡️ \(ChargeFormatters.thermalLabel(store.liveThermalState))", isLightPaper: isLightPaper)
                        }
                    } else if let drain = store.liveDrainStatus() {
                        Text("本轮已离电 \(ChargeFormatters.formatDurationCompact(drain.elapsedSec)) · 掉电 -\(drain.dropPercent)%")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(isLightPaper ? Color.black : Color.white.opacity(0.92))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(isLightPaper ? Color.white.opacity(0.90) : Color.black.opacity(0.50))
                            .overlay(
                                Rectangle()
                                    .stroke(isLightPaper ? Color.black : Color.white.opacity(0.32), lineWidth: 1.4)
                            )
                    }
                }
                .padding(.horizontal, 16)

                Spacer()

                // 底部：漫画扉页上一页/下一页切换 + 返回主界面
                HStack(spacing: 10) {
                    if useMangaBg && pos.total > 1 {
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                store.stepMangaStage(by: -1)
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.footnote.weight(.black))
                                .foregroundStyle(isLightPaper ? Color.black : Color.white)
                                .frame(width: 40, height: 40)
                                .background(isLightPaper ? Color.white.opacity(0.92) : Color.black.opacity(0.55))
                                .overlay(
                                    Rectangle()
                                        .stroke(isLightPaper ? Color.black : Color.white.opacity(0.38), lineWidth: 1.5)
                                )
                        }

                        Text("\(pos.index)/\(pos.total)")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundStyle(isLightPaper ? Color.black : Color.white)
                            .padding(.horizontal, 10)
                            .frame(height: 40)
                            .background(isLightPaper ? Color.white.opacity(0.92) : Color.black.opacity(0.55))
                            .overlay(
                                Rectangle()
                                    .stroke(isLightPaper ? Color.black : Color.white.opacity(0.38), lineWidth: 1.5)
                            )

                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                store.stepMangaStage(by: 1)
                            }
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.black))
                                .foregroundStyle(isLightPaper ? Color.black : Color.white)
                                .frame(width: 40, height: 40)
                                .background(isLightPaper ? Color.white.opacity(0.92) : Color.black.opacity(0.55))
                                .overlay(
                                    Rectangle()
                                        .stroke(isLightPaper ? Color.black : Color.white.opacity(0.38), lineWidth: 1.5)
                                )
                        }
                    }

                    Button {
                        dismiss()
                    } label: {
                        Text("返回主界面")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 24)
                            .frame(height: 40)
                            .background(isLightPaper ? Color.black : Color.black.opacity(0.62))
                            .overlay(
                                Rectangle()
                                    .stroke(isLightPaper ? store.activeAccentColor : Color.white.opacity(0.35), lineWidth: 1.5)
                            )
                    }
                }
                .padding(.bottom, 22)
            }
        }
        .sheet(isPresented: $showLocalThemeSheet) {
            ThemePickerSheet(store: store)
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func statChip(_ text: String, isLightPaper: Bool) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(isLightPaper ? Color.black : Color.white.opacity(0.95))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(isLightPaper ? Color.white.opacity(0.90) : Color.black.opacity(0.52))
            .overlay(
                Rectangle()
                    .stroke(isLightPaper ? Color.black.opacity(0.85) : Color.white.opacity(0.28), lineWidth: 1.2)
            )
    }
}
