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
            .background(Color(.systemGroupedBackground))
            .navigationTitle("⚡ \(store.displayDeviceName)")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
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
                            .background(Color.green.opacity(0.14))
                            .foregroundStyle(.green)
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

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(isCharging ? "⚡ 正在充电 · 原生实时监测" : "🔋 离电使用中 · 实时监测掉电")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                HStack(spacing: 6) {
                    Text("🌡️ \(ChargeFormatters.thermalLabel(store.liveThermalState))")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.white.opacity(0.2))
                        .clipShape(Capsule())
                    if store.liveLowPowerMode {
                        Text("低电量")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.yellow.opacity(0.32))
                            .clipShape(Capsule())
                    }
                }
                .foregroundStyle(.white)
            }

            HStack(alignment: .firstTextBaseline) {
                Text("\(store.liveBatteryPercent)%")
                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    if isCharging {
                        Text(ChargeFormatters.formatClock(liveEst?.elapsedSec ?? 0))
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    } else if let drain = liveDrain {
                        Text("-\(drain.dropPercent)% · \(ChargeFormatters.formatDurationCompact(drain.elapsedSec))")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    } else {
                        Text("等待插线")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    if let s = active?.startLevel {
                        Text("起始 \(s)% · 容量 \(store.effectiveCapacityMah)mAh")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.84))
                    } else if let drain = liveDrain {
                        let rateStr = drain.drainRatePerHour.map { String(format: "%.1f%%/时", $0) } ?? "采样中"
                        let remStr = drain.estRemainingHours.map { String(format: " · 约剩%.1fh", $0) } ?? ""
                        Text("离电起始 \(drain.startLevel)% · \(rateStr)\(remStr)")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.84))
                    } else {
                        Text("实际容量 \(store.effectiveCapacityMah)mAh")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.84))
                    }
                }
            }

            if isCharging, let est = liveEst {
                let parts: [String] = [
                    est.estMahAdded.map { "已充入约 +\($0)mAh" },
                    est.estWhAdded.map { String(format: "%.2fWh", $0) },
                    est.eta80Text.map { "预计 \($0) 达80%" },
                    est.eta100Text.map { "\($0) 充满" }
                ].compactMap { $0 }

                if !parts.isEmpty {
                    Text(parts.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.9))
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ChargeMode.allCases) { mode in
                            let selected = (active?.chargeMode ?? .wired) == mode
                            Button {
                                store.setActiveChargeMode(mode)
                            } label: {
                                Text("\(mode.icon) \(mode.label)")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(selected ? Color.white : Color.white.opacity(0.18))
                                    .foregroundStyle(selected ? Color(red: 0.02, green: 0.59, blue: 0.41) : Color.white)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
                .padding(.top, 2)
            } else if let last = store.state.sessions.first {
                let wText = last.avgWatts(effectiveCapacity: store.effectiveCapacityMah, nominalVoltage: store.state.batteryProfile.nominalVoltage)
                    .map { String(format: " · 约%.1fW", $0) } ?? ""
                Text("上次：\(ChargeFormatters.formatTimeRange(start: last.startTime, end: last.endTime, isActive: false)) · \(ChargeFormatters.formatDurationCompact(last.durationSec))\(wText)")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            } else {
                Text("配置快捷指令后，插上充电线直接弹出本 App（不跳浏览器）")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }

            Button {
                if isCharging {
                    let res = store.stopCharge()
                    if let f = res.finished {
                        store.showToast("🔋 本次充电已保存：\(ChargeFormatters.formatDurationLong(f.durationSec))")
                    } else if res.ignoredShort {
                        store.showToast("已忽略 5 秒内短插误触")
                    }
                } else {
                    _ = store.startCharge(source: "manual")
                    store.showToast("⚡ 已手动开始充电计时")
                }
            } label: {
                Text(isCharging ? "⏹ 结束本次充电" : "⚡ 手动开始计时")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(isCharging ? Color.black.opacity(0.24) : Color.white.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .padding(.top, 4)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: isCharging
                    ? [Color(red: 0.02, green: 0.59, blue: 0.41), Color(red: 0.06, green: 0.72, blue: 0.51), Color(red: 0.05, green: 0.65, blue: 0.91)]
                    : [Color(red: 0.12, green: 0.16, blue: 0.23), Color(red: 0.20, green: 0.25, blue: 0.33), Color(red: 0.06, green: 0.46, blue: 0.43)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: (isCharging ? Color.green : Color.black).opacity(0.18), radius: 14, y: 6)
    }

    private var drainQuickStrip: some View {
        let todayDrain = store.todayDrainSummary
        let todayKey = ChargeFormatters.dayKeyFormatter.string(from: Date())
        let topApp = store.appUsageRecord(for: todayKey)?.items.first
        let rateText = todayDrain.avgDrainRatePerHour.map { String(format: "%.1f%%/时", $0) } ?? "--"
        let fullText = todayDrain.estFullHours.map { String(format: "%.1fh", $0) } ?? "--"
        let topAppText = topApp.map { "\($0.appName) \($0.percent)%" } ?? "点此导截图"

        return Button {
            store.selectedTab = 1
        } label: {
            VStack(spacing: 10) {
                HStack {
                    Text("📉 今日掉电与应用耗电速览")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("查看曲线与排行 ›")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.blue)
                }

                HStack(spacing: 4) {
                    miniStatCol(val: "-\(todayDrain.totalDropPct)%", title: "今日掉电", color: .blue)
                    miniStatCol(val: rateText, title: "掉电速率", color: .orange)
                    miniStatCol(val: fullText, title: "预估满电", color: .green)
                    miniStatCol(val: topAppText, title: "耗电最多App", color: .primary)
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
