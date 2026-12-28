import Charts
import PhotosUI
import SwiftUI
import UIKit

struct DrainAndAppsView: View {
    @ObservedObject var store: ChargeStore

    @State private var chartTab: Int = 0 // 0=24小时曲线, 1=近7天掉电
    @State private var appScopeTab: Int = 0 // 0=按天, 1=近7天, 2=近30天
    @State private var selectedDate: Date = Date()
    @State private var selectedPhotoItems: [PhotosPickerItem] = []

    @State private var showAddAppSheet = false
    @State private var draftAppName = ""
    @State private var draftPercent = ""
    @State private var draftScreenMins = ""
    @State private var draftBgMins = ""

    private var selectedDateKey: String {
        ChargeFormatters.dayKeyFormatter.string(from: selectedDate)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    liveDrainCard
                    batteryCurveCard
                    appUsageCard
                    dischargeHistoryCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("📉 掉电与应用")
            .onChange(of: selectedPhotoItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                let targetKey = selectedDateKey
                Task {
                    var loaded: [UIImage] = []
                    for item in newItems {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let img = UIImage(data: data) {
                            loaded.append(img)
                        }
                    }
                    selectedPhotoItems = []
                    if loaded.isEmpty {
                        store.showToast("未能读取所选图片，请重试")
                    } else {
                        await store.importBatteryScreenshots(loaded, for: targetKey)
                    }
                }
            }
            .sheet(isPresented: $showAddAppSheet) {
                addManualAppSheet
            }
        }
    }

    // MARK: - 1. 实时掉电与续航看板
    private var liveDrainCard: some View {
        let live = store.liveDrainStatus()
        let today = store.todayDrainSummary

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                if store.state.activeSession != nil {
                    Text("⚡ 当前正在充电 · 拔线后自动监测掉电")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.white.opacity(0.92))
                } else {
                    Text("📉 离电使用中 · 实时掉电监测")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.white.opacity(0.92))
                }
                Spacer()
                Button {
                    store.refreshDeviceSensors(sampleSource: "manual")
                    store.recordBatterySample(source: "manual", force: true)
                    store.showToast("📍 已打点记录当前电量：\(store.liveBatteryPercent)%")
                } label: {
                    Text("📍 打点")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.22))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }

            if let live {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("-\(live.dropPercent)%")
                            .font(.system(size: 40, weight: .heavy, design: .rounded))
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
                        Text("已离电 · 约耗 \(live.drainedMah)mAh")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.84))
                    }
                }

                HStack(spacing: 8) {
                    drainPill(
                        title: "掉电速度",
                        value: live.drainRatePerHour.map { String(format: "%.1f%%/时", $0) } ?? "采样中"
                    )
                    drainPill(
                        title: "预计还能用",
                        value: live.estRemainingHours.map { String(format: "约%.1fh", $0) } ?? "待积累"
                    )
                    drainPill(
                        title: "今日总掉电",
                        value: "-\(today.totalDropPct)%"
                    )
                }
            } else {
                HStack(spacing: 8) {
                    drainPill(title: "今日总掉电", value: "-\(today.totalDropPct)%")
                    drainPill(title: "今日耗电", value: "\(today.totalDrainedMah)mAh")
                    drainPill(
                        title: "平均掉电",
                        value: today.avgDrainRatePerHour.map { String(format: "%.1f%%/时", $0) } ?? "--"
                    )
                }
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color(red: 0.09, green: 0.25, blue: 0.56), Color(red: 0.14, green: 0.39, blue: 0.85), Color(red: 0.05, green: 0.58, blue: 0.78)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color.blue.opacity(0.18), radius: 12, y: 5)
    }

    private func drainPill(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(.white.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - 2. 仿「设置 → 电池」24小时电量曲线 & 近7天掉电柱状图
    private var batteryCurveCard: some View {
        let samples = store.batterySamplesInLast(hours: 24)
        let dailyDrops = store.dailyDrainStats(days: 7)
        let week = store.weekDrainSummary

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("电量变化趋势")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Picker("图表", selection: $chartTab) {
                    Text("24小时曲线").tag(0)
                    Text("近7天掉电").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(width: 176)
            }

            if chartTab == 0 {
                if samples.count >= 2 {
                    Chart(samples) { pt in
                        AreaMark(
                            x: .value("时间", pt.timestamp),
                            y: .value("电量", pt.level)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color.green.opacity(0.32), Color.blue.opacity(0.05)],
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
                        .foregroundStyle(pt.isCharging ? Color.green : Color.blue)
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
                    .frame(height: 175)

                    HStack(spacing: 12) {
                        Label("绿点 = 充电中", systemImage: "circle.fill")
                            .font(.caption2)
                            .foregroundStyle(.green)
                        Label("蓝点 = 掉电中", systemImage: "circle.fill")
                            .font(.caption2)
                            .foregroundStyle(.blue)
                        Spacer()
                        Text("已采样 \(samples.count) 点")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    VStack(spacing: 6) {
                        Text("当前已采集 \(samples.count) 个电量点（\(store.liveBatteryPercent)%）")
                            .font(.footnote.weight(.semibold))
                        Text("随着插拔充电、日常打开 App 及系统后台定期采样，这里会自动画出类似「设置 → 电池」的 24 小时电量升降曲线。")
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
                .frame(height: 175)

                HStack {
                    Text("近7天总掉电：-\(week.totalDropPct)%（约 \(week.totalDrainedMah)mAh）")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let fullH = week.estFullHours {
                        Text("满电续航约 \(String(format: "%.1f", fullH))h")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.blue)
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - 3. 每日应用耗电榜（仿「设置 → 电池」+ 离线截图 OCR 一键提取）
    private var appUsageCard: some View {
        let dayRecord = store.appUsageRecord(for: selectedDateKey)
        let agg7 = store.aggregatedAppUsage(days: 7)
        let agg30 = store.aggregatedAppUsage(days: 30)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("📱 电量去向 · 各应用耗电榜")
                    .font(.subheadline.weight(.bold))
                Spacer()
                if store.isRunningOCR {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            Picker("查看范围", selection: $appScopeTab) {
                Text("按天查看").tag(0)
                Text("近7天汇总").tag(1)
                Text("近30天汇总").tag(2)
            }
            .pickerStyle(.segmented)

            if appScopeTab == 0 {
                HStack {
                    Button {
                        shiftSelectedDate(-1)
                    } label: {
                        Image(systemName: "chevron.left.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(spacing: 1) {
                        Text(selectedDateKey)
                            .font(.footnote.weight(.bold))
                            .monospacedDigit()
                        if let rec = dayRecord {
                            Text("共 \(rec.items.count) 个应用 · 更新于 \(ChargeFormatters.hhmmFormatter.string(from: rec.updatedAt))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("这一天暂无应用耗电档案")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button {
                        shiftSelectedDate(1)
                    } label: {
                        Image(systemName: "chevron.right.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Calendar.current.isDateInToday(selectedDate) ? Color(.quaternaryLabel) : Color.secondary)
                    }
                    .disabled(Calendar.current.isDateInToday(selectedDate))
                }
                .padding(.vertical, 2)

                // 导入截图 OCR + 手动录入按钮
                HStack(spacing: 8) {
                    PhotosPicker(
                        selection: $selectedPhotoItems,
                        maxSelectionCount: 5,
                        matching: .images
                    ) {
                        HStack(spacing: 5) {
                            Image(systemName: "photo.on.rectangle.angled")
                            Text("导入“设置→电池”截图")
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(Color.blue)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    Button {
                        draftAppName = ""
                        draftPercent = ""
                        draftScreenMins = ""
                        draftBgMins = ""
                        showAddAppSheet = true
                    } label: {
                        Text("➕ 手动记")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 12)
                            .frame(height: 38)
                            .background(Color(.tertiarySystemFill))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }

                // 诚实说明 + 超快分享玩法提示
                Text("💡 苹果系统锁死了各 App 耗电底层权限，第三方 App 无法后台直读。打开「设置 → 电池」截屏后点右上角「分享 → 本 App」（或点上方按钮一次多选长列表截图），本机离线 OCR 一秒识别所有应用占比与亮屏时长，永久按日/按月归档！")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.blue.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                if let rec = dayRecord, !rec.items.isEmpty {
                    let maxPct = max(1, rec.items.map(\.percent).max() ?? 1)
                    let dayDropMah = estimatedDayDrainedMah(for: selectedDateKey)

                    VStack(spacing: 10) {
                        ForEach(rec.items) { item in
                            appUsageRow(
                                name: item.appName,
                                percentText: "\(item.percent)%",
                                ratio: Double(item.percent) / Double(maxPct),
                                subtitle: formatUsageDetail(screen: item.screenMinutes, bg: item.backgroundMinutes),
                                mahEstimate: dayDropMah > 0 ? Int(round(Double(item.percent) / 100.0 * Double(dayDropMah))) : nil,
                                onDelete: {
                                    store.deleteAppUsageItem(dateKey: selectedDateKey, itemId: item.id)
                                }
                            )
                            if item.id != rec.items.last?.id {
                                Divider()
                            }
                        }
                    }
                    .padding(.top, 4)

                    HStack {
                        Spacer()
                        Button("清空当天列表", role: .destructive) {
                            store.clearAppUsage(for: selectedDateKey)
                        }
                        .font(.caption2)
                    }
                } else {
                    Text("导入一张「设置 → 电池」截图，马上像系统电池一样展示每个 App 吃掉了多少电量")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .multilineTextAlignment(.center)
                }
            } else {
                let list = appScopeTab == 1 ? agg7 : agg30
                if list.isEmpty {
                    Text("近 \(appScopeTab == 1 ? 7 : 30) 天暂无已归档的应用耗电记录，切回「按天查看」导入截图即可自动汇总排行。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .multilineTextAlignment(.center)
                } else {
                    let shown = Array(list.prefix(15))
                    let topShare = max(1.0, shown.first?.totalWeightedShare ?? 1.0)
                    VStack(spacing: 10) {
                        ForEach(shown) { agg in
                            let detail = aggregateSubtitle(agg)
                            appUsageRow(
                                name: agg.appName,
                                percentText: String(format: "%.1f%%", agg.totalWeightedShare),
                                ratio: agg.totalWeightedShare / topShare,
                                subtitle: detail,
                                mahEstimate: nil,
                                onDelete: nil
                            )
                            if agg.id != shown.last?.id {
                                Divider()
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func appUsageRow(
        name: String,
        percentText: String,
        ratio: Double,
        subtitle: String,
        mahEstimate: Int?,
        onDelete: (() -> Void)?
    ) -> some View {
        let badgeColor = deterministicColor(for: name)
        return HStack(spacing: 10) {
            Text(String(name.prefix(1)).uppercased())
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(badgeColor.gradient)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name)
                        .font(.footnote.weight(.bold))
                        .lineLimit(1)
                    Spacer()
                    Text(percentText)
                        .font(.footnote.weight(.heavy))
                        .monospacedDigit()
                        .foregroundStyle(.blue)
                    if let mah = mahEstimate, mah > 0 {
                        Text("≈\(mah)mAh")
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color(.tertiarySystemFill))
                            .frame(height: 6)
                        Capsule()
                            .fill(badgeColor.gradient)
                            .frame(width: max(8, geo.size.width * CGFloat(min(1.0, max(0.03, ratio)))), height: 6)
                    }
                }
                .frame(height: 6)

                HStack {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    if let onDelete {
                        Button("删") {
                            onDelete()
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - 4. 历史掉电周期明细（每次拔线 → 下次插线）
    private var dischargeHistoryCard: some View {
        let list = Array(store.allDischargesIncludingActive().prefix(15))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("🔋 离电掉电周期明细")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("共 \(store.allDischargesIncludingActive().count) 段")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if list.isEmpty {
                Text("拔掉充电线后会自动开始记录每段离电续航与掉电速度")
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

        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isActive
                     ? "📱 \(ChargeFormatters.startRangeFormatter.string(from: d.startTime)) ~ 使用中"
                     : "📉 \(ChargeFormatters.formatTimeRange(start: d.startTime, end: d.endTime, isActive: false))")
                    .font(.footnote.weight(.bold))

                Text("\(d.startLevel)% → \(d.endLevel)% (-\(d.dropPercent)%) · 耗电约 \(mah)mAh · \(String(format: "%.2fWh", wh))")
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

    // MARK: - 手动录入 Sheet
    private var addManualAppSheet: some View {
        NavigationStack {
            Form {
                Section("应用耗电信息（\(selectedDateKey)）") {
                    TextField("应用名称（如：微信、抖音）", text: $draftAppName)
                    TextField("耗电占比 %（如：35）", text: $draftPercent)
                        .keyboardType(.numberPad)
                    TextField("屏幕使用分钟数（选填，如：120）", text: $draftScreenMins)
                        .keyboardType(.numberPad)
                    TextField("后台活动分钟数（选填，如：18）", text: $draftBgMins)
                        .keyboardType(.numberPad)
                }
            }
            .navigationTitle("手动记录应用耗电")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showAddAppSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let pct = Int(draftPercent) ?? 0
                        let scr = Int(draftScreenMins)
                        let bg = Int(draftBgMins)
                        store.addOrUpdateAppUsageItem(
                            dateKey: selectedDateKey,
                            appName: draftAppName,
                            percent: pct,
                            screenMinutes: scr,
                            backgroundMinutes: bg
                        )
                        showAddAppSheet = false
                    }
                    .disabled(draftAppName.trimmingCharacters(in: .whitespaces).isEmpty || (Int(draftPercent) ?? 0) <= 0)
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Helpers
    private func shiftSelectedDate(_ deltaDays: Int) {
        if let next = Calendar.current.date(byAdding: .day, value: deltaDays, to: selectedDate) {
            if next <= Date() {
                selectedDate = next
            }
        }
    }

    private func estimatedDayDrainedMah(for dateKey: String) -> Int {
        let cap = store.effectiveCapacityMah
        let drops = store.allDischargesIncludingActive()
            .filter { ChargeFormatters.dayKeyFormatter.string(from: $0.endTime) == dateKey }
            .reduce(0) { $0 + $1.dropPercent }
        if drops > 0 {
            return Int(round(Double(drops) / 100.0 * Double(cap)))
        }
        return cap
    }

    private func formatUsageDetail(screen: Int?, bg: Int?) -> String {
        var parts: [String] = []
        if let s = screen, s > 0 {
            parts.append("屏幕使用 \(formatMinutes(s))")
        }
        if let b = bg, b > 0 {
            parts.append("后台 \(formatMinutes(b))")
        }
        return parts.isEmpty ? "来自「设置 → 电池」记录" : parts.joined(separator: " · ")
    }

    private func aggregateSubtitle(_ agg: AggregatedAppUsage) -> String {
        var parts: [String] = ["出现 \(agg.daysCount) 天 · 日均 \(String(format: "%.1f%%", agg.avgPercent))"]
        if agg.totalScreenMinutes > 0 {
            parts.append("累计亮屏 \(formatMinutes(agg.totalScreenMinutes))")
        }
        if agg.totalBackgroundMinutes > 0 {
            parts.append("后台 \(formatMinutes(agg.totalBackgroundMinutes))")
        }
        return parts.joined(separator: " · ")
    }

    private func formatMinutes(_ mins: Int) -> String {
        let h = mins / 60
        let m = mins % 60
        if h > 0 && m > 0 { return "\(h)小时\(m)分" }
        if h > 0 { return "\(h)小时" }
        return "\(m)分钟"
    }

    private func deterministicColor(for name: String) -> Color {
        if name.contains("微信") { return .green }
        if name.contains("抖音") || name.contains("TikTok") { return .pink }
        if name.contains("小红书") || name.contains("微博") { return .red }
        if name.contains("Safari") || name.contains("支付宝") || name.contains("QQ") { return .blue }
        if name.contains("淘宝") || name.contains("美团") { return .orange }
        let palette: [Color] = [.blue, .teal, .indigo, .orange, .purple, .mint, .cyan, .pink]
        let hash = abs(name.unicodeScalars.reduce(0) { $0 * 31 + Int($1.value) })
        return palette[hash % palette.count]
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
