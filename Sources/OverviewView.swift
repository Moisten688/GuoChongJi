import SwiftUI

struct OverviewView: View {
    @ObservedObject var store: ChargeStore
    @State private var showRenameAlert = false
    @State private var renameDraft = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    heroCard
                    drainQuickStrip
                    hardwareQuickStrip
                    todayCard
                    periodSummaryCard
                    recentSessionsCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(
                MangaPagePaperBackground(
                    enabled: store.theme.preset.isEvaStyle,
                    assetName: store.currentMangaStage()?.id,
                    lightPaperMode: store.isLightMangaPaper
                )
            )
            .navigationTitle("⚡ \(store.displayDeviceName)")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        store.showThemePicker = true
                    } label: {
                        Image(systemName: "paintpalette.fill")
                            .font(.body)
                            .foregroundStyle(store.activeAccentColor)
                    }
                    Button {
                        renameDraft = store.displayDeviceName
                        showRenameAlert = true
                    } label: {
                        Image(systemName: "pencil.circle")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        store.selectedTab = 4
                    } label: {
                        Text("自动弹出")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(store.activeAccentColor.opacity(0.14))
                            .foregroundStyle(store.activeAccentColor)
                            .clipShape(Capsule())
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
        }
    }

    private var heroCard: some View {
        let active = store.state.activeSession
        let liveEst = store.liveEstimate()
        let liveDrain = store.liveDrainStatus()
        let isCharging = active != nil
        let theme = store.theme
        let backdropImages = store.activeBackdropImages()
        let useMangaBg = theme.preset.isEvaStyle && !backdropImages.isEmpty
        let isLightPaper = store.isLightMangaPaper && useMangaBg
        let currentStage = store.currentMangaStage()
        let primaryInk: Color = isLightPaper ? Color.black : Color.white
        let secondaryInk: Color = isLightPaper ? Color.black.opacity(0.66) : Color.white.opacity(0.80)
        let cardCorner: CGFloat = useMangaBg ? 12 : 24

        return VStack(alignment: .leading, spacing: 12) {
            // 顶部：还原贞本义行 [STAGE.XX] 漫画扉页徽章 + 快捷换页 & 全屏3D
            HStack(spacing: 6) {
                if useMangaBg, let st = currentStage {
                    EvaMangaStageBadge(
                        stageCode: st.stageCode,
                        title: st.title,
                        lightPaperMode: isLightPaper,
                        compact: true
                    )
                } else {
                    Text(isCharging ? "⚡ 正在充电 · 3D液态监测" : "🔋 离电使用中 · 3D实时监测")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.94))
                        .lineLimit(1)
                }

                Spacer()

                if useMangaBg {
                    Button {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            store.stepMangaStage(by: 1)
                        }
                    } label: {
                        Text("🔀 换页")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(isLightPaper ? Color.white.opacity(0.92) : Color.black.opacity(0.55))
                            .foregroundStyle(isLightPaper ? Color.black : Color.white)
                            .overlay(
                                Rectangle()
                                    .stroke(isLightPaper ? Color.black : Color.white.opacity(0.45), lineWidth: 1.2)
                            )
                    }
                } else {
                    Text("🌡️ \(ChargeFormatters.thermalLabel(store.liveThermalState))")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.38))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }

                Button {
                    store.showFullScreen3D = true
                } label: {
                    Text("⛶ 全屏3D")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(isLightPaper ? Color.black : store.activeAccentColor.opacity(0.82))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: useMangaBg ? 3 : 12, style: .continuous))
                }
            }

            HStack(alignment: .center, spacing: 12) {
                // 左侧：3D 立体液态玻璃电池（在纯黑白漫画扉页上立体感极强，点击进入全屏 3D 交互）
                Button {
                    store.showFullScreen3D = true
                } label: {
                    LiquidBattery3DView(
                        level: store.liveBatteryPercent,
                        isCharging: isCharging,
                        showCenterLabel: true,
                        interactiveTilt: false,
                        themePreset: theme.preset,
                        decimalLevelProvider: { date in
                            store.smoothChargingPercent(at: date)
                        }
                    )
                    .frame(width: 102, height: 158)
                }
                .buttonStyle(.plain)

                // 右侧：漫画分格数据铭牌（既保证全部数字一目了然，又不遮挡漫画原画人物清晰度！）
                VStack(alignment: .leading, spacing: 5) {
                    if isCharging {
                        HStack(spacing: 4) {
                            Text("⚡ 充电中")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(store.activeAccentColor)
                            Spacer()
                            Text("🌡️ \(ChargeFormatters.thermalLabel(store.liveThermalState))")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(secondaryInk)
                        }

                        Text(ChargeFormatters.formatClock(liveEst?.elapsedSec ?? 0))
                            .font(.system(size: 25, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(primaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        if let s = active?.startLevel {
                            Text("起始 \(s)% · 容量 \(store.effectiveCapacityMah)mAh")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(secondaryInk)
                        }

                        if let est = liveEst {
                            let energyParts: [String] = [
                                est.estMahAdded.map { "+\($0)mAh" },
                                est.estWhAdded.map { String(format: "%.2fWh", $0) }
                            ].compactMap { $0 }
                            if !energyParts.isEmpty {
                                Text("已充入 \(energyParts.joined(separator: " · "))")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(isLightPaper ? store.activeAccentColor : Color(red: 0.45, green: 1.0, blue: 0.78))
                            }

                            let etaParts: [String] = [
                                est.eta80Text.map { "80% \($0)" },
                                est.eta100Text.map { "充满 \($0)" }
                            ].compactMap { $0 }
                            if !etaParts.isEmpty {
                                Text("预计 \(etaParts.joined(separator: " · "))")
                                    .font(.caption2)
                                    .foregroundStyle(secondaryInk)
                            }
                        }
                    } else if let drain = liveDrain {
                        HStack(spacing: 4) {
                            Text("本轮离电续航")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(secondaryInk)
                            Spacer()
                            Text("🌡️ \(ChargeFormatters.thermalLabel(store.liveThermalState))")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(secondaryInk)
                        }
                        Text("-\(drain.dropPercent)% · \(ChargeFormatters.formatDurationCompact(drain.elapsedSec))")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(primaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        let rateStr = drain.drainRatePerHour.map { String(format: "%.1f%%/时", $0) } ?? "采样中"
                        Text("起始 \(drain.startLevel)% · 掉电 \(rateStr)")
                            .font(.caption2)
                            .foregroundStyle(secondaryInk)

                        if let rem = drain.estRemainingHours {
                            Text("预计还能用约 \(String(format: "%.1f", rem)) 小时")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(isLightPaper ? store.activeAccentColor : Color(red: 0.56, green: 0.85, blue: 1.0))
                        } else {
                            Text("实际容量 \(store.effectiveCapacityMah)mAh")
                                .font(.caption2)
                                .foregroundStyle(secondaryInk)
                        }
                    } else {
                        Text("等待接入充电器")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(primaryInk)
                        Text("实际容量 \(store.effectiveCapacityMah)mAh")
                            .font(.caption2)
                            .foregroundStyle(secondaryInk)
                    }

                    if store.liveLowPowerMode {
                        Text("🟡 低电量模式已开")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.yellow.opacity(isLightPaper ? 0.35 : 0.26))
                            .foregroundStyle(isLightPaper ? Color.black : Color.yellow)
                            .clipShape(Capsule())
                    } else {
                        Text("点左侧3D电池全屏旋转 ↗")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(secondaryInk.opacity(0.85))
                    }
                }
                .padding(useMangaBg ? 10 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    if useMangaBg {
                        Rectangle()
                            .fill(isLightPaper ? Color.white.opacity(0.84) : Color.black.opacity(0.56))
                            .overlay(
                                Rectangle()
                                    .stroke(isLightPaper ? Color.black.opacity(0.88) : Color.white.opacity(0.32), lineWidth: 1.4)
                            )
                            .shadow(color: Color.black.opacity(isLightPaper ? 0.14 : 0.35), radius: 0, x: 2.5, y: 2.5)
                    }
                }
            }

            if isCharging {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ChargeMode.allCases) { mode in
                            let selected = (active?.chargeMode ?? .wired) == mode
                            Button {
                                store.setActiveChargeMode(mode)
                            } label: {
                                Text("\(mode.icon) \(mode.label)")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        selected
                                            ? (isLightPaper ? Color.black : Color(red: 0.20, green: 0.92, blue: 0.64))
                                            : (isLightPaper ? Color.white.opacity(0.88) : Color.white.opacity(0.14))
                                    )
                                    .foregroundStyle(
                                        selected
                                            ? (isLightPaper ? Color.white : Color(red: 0.02, green: 0.16, blue: 0.14))
                                            : (isLightPaper ? Color.black : Color.white)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: useMangaBg ? 4 : 20, style: .continuous)
                                            .stroke(isLightPaper ? Color.black.opacity(0.78) : Color.clear, lineWidth: 1.1)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: useMangaBg ? 4 : 20, style: .continuous))
                            }
                        }
                    }
                }
            } else if let last = store.state.sessions.first {
                let wText = last.avgWatts(effectiveCapacity: store.effectiveCapacityMah, nominalVoltage: store.state.batteryProfile.nominalVoltage)
                    .map { String(format: " · 约%.1fW", $0) } ?? ""
                Text("上次：\(ChargeFormatters.formatTimeRange(start: last.startTime, end: last.endTime, isActive: false)) · \(ChargeFormatters.formatDurationCompact(last.durationSec))\(wText)")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(primaryInk.opacity(0.88))
                    .padding(.horizontal, useMangaBg ? 8 : 0)
                    .padding(.vertical, useMangaBg ? 4 : 0)
                    .background(useMangaBg ? (isLightPaper ? Color.white.opacity(0.84) : Color.black.opacity(0.48)) : Color.clear)
                    .overlay(
                        Rectangle()
                            .stroke(useMangaBg && isLightPaper ? Color.black.opacity(0.65) : Color.clear, lineWidth: 1)
                    )
            }

            Button {
                if isCharging {
                    let res = store.stopCharge(isManualStop: true)
                    if let f = res.finished {
                        store.showToast("🔋 本次充电已保存：\(ChargeFormatters.formatDurationLong(f.durationSec))")
                    } else if res.ignoredShort {
                        store.showToast("已忽略 5 秒内短插误触")
                    }
                } else {
                    _ = store.startCharge(source: "manual")
                    store.showToast("⚡ 已手动开始充电，3D 液态动画已启动")
                }
            } label: {
                Text(isCharging ? "⏹ 结束本次充电" : "⚡ 手动开始计时（体验 3D 充电动画）")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(
                        isLightPaper
                            ? (isCharging ? Color.black.opacity(0.86) : Color.black)
                            : (isCharging ? Color.black.opacity(0.45) : store.activeAccentColor.opacity(0.88))
                    )
                    .clipShape(RoundedRectangle(cornerRadius: useMangaBg ? 6 : 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: useMangaBg ? 6 : 13, style: .continuous)
                            .stroke(isLightPaper ? store.activeAccentColor.opacity(0.75) : Color.white.opacity(0.24), lineWidth: isLightPaper ? 1.5 : 1)
                    )
            }
        }
        .padding(16)
        .background {
            if useMangaBg {
                EvaMangaBackdropView(
                    theme: theme,
                    images: backdropImages,
                    isCharging: isCharging,
                    isFullScreen: false,
                    lightPaperMode: isLightPaper
                )
            } else {
                LinearGradient(
                    colors: isCharging
                        ? [Color(red: 0.03, green: 0.09, blue: 0.14), Color(red: 0.04, green: 0.18, blue: 0.22), Color(red: 0.05, green: 0.24, blue: 0.25)]
                        : [Color(red: 0.07, green: 0.11, blue: 0.18), Color(red: 0.10, green: 0.16, blue: 0.26), Color(red: 0.06, green: 0.21, blue: 0.30)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .stroke(
                    isLightPaper
                        ? Color.black
                        : (useMangaBg ? Color.white.opacity(0.35) : store.activeAccentColor.opacity(0.42)),
                    lineWidth: isLightPaper ? 2.2 : 1.5
                )
        )
        .shadow(
            color: isLightPaper ? Color.black.opacity(0.22) : store.activeAccentColor.opacity(0.22),
            radius: isLightPaper ? 0 : 14,
            x: isLightPaper ? 4 : 0,
            y: isLightPaper ? 4 : 6
        )
    }

    private var drainQuickStrip: some View {
        let todayDrain = store.todayDrainSummary
        let diag = store.drainDiagnostics()
        let rateText = todayDrain.avgDrainRatePerHour.map { String(format: "%.1f%%/时", $0) } ?? "--"
        let fullText = todayDrain.estFullHours.map { String(format: "%.1fh", $0) } ?? "--"
        let nightText = diag.overnight.latestRatePerHour.map { String(format: "%.1f%%/时", $0) } ?? "待过夜"

        return Button {
            store.selectedTab = 1
        } label: {
            VStack(spacing: 10) {
                HStack {
                    Text("📉 今日掉电与续航速览")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("查看掉电曲线 ›")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.blue)
                }

                HStack(spacing: 4) {
                    miniStatCol(val: "-\(todayDrain.totalDropPct)%", title: "今日掉电", color: .blue)
                    miniStatCol(val: rateText, title: "掉电速率", color: .orange)
                    miniStatCol(val: fullText, title: "预估满电", color: .green)
                    miniStatCol(val: nightText, title: "夜间待机", color: .indigo)
                }
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var hardwareQuickStrip: some View {
        let hw = store.state.batteryProfile.hardwareReport
        let prof = store.state.batteryProfile
        let voltText = hw?.maxVoltageV.map { String(format: "%.2fV", $0) } ?? String(format: "%.2fV", prof.nominalVoltage)
        let tempText = hw?.maxTempC.map { String(format: "%.1f°C", $0) } ?? "待体检"
        let cycleText = prof.cycleCount.map { "\($0)次" } ?? "\(store.allTimeSummary.equivCycles)等效"

        return Button {
            store.selectedTab = 2
        } label: {
            VStack(spacing: 10) {
                HStack {
                    Text("🔋 电池硬件与健康速览")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(hw != nil ? "体检 \(hw!.reportDate) ›" : "去电池体检 ›")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.blue)
                }

                HStack(spacing: 4) {
                    miniStatCol(val: "\(store.effectiveCapacityMah)", title: "实际mAh", color: .primary)
                    miniStatCol(val: String(format: "%.1f%%", store.displayHealthPct), title: "健康度", color: .green)
                    miniStatCol(val: voltText, title: hw?.maxVoltageV != nil ? "峰值电压" : "标称电压", color: .blue)
                    miniStatCol(val: tempText, title: "最高温度", color: .orange)
                    miniStatCol(val: cycleText, title: "循环", color: .primary)
                }
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func miniStatCol(val: String, title: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(val)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var todayCard: some View {
        let today = store.todaySummary
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("今日充电统计")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text(ChargeFormatters.dayKeyFormatter.string(from: Date()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                VStack(spacing: 4) {
                    Text("\(today.count) 次")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.blue)
                    Text("今日次数")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 4) {
                    Text(ChargeFormatters.formatDurationCompact(today.totalDurationSec))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.green)
                    Text("今日总时长")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 4) {
                    Text(today.totalMah > 0 ? "+\(today.totalMah)" : "+\(today.totalGainPct)%")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.orange)
                    Text(today.totalMah > 0 ? "充入 mAh" : "累计充入")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var periodSummaryCard: some View {
        let week = store.weekSummary
        let month = store.monthSummary
        let all = store.allTimeSummary
        return VStack(alignment: .leading, spacing: 10) {
            Text("周期汇总")
                .font(.subheadline.weight(.bold))

            summaryRow(title: "本周充电（周一至今）", value: "\(week.count) 次 · \(ChargeFormatters.formatDurationCompact(week.totalDurationSec))\(week.totalMah > 0 ? " · \(week.totalMah)mAh" : "")")
            Divider()
            summaryRow(title: "本月充电", value: "\(month.count) 次 · \(ChargeFormatters.formatDurationCompact(month.totalDurationSec))\(month.totalWh > 0 ? String(format: " · %.1fWh", month.totalWh) : "")")
            Divider()
            summaryRow(title: "历史总计", value: "\(all.count) 次 · \(ChargeFormatters.formatDurationCompact(all.totalDurationSec)) · \(String(format: "%.2f", all.equivCycles))循环")
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func summaryRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.footnote.weight(.bold))
                .monospacedDigit()
        }
    }

    private var recentSessionsCard: some View {
        let list = Array(store.allSessionsIncludingActive().prefix(5))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近充电记录")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button("查看全部 ›") {
                    store.selectedTab = 3
                }
                .font(.caption.weight(.semibold))
            }

            if list.isEmpty {
                Text("暂无充电记录，插上充电线或点上方按钮即可开始统计")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else {
                ForEach(list) { s in
                    SessionRowView(session: s, store: store)
                    if s.id != list.last?.id {
                        Divider()
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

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

        var metaParts: [String] = []
        if let s = session.startLevel, let e = session.endLevel {
            metaParts.append("\(s)%→\(e)% (+\(max(0, e - s))%)")
        } else if let s = session.startLevel {
            metaParts.append("起始 \(s)%")
        }
        if let m = mah, m > 0 { metaParts.append("+\(m)mAh") }
        if let whVal = wh, whVal > 0 { metaParts.append(String(format: "%.2fWh", whVal)) }
        if let w = watts { metaParts.append(String(format: "约%.1fW(%@)", w, tier ?? "")) }
        if let sp = session.speedPctPerMin { metaParts.append(String(format: "%.2f%%/分", sp)) }
        return metaParts.isEmpty ? (session.source == "manual" ? "手动记录" : "自动记录") : metaParts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(session.chargeMode.icon) \(ChargeFormatters.formatTimeRange(start: session.startTime, end: session.endTime, isActive: isActive))")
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
