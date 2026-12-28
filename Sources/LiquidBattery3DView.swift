import SwiftUI
import UIKit

/// 奢华高透水晶玻璃 3D 液态电池（纯 SwiftUI Metal Canvas 60fps：
/// 透明硼硅水晶腔体 + 拉丝钛金属顶帽与颈环 + 玻璃刻度线 + 立体曲面液面 + 焦散光影 + 手指直接 3D 倾斜）
struct LiquidBattery3DView: View {
    let level: Int
    let isCharging: Bool
    var showCenterLabel: Bool = true
    var interactiveTilt: Bool = true
    var liquidStyle: BatteryLiquidColorStyle = .iceBlue
    var decimalLevelProvider: ((Date) -> Double)? = nil

    @State private var dragTiltX: Double = 0
    @State private var dragTiltY: Double = 0

    private struct CrystalPalette {
        let liqTop: Color
        let liqMid: Color
        let liqDeep: Color
        let liqBounce: Color
        let backWave: Color
        let foam: Color
        let innerGlow: Color
        let rimTint: Color
        let causticShadow: Color
        let causticSoft: Color
        let textBackdrop: Color
    }

    private var palette: CrystalPalette {
        switch liquidStyle {
        case .rubyRed:
            return CrystalPalette(
                liqTop: Color(red: 1.00, green: 0.53, blue: 0.38).opacity(0.88),
                liqMid: Color(red: 0.89, green: 0.14, blue: 0.21).opacity(0.90),
                liqDeep: Color(red: 0.48, green: 0.05, blue: 0.11).opacity(0.94),
                liqBounce: Color(red: 0.92, green: 0.30, blue: 0.27).opacity(0.90),
                backWave: Color(red: 0.89, green: 0.21, blue: 0.27).opacity(0.44),
                foam: Color(red: 1.00, green: 0.85, blue: 0.80).opacity(0.88),
                innerGlow: Color(red: 1.00, green: 0.66, blue: 0.54).opacity(0.56),
                rimTint: Color(red: 0.86, green: 0.14, blue: 0.21).opacity(0.34),
                causticShadow: Color(red: 0.86, green: 0.14, blue: 0.21).opacity(0.30),
                causticSoft: Color(red: 0.86, green: 0.14, blue: 0.21).opacity(0.09),
                textBackdrop: Color(red: 0.29, green: 0.03, blue: 0.07).opacity(0.22)
            )
        case .emerald:
            return CrystalPalette(
                liqTop: Color(red: 0.36, green: 0.93, blue: 0.68).opacity(0.88),
                liqMid: Color(red: 0.07, green: 0.68, blue: 0.42).opacity(0.90),
                liqDeep: Color(red: 0.035, green: 0.36, blue: 0.24).opacity(0.94),
                liqBounce: Color(red: 0.15, green: 0.78, blue: 0.52).opacity(0.90),
                backWave: Color(red: 0.09, green: 0.70, blue: 0.45).opacity(0.44),
                foam: Color(red: 0.85, green: 1.00, blue: 0.93).opacity(0.88),
                innerGlow: Color(red: 0.58, green: 0.99, blue: 0.81).opacity(0.56),
                rimTint: Color(red: 0.07, green: 0.68, blue: 0.42).opacity(0.34),
                causticShadow: Color(red: 0.07, green: 0.68, blue: 0.42).opacity(0.30),
                causticSoft: Color(red: 0.07, green: 0.68, blue: 0.42).opacity(0.09),
                textBackdrop: Color(red: 0.02, green: 0.21, blue: 0.14).opacity(0.22)
            )
        case .mercury:
            return CrystalPalette(
                liqTop: Color(red: 0.69, green: 0.72, blue: 0.77).opacity(0.86),
                liqMid: Color(red: 0.34, green: 0.37, blue: 0.42).opacity(0.88),
                liqDeep: Color(red: 0.12, green: 0.14, blue: 0.17).opacity(0.92),
                liqBounce: Color(red: 0.41, green: 0.45, blue: 0.51).opacity(0.88),
                backWave: Color(red: 0.42, green: 0.45, blue: 0.51).opacity(0.42),
                foam: Color(red: 0.93, green: 0.95, blue: 0.97).opacity(0.88),
                innerGlow: Color(red: 0.85, green: 0.88, blue: 0.93).opacity(0.48),
                rimTint: Color(red: 0.20, green: 0.23, blue: 0.28).opacity(0.32),
                causticShadow: Color(red: 0.16, green: 0.19, blue: 0.24).opacity(0.24),
                causticSoft: Color(red: 0.16, green: 0.19, blue: 0.24).opacity(0.08),
                textBackdrop: Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.22)
            )
        case .iceBlue, .autoByCharacter:
            return CrystalPalette(
                liqTop: Color(red: 0.45, green: 0.88, blue: 1.00).opacity(0.88),
                liqMid: Color(red: 0.09, green: 0.58, blue: 0.88).opacity(0.90),
                liqDeep: Color(red: 0.05, green: 0.29, blue: 0.58).opacity(0.94),
                liqBounce: Color(red: 0.16, green: 0.66, blue: 0.94).opacity(0.92),
                backWave: Color(red: 0.15, green: 0.64, blue: 0.91).opacity(0.44),
                foam: Color(red: 0.85, green: 0.97, blue: 1.00).opacity(0.88),
                innerGlow: Color(red: 0.61, green: 0.92, blue: 1.00).opacity(0.58),
                rimTint: Color(red: 0.09, green: 0.58, blue: 0.88).opacity(0.34),
                causticShadow: Color(red: 0.09, green: 0.58, blue: 0.88).opacity(0.32),
                causticSoft: Color(red: 0.09, green: 0.58, blue: 0.88).opacity(0.10),
                textBackdrop: Color(red: 0.03, green: 0.14, blue: 0.29).opacity(0.22)
            )
        }
    }

    private func clampedFraction(for exactLevel: Double) -> Double {
        max(0.05, min(1.0, exactLevel / 100.0))
    }

    var body: some View {
        if interactiveTilt {
            batteryStage
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { val in
                            dragTiltX = max(-20, min(20, Double(val.translation.width) * 0.20))
                            dragTiltY = max(-14, min(14, -Double(val.translation.height) * 0.15))
                        }
                        .onEnded { _ in
                            withAnimation(.spring(response: 0.45, dampingFraction: 0.68)) {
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
        let pal = palette
        return TimelineView(.animation(minimumInterval: isCharging ? (1.0 / 60.0) : (1.0 / 24.0))) { timeline in
            let nowDate = timeline.date
            let t = nowDate.timeIntervalSinceReferenceDate
            let exactLevel = isCharging ? (decimalLevelProvider?(nowDate) ?? Double(level)) : Double(level)
            let clampedExact = max(0.0, min(100.0, exactLevel))
            let intPart = min(100, Int(clampedExact))
            let fracPart = intPart >= 100 ? 0 : min(99, max(0, Int((clampedExact - Double(intPart)) * 100.0)))
            let autoYaw = isCharging ? sin(t * 0.80) * 3.8 : sin(t * 0.40) * 1.4
            let autoPitch = isCharging ? cos(t * 0.60) * 1.8 : 0.0
            let isLowClearBackground = clampedExact < 36.0

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height

                ZStack {
                    // 主体高透水晶玻璃 3D 电池
                    Canvas { ctx, size in
                        drawCrystalBattery(ctx: &ctx, size: size, time: t, fillFrac: clampedFraction(for: clampedExact), pal: pal)
                    }

                    // 中心高清数字读数（低电量空腔自动切换深墨高对比，高电量液内自动纯白高对比）
                    if showCenterLabel {
                        centerReadout(
                            w: w,
                            h: h,
                            time: t,
                            intPart: intPart,
                            fracPart: fracPart,
                            isLowClear: isLowClearBackground,
                            pal: pal
                        )
                    }
                }
                .rotation3DEffect(.degrees(autoYaw + dragTiltX), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                .rotation3DEffect(.degrees(autoPitch + dragTiltY), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
            }
        }
    }

    private func centerReadout(
        w: CGFloat,
        h: CGFloat,
        time: Double,
        intPart: Int,
        fracPart: Int,
        isLowClear: Bool,
        pal: CrystalPalette
    ) -> some View {
        let digitColor: Color = isLowClear ? Color(red: 0.10, green: 0.12, blue: 0.16) : Color.white
        let fracColor: Color = isLowClear ? Color(red: 0.22, green: 0.25, blue: 0.30) : Color.white.opacity(0.92)
        let shadowColor: Color = isLowClear ? Color.white.opacity(0.75) : Color.black.opacity(0.48)
        let intFontSize: CGFloat = max(18, w * 0.225)
        let fracFontSize: CGFloat = max(11, w * 0.12)
        let boltSize: CGFloat = max(12, w * 0.135)
        let yOffset: CGFloat = h * 0.075

        return ZStack {
            if !isLowClear {
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [pal.textBackdrop, Color.clear],
                            center: .center,
                            startRadius: 2,
                            endRadius: w * 0.38
                        )
                    )
                    .frame(width: w * 0.72, height: h * 0.26)
            }

            VStack(spacing: 1.5) {
                if isCharging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: boltSize, weight: .bold))
                        .foregroundStyle(digitColor)
                        .shadow(color: shadowColor, radius: 5, y: 1)
                        .scaleEffect(1.0 + 0.05 * sin(time * 3.4))

                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("\(intPart)")
                            .font(.system(size: intFontSize, weight: .heavy, design: .rounded))
                            .foregroundStyle(digitColor)
                        Text(String(format: ".%02d%%", fracPart))
                            .font(.system(size: fracFontSize, weight: .bold, design: .rounded))
                            .foregroundStyle(fracColor)
                    }
                    .monospacedDigit()
                    .shadow(color: shadowColor, radius: 6, y: 1.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .padding(.horizontal, 6)
                } else {
                    Text("\(level)%")
                        .font(.system(size: intFontSize + 1, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(digitColor)
                        .shadow(color: shadowColor, radius: 6, y: 1.5)
                }
            }
        }
        .offset(y: yOffset)
    }

    private func drawCrystalBattery(ctx: inout GraphicsContext, size: CGSize, time: Double, fillFrac: Double, pal: CrystalPalette) {
        let w = size.width
        let h = size.height

        let capW = w * 0.34
        let capH = h * 0.056
        let capX = (w - capW) * 0.5
        let capY = h * 0.025

        let collarW = capW * 1.24
        let collarH = h * 0.026
        let collarX = (w - collarW) * 0.5
        let collarY = capY + capH - 2

        let bx = w * 0.085
        let by = collarY + collarH - 2
        let bw = w * 0.83
        let bh = h * 0.80
        let br = bw * 0.25

        let bodyRect = CGRect(x: bx, y: by, width: bw, height: bh)
        let bodyPath = Path(roundedRect: bodyRect, cornerRadius: br)

        // 1. 底部焦散彩光倒影 + 地面贴合微影
        let causticRect = CGRect(x: w * 0.5 - bw * 0.56, y: by + bh - h * 0.015, width: bw * 1.12, height: h * 0.115)
        ctx.fill(
            Path(ellipseIn: causticRect),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: pal.causticShadow, location: 0.0),
                    .init(color: pal.causticSoft, location: 0.55),
                    .init(color: Color.clear, location: 1.0)
                ]),
                center: CGPoint(x: w * 0.5, y: by + bh + 4),
                startRadius: 2,
                endRadius: bw * 0.62
            )
        )
        let contactRect = CGRect(x: w * 0.5 - bw * 0.40, y: by + bh - 1, width: bw * 0.80, height: h * 0.045)
        ctx.fill(
            Path(ellipseIn: contactRect),
            with: .radialGradient(
                Gradient(colors: [Color(red: 0.05, green: 0.07, blue: 0.11).opacity(0.20), Color.clear]),
                center: CGPoint(x: w * 0.5, y: by + bh + 2),
                startRadius: 1,
                endRadius: bw * 0.42
            )
        )

        // 2. 拉丝钛金属 3D 顶帽 + 金属颈环
        let capRect = CGRect(x: capX, y: capY, width: capW, height: capH + 3)
        let capPath = Path(roundedRect: capRect, cornerRadius: capW * 0.24)
        ctx.fill(
            capPath,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: Color(red: 0.49, green: 0.53, blue: 0.58), location: 0.00),
                    .init(color: Color(red: 0.85, green: 0.88, blue: 0.91), location: 0.18),
                    .init(color: Color.white, location: 0.36),
                    .init(color: Color(red: 0.71, green: 0.74, blue: 0.79), location: 0.60),
                    .init(color: Color(red: 0.42, green: 0.46, blue: 0.51), location: 0.84),
                    .init(color: Color(red: 0.65, green: 0.69, blue: 0.74), location: 1.00)
                ]),
                startPoint: CGPoint(x: capX, y: capY),
                endPoint: CGPoint(x: capX + capW, y: capY)
            )
        )
        ctx.stroke(capPath, with: .color(Color(red: 0.16, green: 0.20, blue: 0.26).opacity(0.28)), lineWidth: 0.9)
        let capTopHighlight = Path(ellipseIn: CGRect(x: w * 0.5 - capW * 0.36, y: capY + 1, width: capW * 0.72, height: 3.0))
        ctx.fill(capTopHighlight, with: .color(Color.white.opacity(0.88)))

        let collarRect = CGRect(x: collarX, y: collarY, width: collarW, height: collarH + 3)
        let collarPath = Path(roundedRect: collarRect, cornerRadius: collarH * 0.45)
        ctx.fill(
            collarPath,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: Color(red: 0.41, green: 0.44, blue: 0.49), location: 0.00),
                    .init(color: Color(red: 0.89, green: 0.91, blue: 0.93), location: 0.28),
                    .init(color: Color.white, location: 0.46),
                    .init(color: Color(red: 0.55, green: 0.59, blue: 0.64), location: 0.76),
                    .init(color: Color(red: 0.35, green: 0.38, blue: 0.43), location: 1.00)
                ]),
                startPoint: CGPoint(x: collarX, y: collarY),
                endPoint: CGPoint(x: collarX + collarW, y: collarY)
            )
        )
        ctx.stroke(collarPath, with: .color(Color(red: 0.12, green: 0.16, blue: 0.22).opacity(0.25)), lineWidth: 0.8)

        // 3. 高透硼硅水晶玻璃外壁（告别厚重黑盒，清爽晶莹！）
        ctx.fill(
            bodyPath,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: Color(red: 0.71, green: 0.76, blue: 0.82).opacity(0.56), location: 0.00),
                    .init(color: Color(red: 0.96, green: 0.97, blue: 0.99).opacity(0.72), location: 0.14),
                    .init(color: Color(red: 0.99, green: 0.995, blue: 1.00).opacity(0.42), location: 0.48),
                    .init(color: Color(red: 0.91, green: 0.94, blue: 0.97).opacity(0.60), location: 0.84),
                    .init(color: Color(red: 0.64, green: 0.69, blue: 0.76).opacity(0.58), location: 1.00)
                ]),
                startPoint: CGPoint(x: bx, y: bodyRect.midY),
                endPoint: CGPoint(x: bx + bw, y: bodyRect.midY)
            )
        )

        // 上部空腔玻璃景深 + 肩部 3D 椭圆高光环 + 右壁精密蚀刻刻度线
        ctx.drawLayer { shellLayer in
            shellLayer.clip(to: bodyPath)
            let topShadowRect = CGRect(x: bx, y: by, width: bw, height: bh * 0.34)
            shellLayer.fill(
                Path(topShadowRect),
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.08, green: 0.12, blue: 0.19).opacity(0.14),
                        Color(red: 0.08, green: 0.12, blue: 0.19).opacity(0.02),
                        Color.clear
                    ]),
                    startPoint: CGPoint(x: bx, y: by),
                    endPoint: CGPoint(x: bx, y: by + bh * 0.34)
                )
            )

            let shoulderEllipse = Path(ellipseIn: CGRect(x: w * 0.5 - bw * 0.41, y: by + bh * 0.015, width: bw * 0.82, height: bw * 0.17))
            shellLayer.stroke(shoulderEllipse, with: .color(Color.white.opacity(0.82)), lineWidth: 1.2)

            var ticks = Path()
            for pct in stride(from: 20, through: 80, by: 20) {
                let ty = by + bh - bh * CGFloat(Double(pct) / 100.0)
                let len: CGFloat = (pct == 50) ? 7.0 : 5.0
                ticks.move(to: CGPoint(x: bx + bw - 8 - len, y: ty))
                ticks.addLine(to: CGPoint(x: bx + bw - 8, y: ty))
            }
            shellLayer.stroke(ticks, with: .color(Color(red: 0.10, green: 0.14, blue: 0.20).opacity(0.22)), lineWidth: 1.0)
        }

        // 4. 内部琉璃液态柱体（双层波浪 + 圆柱菲涅尔折射 + 底部焦散内反射 + 椭圆液面 + 精致微气泡）
        let wall = max(3.5, bw * 0.05)
        let innerRect = bodyRect.insetBy(dx: wall, dy: wall)
        let innerR = max(9, br - wall * 0.78)
        let innerPath = Path(roundedRect: innerRect, cornerRadius: innerR)

        let liquidBaseY = innerRect.maxY - innerRect.height * CGFloat(fillFrac)
        let waveAmp: CGFloat = isCharging ? max(3.4, innerRect.width * 0.048) : max(1.4, innerRect.width * 0.018)
        let speed = isCharging ? 2.5 : 0.9

        ctx.drawLayer { liqLayer in
            liqLayer.clip(to: innerPath)

            // 4A. 后层半透景深波
            let backWave = makeWavePath(in: innerRect, baseY: liquidBaseY - waveAmp * 0.35, amplitude: waveAmp * 0.82, phase: -time * speed * 0.78 + 2.0, cycles: 1.05)
            liqLayer.fill(backWave, with: .color(pal.backWave))

            // 4B. 前层琉璃通透液柱
            let frontWave = makeWavePath(in: innerRect, baseY: liquidBaseY, amplitude: waveAmp, phase: time * speed, cycles: 0.95)
            liqLayer.fill(
                frontWave,
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: pal.liqTop, location: 0.00),
                        .init(color: pal.liqMid, location: 0.42),
                        .init(color: pal.liqDeep, location: 0.84),
                        .init(color: pal.liqBounce, location: 1.00)
                    ]),
                    startPoint: CGPoint(x: innerRect.midX, y: liquidBaseY - waveAmp),
                    endPoint: CGPoint(x: innerRect.midX, y: innerRect.maxY)
                )
            )

            // 4C. 圆柱菲涅尔玻璃折射明暗
            let cylRect = CGRect(x: innerRect.minX, y: liquidBaseY - waveAmp - 4, width: innerRect.width, height: innerRect.maxY - liquidBaseY + waveAmp + 8)
            liqLayer.fill(
                Path(cylRect),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color(red: 0.03, green: 0.05, blue: 0.10).opacity(0.32), location: 0.00),
                        .init(color: Color.white.opacity(0.24), location: 0.16),
                        .init(color: Color.white.opacity(0.08), location: 0.36),
                        .init(color: Color.black.opacity(0.05), location: 0.72),
                        .init(color: Color.white.opacity(0.16), location: 0.90),
                        .init(color: Color(red: 0.03, green: 0.05, blue: 0.10).opacity(0.36), location: 1.00)
                    ]),
                    startPoint: CGPoint(x: innerRect.minX, y: innerRect.midY),
                    endPoint: CGPoint(x: innerRect.maxX, y: innerRect.midY)
                )
            )

            // 4D. 底部琉璃焦散内反光
            let glowZone = CGRect(x: innerRect.minX, y: innerRect.maxY - innerRect.width * 0.62, width: innerRect.width, height: innerRect.width * 0.65)
            liqLayer.fill(
                Path(glowZone),
                with: .radialGradient(
                    Gradient(colors: [pal.innerGlow, Color.clear]),
                    center: CGPoint(x: innerRect.midX, y: innerRect.maxY - 6),
                    startRadius: 2,
                    endRadius: innerRect.width * 0.56
                )
            )

            // 4E. 3D 透视椭圆液面弯月面 + 高光描边
            let menH = max(5.5, innerRect.width * 0.20)
            let menRect = CGRect(x: innerRect.minX + 1, y: liquidBaseY - menH * 0.42, width: innerRect.width - 2, height: menH)
            let menPath = Path(ellipseIn: menRect)
            liqLayer.fill(
                menPath,
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: Color.white.opacity(0.94), location: 0.00),
                        .init(color: pal.foam, location: 0.45),
                        .init(color: pal.liqTop, location: 0.85),
                        .init(color: Color.white.opacity(0.22), location: 1.00)
                    ]),
                    center: CGPoint(x: innerRect.minX + innerRect.width * 0.42, y: liquidBaseY - 1),
                    startRadius: 1,
                    endRadius: innerRect.width * 0.52
                )
            )
            liqLayer.stroke(menPath, with: .color(Color.white.opacity(0.78)), lineWidth: 0.9)

            // 4F. 精致微气泡（偏两侧与底部轻盈上升，绝不遮挡中心电量数字）
            if isCharging {
                let liqH = max(14, innerRect.maxY - liquidBaseY)
                let sideOffsets: [Double] = [0.16, 0.82, 0.24, 0.75, 0.19, 0.80, 0.46, 0.62, 0.28]
                for i in 0..<sideOffsets.count {
                    let seed = Double(i + 1) * 1.6180339
                    let bSpeed = 0.22 + (seed * 0.31).truncatingRemainder(dividingBy: 0.22)
                    let prog = (abs(time) * bSpeed + (seed * 1.93).truncatingRemainder(dividingBy: 1.0)).truncatingRemainder(dividingBy: 1.0)
                    let y = innerRect.maxY - CGFloat(prog) * (liqH - 8)
                    guard y > liquidBaseY + 9 else { continue }
                    let sway = sin(time * 2.0 + seed * 4.2) * Double(innerRect.width) * 0.035
                    let x = innerRect.minX + innerRect.width * CGFloat(sideOffsets[i]) + CGFloat(sway)
                    let r = CGFloat(1.6 + (seed * 2.1).truncatingRemainder(dividingBy: 2.0)) * CGFloat(1.0 - prog * 0.25)
                    let a = sin(prog * .pi) * 0.78

                    let bRect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                    let bp = Path(ellipseIn: bRect)
                    liqLayer.fill(bp, with: .color(Color.white.opacity(a * 0.28)))
                    liqLayer.stroke(bp, with: .color(Color.white.opacity(a * 0.82)), lineWidth: 0.75)

                    let sp = max(0.6, r * 0.32)
                    liqLayer.fill(Path(ellipseIn: CGRect(x: x - r * 0.35 - sp * 0.5, y: y - r * 0.35 - sp * 0.5, width: sp, height: sp)), with: .color(Color.white.opacity(a)))
                }
            }

            // 底部圆弧玻璃反光环
            let botArc = Path(ellipseIn: CGRect(x: innerRect.midX - innerRect.width * 0.40, y: innerRect.maxY - innerRect.width * 0.165, width: innerRect.width * 0.80, height: innerRect.width * 0.15))
            liqLayer.stroke(botArc, with: .color(Color.white.opacity(0.44)), lineWidth: 1.1)
        }

        // 5. 前层厚水晶玻璃镜面高光条
        ctx.drawLayer { glassLayer in
            glassLayer.clip(to: bodyPath)

            let leftSpec = CGRect(x: bx + bw * 0.07, y: by + bh * 0.04, width: bw * 0.16, height: bh * 0.91)
            glassLayer.fill(
                Path(roundedRect: leftSpec, cornerRadius: leftSpec.width * 0.5),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color.white.opacity(0.72), location: 0.0),
                        .init(color: Color.white.opacity(0.28), location: 0.45),
                        .init(color: Color.clear, location: 1.0)
                    ]),
                    startPoint: CGPoint(x: leftSpec.minX, y: leftSpec.midY),
                    endPoint: CGPoint(x: leftSpec.maxX, y: leftSpec.midY)
                )
            )

            let razorLine = CGRect(x: bx + bw * 0.055, y: by + bh * 0.06, width: 2.2, height: bh * 0.86)
            glassLayer.fill(Path(roundedRect: razorLine, cornerRadius: 2), with: .color(Color.white.opacity(0.82)))

            let rightRim = CGRect(x: bx + bw * 0.85, y: by + bh * 0.06, width: bw * 0.075, height: bh * 0.86)
            glassLayer.fill(
                Path(roundedRect: rightRim, cornerRadius: rightRim.width * 0.5),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color.clear, location: 0.0),
                        .init(color: Color.white.opacity(0.46), location: 0.65),
                        .init(color: Color.white.opacity(0.12), location: 1.0)
                    ]),
                    startPoint: CGPoint(x: rightRim.minX, y: rightRim.midY),
                    endPoint: CGPoint(x: rightRim.maxX, y: rightRim.midY)
                )
            )

            let topDome = CGRect(x: w * 0.5 - bw * 0.38, y: by - bh * 0.02, width: bw * 0.76, height: bh * 0.14)
            glassLayer.fill(
                Path(ellipseIn: topDome),
                with: .linearGradient(
                    Gradient(colors: [Color.white.opacity(0.58), Color.clear]),
                    startPoint: CGPoint(x: w * 0.5, y: by),
                    endPoint: CGPoint(x: w * 0.5, y: by + bh * 0.12)
                )
            )
        }

        // 6. 双层精密水晶外轮廓描边
        ctx.stroke(
            bodyPath,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: Color(red: 0.16, green: 0.20, blue: 0.27).opacity(0.34), location: 0.0),
                    .init(color: pal.rimTint, location: 0.5),
                    .init(color: Color(red: 0.12, green: 0.16, blue: 0.22).opacity(0.38), location: 1.0)
                ]),
                startPoint: CGPoint(x: bx, y: by),
                endPoint: CGPoint(x: bx + bw, y: by + bh)
            ),
            lineWidth: 1.6
        )
        let innerBevel = Path(roundedRect: bodyRect.insetBy(dx: 1.3, dy: 1.3), cornerRadius: max(8, br - 1.2))
        ctx.stroke(innerBevel, with: .color(Color.white.opacity(0.78)), lineWidth: 1.0)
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
