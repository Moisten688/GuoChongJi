import SwiftUI
import UIKit

/// v2.0.0 极简满屏「概况」页（方案 A 无边框纯白人物海报风 + 高透水晶 3D 电池 + 底部液态玻璃导航栏）
struct OverviewView: View {
    @ObservedObject var store: ChargeStore
    @State private var showRenameAlert = false
    @State private var renameDraft = ""
    @State private var showCalibrateStartAlert = false
    @State private var startLevelDraft = ""

    var body: some View {
        let active = store.state.activeSession
        let liveEst = store.liveEstimate()
        let isCharging = active != nil
        let stage = store.currentMangaStage()
        let showArtwork = store.theme.preset.isEvaStyle

        return GeometryReader { geo in
            ZStack(alignment: .bottom) {
                // 1. 纯白画布 + 纯白底黑白人物原画（人物面部 100% 无遮挡，延伸至液态玻璃底栏后方）
                Color.white.ignoresSafeArea()

                if showArtwork, let st = stage, let uiImg = UIImage(named: st.id) {
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(height: max(54, geo.safeAreaInsets.top + 10))
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFit()
                            .frame(width: geo.size.width)
                        Spacer(minLength: 0)
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                    .clipped()
                    .ignoresSafeArea()
                    .id(st.id)
                    .transition(.opacity)
                }

                // 2. 底部柔白羽化雾层（让下方 3D 水晶电池、充电数据与液态玻璃底栏干净清晰）
                VStack(spacing: 0) {
                    Spacer()
                    LinearGradient(
                        gradient: Gradient(stops: [
                            .init(color: Color.white.opacity(0.00), location: 0.00),
                            .init(color: Color.white.opacity(0.46), location: 0.22),
                            .init(color: Color.white.opacity(0.88), location: 0.42),
                            .init(color: Color.white.opacity(0.97), location: 0.66),
                            .init(color: Color(red: 0.98, green: 0.985, blue: 0.995).opacity(0.96), location: 1.00)
                        ]),
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: min(445, geo.size.height * 0.54))
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)

                // 3. 前景极简内容层：顶部液态玻璃轻量条 + 底部 3D 水晶电池与核心充电信息
                VStack(spacing: 0) {
                    topFloatingBar(stage: stage, showArtwork: showArtwork)
                        .padding(.horizontal, 18)
                        .padding(.top, 8)

                    Spacer()

                    bottomChargingStage(active: active, liveEst: liveEst, isCharging: isCharging)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 92)
                }
            }
        }
        .alert("修改显示名称", isPresented: $showRenameAlert) {
            TextField("输入你的手机名称", text: $renameDraft)
            Button("保存") {
                store.setCustomDeviceName(renameDraft)
            }
            Button("恢复自动识别", role: .destructive) {
                store.setCustomDeviceName(nil)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("在快捷指令里加上「设备名称」参数后，以后每次你在手机设置里改名，插线时会自动同步更新。")
        }
        .alert("校准本次起始电量 (%)", isPresented: $showCalibrateStartAlert) {
            TextField("输入 0–100 整数（如 63）", text: $startLevelDraft)
                .keyboardType(.numberPad)
            Button("保存") {
                if let val = Int(startLevelDraft.trimmingCharacters(in: .whitespacesAndNewlines)), (0...100).contains(val) {
                    store.calibrateActiveStartLevel(val)
                } else {
                    store.showToast("请输入 0 到 100 之间的整数电量")
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("苹果 iOS 限制 App 直接读取的电量按 5% 取整。在设置页按说明为快捷指令加上「电池电量」参数即可自动精准到 1%，也可在此手动修正。")
        }
    }

    // MARK: - 顶部极简液态玻璃胶囊条（无大导航栏、无彩色表情）
    private func topFloatingBar(stage: EvaMangaStage?, showArtwork: Bool) -> some View {
        let inkPrimary = Color(red: 0.07, green: 0.08, blue: 0.11)
        let inkMuted = Color(red: 0.24, green: 0.26, blue: 0.30)

        return HStack(spacing: 10) {
            Button {
                renameDraft = store.displayDeviceName
                showRenameAlert = true
            } label: {
                HStack(spacing: 8) {
                    Text(store.displayDeviceName)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(inkPrimary)
                        .lineLimit(1)

                    if showArtwork, let st = stage {
                        Rectangle()
                            .fill(Color.black.opacity(0.16))
                            .frame(width: 1, height: 11)
                        Text(st.stageCode)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(inkMuted)
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(LiquidGlassPillBackground())
            }
            .buttonStyle(.plain)

            Spacer()

            if showArtwork {
                Button {
                    withAnimation(.easeInOut(duration: 0.28)) {
                        store.stepMangaStage(by: 1)
                    }
                } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(inkPrimary)
                        .frame(width: 36, height: 36)
                        .background(LiquidGlassPillBackground())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("切换下一张扉页")
            }

            Button {
                store.showThemePicker = true
            } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(inkPrimary)
                    .frame(width: 36, height: 36)
                    .background(LiquidGlassPillBackground())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("扉页与电池配色")
        }
    }

    // MARK: - 底部核心充电区：高透水晶 3D 电池 + 极简排版数据 + 双胶囊操作行
    private func bottomChargingStage(active: ActiveChargeSession?, liveEst: LiveEstimate?, isCharging: Bool) -> some View {
        VStack(spacing: 15) {
            HStack(alignment: .center, spacing: 18) {
                LiquidBattery3DView(
                    level: store.liveBatteryPercent,
                    isCharging: isCharging,
                    showCenterLabel: true,
                    interactiveTilt: true,
                    liquidStyle: store.resolvedLiquidStyle,
                    decimalLevelProvider: { date in
                        store.smoothChargingPercent(at: date)
                    }
                )
                .frame(width: 112, height: 186)

                editorialMetricsColumn(active: active, liveEst: liveEst, isCharging: isCharging)
            }

            bottomActionRow(active: active, isCharging: isCharging)
        }
    }

    private func editorialMetricsColumn(active: ActiveChargeSession?, liveEst: LiveEstimate?, isCharging: Bool) -> some View {
        let dotColor: Color = isCharging ? store.activeAccentColor : Color(red: 0.24, green: 0.27, blue: 0.32)
        let statusText: String = {
            let thermal = ChargeFormatters.thermalLabel(store.liveThermalState)
            return isCharging ? "充电中 · \(thermal)" : "未充电 · \(thermal)"
        }()
        let inkTitle = Color(red: 0.06, green: 0.07, blue: 0.09)
        let inkKicker = Color(red: 0.28, green: 0.30, blue: 0.35)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)
                Text(statusText)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(inkKicker)
                    .lineLimit(1)
            }

            if isCharging {
                Text(ChargeFormatters.formatClock(liveEst?.elapsedSec ?? 0))
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(inkTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                Text("待机续航中")
                    .font(.system(size: 27, weight: .heavy))
                    .foregroundStyle(inkTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Rectangle()
                .fill(Color.black.opacity(0.08))
                .frame(height: 1)
                .padding(.vertical, 4)

            if isCharging {
                chargingMetricsGrid(active: active, liveEst: liveEst)
            } else {
                standbyMetricsGrid()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chargingMetricsGrid(active: ActiveChargeSession?, liveEst: LiveEstimate?) -> some View {
        let startVal = active?.startLevel.map { "\($0)%" } ?? "--"
        let addedVal: String = {
            if let mah = liveEst?.estMahAdded, mah > 0 {
                return "+\(mah) mAh"
            }
            if let wh = liveEst?.estWhAdded, wh > 0 {
                return String(format: "+%.2f Wh", wh)
            }
            return "计算中"
        }()
        let eta80Val = liveEst?.eta80Text ?? (store.liveBatteryPercent >= 80 ? "已达成" : "估算中")
        let eta100Val = liveEst?.eta100Text ?? (store.liveBatteryPercent >= 100 ? "已充满" : "估算中")

        return VStack(spacing: 9) {
            HStack(spacing: 10) {
                Button {
                    startLevelDraft = active?.startLevel.map(String.init) ?? "\(store.liveBatteryPercent)"
                    showCalibrateStartAlert = true
                } label: {
                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 3) {
                            Text("起始电量")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color(red: 0.49, green: 0.51, blue: 0.56))
                            Image(systemName: "pencil")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(Color(red: 0.55, green: 0.58, blue: 0.64))
                        }
                        Text(startVal)
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Color(red: 0.09, green: 0.10, blue: 0.12))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)

                metricCell(label: "已充入", value: addedVal)
            }
            HStack(spacing: 10) {
                metricCell(label: "预计 80%", value: eta80Val)
                metricCell(label: "预计充满", value: eta100Val)
            }
        }
    }

    private func standbyMetricsGrid() -> some View {
        let last = store.state.sessions.first
        let lastTimeVal: String = {
            guard let s = last else { return "暂无记录" }
            if Calendar.current.isDateInToday(s.startTime) {
                return "今天 \(ChargeFormatters.hhmmFormatter.string(from: s.startTime))"
            }
            return ChargeFormatters.startRangeFormatter.string(from: s.startTime)
        }()
        let lastDurVal: String = last.map { ChargeFormatters.formatDurationCompact($0.durationSec) } ?? "--"

        return VStack(spacing: 9) {
            HStack(spacing: 10) {
                metricCell(label: "当前电量", value: "\(store.liveBatteryPercent)%")
                metricCell(label: "电池容量", value: "\(store.effectiveCapacityMah) mAh")
            }
            HStack(spacing: 10) {
                metricCell(label: "上次充电", value: lastTimeVal)
                metricCell(label: "上次时长", value: lastDurVal)
            }
        }
    }

    private func metricCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1.5) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color(red: 0.49, green: 0.51, blue: 0.56))
            Text(value)
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color(red: 0.09, green: 0.10, blue: 0.12))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bottomActionRow(active: ActiveChargeSession?, isCharging: Bool) -> some View {
        let currentMode = active?.chargeMode ?? store.state.defaultChargeMode
        let modeTextColor = Color(red: 0.11, green: 0.12, blue: 0.15)
        let btnGrad = LinearGradient(
            colors: [Color(red: 0.15, green: 0.16, blue: 0.20), Color(red: 0.07, green: 0.08, blue: 0.10)],
            startPoint: .top,
            endPoint: .bottom
        )

        return HStack(spacing: 12) {
            if isCharging {
                Menu {
                    ForEach(ChargeMode.allCases) { mode in
                        Button {
                            store.setActiveChargeMode(mode)
                        } label: {
                            if mode == currentMode {
                                Label(mode.label, systemImage: "checkmark")
                            } else {
                                Text(mode.label)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(currentMode.label)
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    .foregroundStyle(modeTextColor)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8.5)
                    .background(LiquidGlassPillBackground())
                }
            } else {
                Text("插线自动记录")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(modeTextColor.opacity(0.75))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8.5)
                    .background(LiquidGlassPillBackground())
            }

            Spacer()

            Button {
                if isCharging {
                    let res = store.stopCharge(isManualStop: true)
                    if let f = res.finished {
                        store.showToast("本次充电已保存：\(ChargeFormatters.formatDurationLong(f.durationSec))")
                    } else if res.ignoredShort {
                        store.showToast("已忽略 5 秒内短插误触")
                    }
                } else {
                    _ = store.startCharge(source: "manual")
                    store.showToast("已手动开始充电计时")
                }
            } label: {
                Text(isCharging ? "结束充电" : "手动计时")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8.5)
                    .background(Capsule().fill(btnGrad))
                    .overlay(Capsule().stroke(Color.white.opacity(0.20), lineWidth: 0.8))
                    .shadow(color: Color.black.opacity(0.18), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(.plain)
        }
    }
}

/// 充电历史记录行组件（供「统计日历」使用）
struct SessionRowView: View {
    let session: ChargeSession
    @ObservedObject var store: ChargeStore

    private var isActive: Bool {
        store.state.activeSession?.id == session.id
    }

    private var metaText: String {
        let cap = store.effectiveCapacityMah
        let v = store.state.batteryProfile.nominalVoltage
        let mah = session.chargedMah(effectiveCapacity: cap)
        let wh = session.chargedWh(effectiveCapacity: cap, nominalVoltage: v)
        let watts = session.avgWatts(effectiveCapacity: cap, nominalVoltage: v)
        let tier = session.speedTier(effectiveCapacity: cap, nominalVoltage: v)

        var metaParts: [String] = [session.chargeMode.label]
        if let s = session.startLevel, let e = session.endLevel {
            metaParts.append("\(s)%→\(e)% (+\(max(0, e - s))%)")
        } else if let s = session.startLevel {
            metaParts.append("起始 \(s)%")
        }
        if let m = mah, m > 0 { metaParts.append("+\(m)mAh") }
        if let whVal = wh, whVal > 0 { metaParts.append(String(format: "%.2fWh", whVal)) }
        if let w = watts { metaParts.append(String(format: "约%.1fW(%@)", w, tier ?? "")) }
        return metaParts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3.5) {
                Text(ChargeFormatters.formatTimeRange(start: session.startTime, end: session.endTime, isActive: isActive))
                    .font(.footnote.weight(.bold))
                Text(metaText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack(spacing: 5) {
                    if session.isHealthyRange {
                        tagPill("健康区间", bg: Color.green.opacity(0.14), fg: .green)
                    }
                    if session.isLowStart {
                        tagPill("低电启动", bg: Color.orange.opacity(0.15), fg: .orange)
                    }
                    if session.isOverLong {
                        tagPill("长时充", bg: Color.orange.opacity(0.15), fg: .orange)
                    }
                    if session.equivCycle > 0 {
                        tagPill(String(format: "%.2f循环", session.equivCycle), bg: Color(.tertiarySystemFill), fg: .secondary)
                    }
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text(isActive ? ChargeFormatters.formatClock(session.durationSec) : ChargeFormatters.formatDurationLong(session.durationSec))
                    .font(.footnote.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.green)

                if isActive {
                    Text("进行中")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.15))
                        .foregroundStyle(.green)
                        .clipShape(Capsule())
                } else {
                    Button("删除") {
                        store.deleteSession(id: session.id)
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func tagPill(_ text: String, bg: Color, fg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(Capsule())
    }
}
