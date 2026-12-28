import Charts
import SwiftUI

struct DrainAnalysisView: View {
    @ObservedObject var store: ChargeStore

    @State private var chartTab: Int = 0 // 0=24小时曲线, 1=48小时曲线, 2=近7天掉电

    var body: some View {
        let diag = store.drainDiagnostics()
        return NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    liveDrainCard
                    batteryCurveCard(diag: diag)
                    overnightStandbyCard(report: diag.overnight)
                    diagnosticsCard(diag: diag)
                    dischargeHistoryCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("📉 掉电分析")
        }
    }

    // MARK: - 1. 实时掉电与双阶段续航预测看板
    private var liveDrainCard: some View {
        let live = store.liveDrainStatus()
        let today = store.todayDrainSummary

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                if store.state.activeSession != nil {
                    Text("⚡ 正在充电 · 拔线后自动监测掉电")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.white.opacity(0.92))
                } else {
                    Text("📉 离电使用中 · 实时掉电监测")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.white.opacity(0.92))
                }
                Spacer()
                HStack(spacing: 6) {
                    Text("🌡️ \(ChargeFormatters.thermalLabel(store.liveThermalState))")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(store.liveThermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue ? Color.red.opacity(0.45) : Color.white.opacity(0.18))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())

                    Button {
                        store.refreshDeviceSensors(sampleSource: "manual")
                        store.recordBatterySample(source: "manual", force: true)
                        store.showToast("📍 已打点记录当前电量：\(store.liveBatteryPercent)%")
                    } label: {
                        Text("📍 打点")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(.white.opacity(0.24))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                }
            }

            if let live {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("-\(live.dropPercent)%")
                            .font(.system(size: 42, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text("本轮已掉电（\(live.startLevel)% → \(live.currentLevel)%）")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.84))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(ChargeFormatters.formatDurationCompact(live.elapsedSec))
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text("已离电 · 耗电 \(live.drainedMah)mAh (\(String(format: "%.2fWh", live.drainedWh)))")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.84))
                    }
                }

                if live.isWarmOrHot {
                    Text("🔥 检测到当前机身偏热，高温会明显加快掉电，建议暂歇或散热")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.38))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                } else if let diff = live.rateVsBaselinePct, abs(diff) >= 8 {
                    let isSaving = diff < 0
                    Text(isSaving
                         ? "🌿 本轮比你近 7 天平时省电 \(abs(diff))%，续航表现很稳"
                         : "⚡ 本轮掉电比平时偏快 \(diff)%，可能处于高亮度/5G/高负载状态")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.94))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }

                HStack(spacing: 8) {
                    drainPill(
                        title: live.isHistoricalRateEstimate ? "参考掉电速" : "本轮掉电速",
                        value: live.drainRatePerHour.map { String(format: "%.1f%%/时", $0) } ?? "采样中"
                    )
                    drainPill(
                        title: "预计到 20%",
                        value: live.currentLevel <= 20
                            ? "已低于20%"
                            : (live.eta20Hours.map { String(format: "%.1fh", $0) } ?? "--"),
                        sub: live.currentLevel > 20 ? live.eta20TimeText : nil
                    )
                    drainPill(
                        title: "预计耗尽",
                        value: live.estRemainingHours.map { String(format: "%.1fh", $0) } ?? "--",
                        sub: live.estEmptyTimeText
                    )
                }
            } else {
                HStack(spacing: 8) {
                    drainPill(title: "今日总掉电", value: "-\(today.totalDropPct)%")
                    drainPill(title: "今日耗电", value: "\(today.totalDrainedMah)mAh")
                    drainPill(
                        title: "平均掉电速",
                        value: today.avgDrainRatePerHour.map { String(format: "%.1f%%/时", $0) } ?? "--"
                    )
                }
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.22, blue: 0.52), Color(red: 0.13, green: 0.37, blue: 0.82), Color(red: 0.04, green: 0.56, blue: 0.76)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color.blue.opacity(0.18), radius: 12, y: 5)
    }

    private func drainPill(title: String, value: String, sub: String? = nil) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(sub != nil ? "\(title) · \(sub!)" : title)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .padding(.horizontal, 4)
        .background(.white.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - 2. 仿「设置 → 电池」电量升降曲线 & 近 7 天掉电趋势
    private func batteryCurveCard(diag: DrainDiagnostics) -> some View {
        let samples = store.batterySamplesInLast(hours: chartTab == 1 ? 48 : 24)
        let dailyDrops = store.dailyDrainStats(days: 7)
        let week = store.weekDrainSummary

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("电量曲线与每日掉电")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Picker("图表", selection: $chartTab) {
                    Text("24小时").tag(0)
                    Text("48小时").tag(1)
                    Text("近7天").tag(2)
                }
                .pickerStyle(.segmented)
                .frame(width: 196)
            }

            if chartTab == 0 || chartTab == 1 {
                if samples.count >= 2 {
                    Chart(samples) { pt in
                        AreaMark(
                            x: .value("时间", pt.timestamp),
                            y: .value("电量", pt.level)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color.green.opacity(0.30), Color.blue.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .interpolationMethod(.catmullRom)

                        LineMark(
                            x: .value("时间", pt.timestamp),
                            y: .value("电量", pt.level)
                        )
                        .foregroundStyle(Color.green)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                        .interpolationMethod(.catmullRom)

                        PointMark(
                            x: .value("时间", pt.timestamp),
                            y: .value("电量", pt.level)
                        )
                        .foregroundStyle(pointColor(pt))
                        .symbolSize(28)
                    }
                    .chartYScale(domain: 0...100)
                    .chartYAxis {
                        AxisMarks(values: [0, 25, 50, 75, 100]) { v in
                            AxisGridLine()
                            AxisValueLabel {
                                if let iv = v.as(Int.self) {
                                    Text("\(iv)%").font(.caption2)
                                }
                            }
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 5)) { v in
                            AxisValueLabel {
                                if let dt = v.as(Date.self) {
                                    Text(ChargeFormatters.hhmmFormatter.string(from: dt))
                                        .font(.caption2)
                                }
                            }
                        }
                    }
                    .frame(height: 185)

                    HStack(spacing: 10) {
                        Label("充电", systemImage: "circle.fill").font(.caption2).foregroundStyle(.green)
                        Label("正常掉电", systemImage: "circle.fill").font(.caption2).foregroundStyle(.blue)
                        Label("发热掉电", systemImage: "circle.fill").font(.caption2).foregroundStyle(.orange)
                        Spacer()
                        Text("\(samples.count) 采样点")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    // 最快 / 最省电时段对比条
                    if diag.fastestWindow != nil || diag.slowestWindow != nil {
                        VStack(spacing: 6) {
                            if let fast = diag.fastestWindow {
                                windowRow(
                                    icon: "🔥",
                                    label: "近48h掉电最快",
                                    seg: fast,
                                    color: .orange
                                )
                            }
                            if let slow = diag.slowestWindow {
                                windowRow(
                                    icon: "🌿",
                                    label: "近48h最省电段",
                                    seg: slow,
                                    color: .green
                                )
                            }
                        }
                        .padding(10)
                        .background(Color(.tertiarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                } else {
                    VStack(spacing: 6) {
                        Text("当前已采集 \(samples.count) 个电量点（\(store.liveBatteryPercent)%）")
                            .font(.footnote.weight(.semibold))
                        Text("随着插拔充电、日常打开 App 及 iOS 后台定期刷新，这里会自动绘出类似「设置 → 电池」的电量升降曲线，并自动标注最快掉电与最省电时段。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
            } else {
                Chart(dailyDrops) { p in
                    BarMark(
                        x: .value("日期", p.dateKey),
                        y: .value("掉电%", p.dropPercent)
                    )
                    .foregroundStyle(Color.blue.gradient)
                    .cornerRadius(5)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 7)) { val in
                        AxisValueLabel {
                            if let key = val.as(String.self) {
                                Text(String(key.suffix(5))).font(.caption2)
                            }
                        }
                    }
                }
                .frame(height: 185)

                HStack {
                    Text("近7天总掉电：-\(week.totalDropPct)%（约 \(week.totalDrainedMah)mAh）")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("日均 \(String(format: "%.2f", diag.avgDailyBatteryEquiv)) 块电池")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.blue)
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func pointColor(_ pt: BatterySample) -> Color {
        if pt.isCharging { return .green }
        if pt.thermalRaw >= ProcessInfo.ThermalState.serious.rawValue { return .orange }
        return .blue
    }

    private func windowRow(icon: String, label: String, seg: DrainSegmentPeak, color: Color) -> some View {
        HStack {
            Text("\(icon) \(label)")
                .font(.caption2.weight(.bold))
                .foregroundStyle(color)
            Text("\(ChargeFormatters.hhmmFormatter.string(from: seg.startTime))~\(ChargeFormatters.hhmmFormatter.string(from: seg.endTime))")
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Spacer()
            Text("-\(seg.dropPercent)% · \(String(format: "%.1f", seg.ratePerHour))%/时")
                .font(.caption2.weight(.bold))
                .monospacedDigit()
        }
    }

    // MARK: - 3. 🌙 夜间待机掉电专项体检
    private func overnightStandbyCard(report: OvernightDrainReport) -> some View {
        let gradeColor: Color = {
            switch report.gradeColorName {
            case "green": return .green
            case "blue": return .blue
            case "orange": return .orange
            default: return .secondary
            }
        }()

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("🌙 夜间待机掉电检测")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text(report.gradeLabel)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(gradeColor.opacity(0.14))
                    .foregroundStyle(gradeColor)
                    .clipShape(Capsule())
            }

            if let drop = report.latestDropPct, let rate = report.latestRatePerHour, let dur = report.latestDurationSec {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("-\(drop)%")
                            .font(.title2.weight(.heavy))
                            .monospacedDigit()
                            .foregroundStyle(gradeColor)
                        Text("最近一夜（\(report.latestDateText ?? "") · \(ChargeFormatters.formatDurationCompact(dur))）")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(format: "%.1f%%/时", rate))
                            .font(.title3.weight(.bold))
                            .monospacedDigit()
                        if let avg = report.avgRatePerHour, report.nightCount > 1 {
                            Text("近 \(report.nightCount) 晚均值 \(String(format: "%.1f", avg))%/时")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("参考：≤0.8 极佳 · ≤1.5 正常")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Text("晚上不插线放置过夜（22:00 后至次日早间超过 4 小时）后，这里会自动统计每小时待机掉电速率，帮你一眼判断有没有后台偷跑电。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - 4. 续航深度诊断 + 高/中/低电量区掉电速度对比
    private func diagnosticsCard(diag: DrainDiagnostics) -> some View {
        let today = store.todayDrainSummary
        let week = store.weekDrainSummary

        return VStack(alignment: .leading, spacing: 12) {
            Text("🔋 续航与掉电深度诊断")
                .font(.subheadline.weight(.bold))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                kpiBox(title: "今日总掉电", value: "-\(today.totalDropPct)% · \(today.totalDrainedMah)mAh", color: .blue)
                kpiBox(title: "近7天日均耗电", value: diag.avgDailyDropPct > 0 ? "-\(String(format: "%.0f", diag.avgDailyDropPct))% (\(String(format: "%.2f", diag.avgDailyBatteryEquiv))块)" : "--", color: .primary)
                kpiBox(title: "综合掉电速度", value: week.avgDrainRatePerHour.map { String(format: "%.1f %%/小时", $0) } ?? "--", color: .orange)
                kpiBox(title: "满电理论总续航", value: week.estFullHours.map { String(format: "约 %.1f 小时", $0) } ?? "--", color: .green)
                kpiBox(title: "单次最长坚持续航", value: diag.longestEnduranceSec > 0 ? ChargeFormatters.formatDurationCompact(diag.longestEnduranceSec) : "--", color: .primary)
                kpiBox(title: "快掉 / 发热段数", value: "\(diag.fastDrainCount) 次快掉 · \(diag.hotDrainCount) 次偏热", color: diag.hotDrainCount > 0 ? .orange : .secondary)
            }

            // 高 / 中 / 低电量区间掉电速率对比
            if !diag.bandStats.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text("不同电量区间掉电速度对比")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)

                    let maxRate = max(1.0, diag.bandStats.map(\.ratePerHour).max() ?? 1.0)
                    ForEach(diag.bandStats) { band in
                        let barColor: Color = band.id == "high" ? .green : band.id == "mid" ? .blue : .orange
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(band.label)（\(band.rangeText)）")
                                    .font(.caption.weight(.semibold))
                                Spacer()
                                Text(String(format: "%.1f%%/时", band.ratePerHour))
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(barColor)
                                Text("(\(ChargeFormatters.formatDurationCompact(TimeInterval(band.sampleMinutes * 60))))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color(.tertiarySystemFill)).frame(height: 6)
                                    Capsule().fill(barColor.gradient)
                                        .frame(width: max(10, geo.size.width * CGFloat(min(1.0, band.ratePerHour / maxRate))), height: 6)
                                }
                            }
                            .frame(height: 6)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                ForEach(diag.tips, id: \.self) { tip in
                    Text("💡 \(tip)")
                        .font(.caption)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.blue.opacity(0.09))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func kpiBox(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.footnote.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(Color(.tertiarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - 5. 完整离电掉电周期明细（每次拔线 → 下次插线）
    private var dischargeHistoryCard: some View {
        let list = Array(store.allDischargesIncludingActive().prefix(20))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("📜 离电掉电周期明细")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("共 \(store.allDischargesIncludingActive().count) 段")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if list.isEmpty {
                Text("拔掉充电线后会自动开始记录每段离电续航、耗电 mAh 与掉电速率")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            } else {
                ForEach(list) { d in
                    dischargeRow(d)
                    if d.id != list.last?.id {
                        Divider()
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func dischargeRow(_ d: DischargeSession) -> some View {
        let isActive = store.state.activeSession == nil && store.state.activeDischarge?.id == d.id
        let cap = store.effectiveCapacityMah
        let v = store.state.batteryProfile.nominalVoltage
        let mah = d.drainedMah(effectiveCapacity: cap)
        let wh = d.drainedWh(effectiveCapacity: cap, nominalVoltage: v)
        let wasHot = (d.peakThermalRaw ?? 0) >= ProcessInfo.ThermalState.serious.rawValue

        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isActive
                     ? "📱 \(ChargeFormatters.startRangeFormatter.string(from: d.startTime)) ~ 使用中"
                     : "📉 \(ChargeFormatters.formatTimeRange(start: d.startTime, end: d.endTime, isActive: false))")
                    .font(.footnote.weight(.bold))

                Text("\(d.startLevel)% → \(d.endLevel)% (-\(d.dropPercent)%) · 消耗 \(mah)mAh · \(String(format: "%.2fWh", wh))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack(spacing: 5) {
                    if let rate = d.drainPctPerHour, let label = d.drainSpeedLabel {
                        let color: Color = rate <= 4 ? .green : rate <= 8 ? .blue : rate <= 14 ? .orange : .red
                        pillTag("\(String(format: "%.1f", rate))%/时 · \(label)", bg: color.opacity(0.14), fg: color)
                    }
                    if let fullH = d.estFullBatteryHours {
                        pillTag("满电约\(String(format: "%.1f", fullH))h", bg: Color(.tertiarySystemFill), fg: .secondary)
                    }
                    if d.isOvernightIdle {
                        pillTag("🌙 夜间待机", bg: Color.indigo.opacity(0.15), fg: .indigo)
                    }
                    if wasHot {
                        pillTag("🔥 期间偏热", bg: Color.red.opacity(0.14), fg: .red)
                    }
                    if d.lowPowerUsed == true {
                        pillTag("🟡 低电量", bg: Color.yellow.opacity(0.22), fg: .orange)
                    }
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text(ChargeFormatters.formatDurationLong(d.durationSec))
                    .font(.footnote.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.blue)

                if isActive {
                    Text("离电中")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.15))
                        .foregroundStyle(.blue)
                        .clipShape(Capsule())
                } else {
                    Button("删除") {
                        store.deleteDischargeSession(id: d.id)
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 3)
    }

    private func pillTag(_ text: String, bg: Color, fg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(Capsule())
    }
}
