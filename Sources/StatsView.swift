import Charts
import SwiftUI

struct StatsView: View {
    @ObservedObject var store: ChargeStore

    @State private var rangeDays: Int = 7 // 7 | 30 | 0
    @State private var chartMode: Int = 0 // 0=时长, 1=次数
    @State private var calMonthDate: Date = Date()
    @State private var selectedDayKey: String = ChargeFormatters.dayKeyFormatter.string(from: Date())

    private var sinceDate: Date? {
        guard rangeDays > 0 else { return nil }
        return Calendar.current.date(byAdding: .day, value: -rangeDays, to: Date())
    }

    var body: some View {
        let sum = store.summarySince(sinceDate)
        let dailyPoints = store.dailyStats(days: rangeDays == 30 ? 30 : 7)
        let all = store.allSessionsIncludingActive()
        let filtered = all.filter { s in
            guard let since = sinceDate else { return true }
            return s.startTime >= since
        }
        let daySessions = all.filter { ChargeFormatters.dayKeyFormatter.string(from: $0.startTime) == selectedDayKey }

        return NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Picker("周期", selection: $rangeDays) {
                        Text("近 7 天").tag(7)
                        Text("近 30 天").tag(30)
                        Text("全部统计").tag(0)
                    }
                    .pickerStyle(.segmented)

                    // 6 KPI 网格
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        kpiCard("总充电次数", "\(sum.count) 次", .blue)
                        kpiCard("总充电时长", ChargeFormatters.formatDurationCompact(sum.totalDurationSec), .green)
                        kpiCard("估算充入总量", "\(sum.totalMah) mAh", .primary)
                        kpiCard("平均充电功率", sum.avgWatts.map { String(format: "%.1f W", $0) } ?? "--", .orange)
                        kpiCard("单次平均时长", ChargeFormatters.formatDurationCompact(sum.avgDurationSec), .primary)
                        kpiCard("最长 / 等效循环", "\(ChargeFormatters.formatDurationCompact(sum.maxDurationSec)) · \(String(format: "%.2f", sum.equivCycles))次", .primary)
                    }

                    // Apple 原生 Charts 每日趋势图
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("每日充电趋势")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            Picker("维度", selection: $chartMode) {
                                Text("按时长").tag(0)
                                Text("按次数").tag(1)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 136)
                        }

                        Chart(dailyPoints) { p in
                            BarMark(
                                x: .value("日期", p.dateKey),
                                y: .value(chartMode == 0 ? "分钟" : "次数", chartMode == 0 ? p.durationMin : Double(p.count))
                            )
                            .foregroundStyle(chartMode == 0 ? Color.green : Color.blue)
                            .cornerRadius(4)
                        }
                        .chartXAxis {
                            AxisMarks(values: .automatic(desiredCount: 7)) { val in
                                AxisValueLabel {
                                    if let key = val.as(String.self) {
                                        Text(String(key.suffix(5)))
                                            .font(.caption2)
                                    }
                                }
                            }
                        }
                        .frame(height: 175)
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // 月度充电日历
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("充电日历")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            HStack(spacing: 12) {
                                Button {
                                    shiftCalendarMonth(-1)
                                } label: {
                                    Image(systemName: "chevron.left.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                Text(monthTitle(calMonthDate))
                                    .font(.footnote.weight(.bold))
                                Button {
                                    shiftCalendarMonth(1)
                                } label: {
                                    Image(systemName: "chevron.right.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }

                        calendarGridView(allSessions: all)

                        Divider()

                        Text("\(selectedDayKey) 充电明细 (\(daySessions.count) 次)")
                            .font(.caption.weight(.bold))
                        if daySessions.isEmpty {
                            Text("这一天没有充电记录")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        } else {
                            ForEach(daySessions) { s in
                                SessionRowView(session: s, store: store)
                                if s.id != daySessions.last?.id { Divider() }
                            }
                        }
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // 完整历史列表
                    VStack(alignment: .leading, spacing: 10) {
                        Text("历史充电记录 (\(filtered.count) 次)")
                            .font(.subheadline.weight(.bold))
                        if filtered.isEmpty {
                            Text("暂无历史记录")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 20)
                        } else {
                            ForEach(filtered.prefix(60)) { s in
                                SessionRowView(session: s, store: store)
                                if s.id != filtered.prefix(60).last?.id { Divider() }
                            }
                        }
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("📊 统计与日历")
        }
    }

    private func kpiCard(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func shiftCalendarMonth(_ delta: Int) {
        if let d = Calendar.current.date(byAdding: .month, value: delta, to: calMonthDate) {
            calMonthDate = d
        }
    }

    private func monthTitle(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy年M月"
        return f.string(from: date)
    }

    private func calendarGridView(allSessions: [ChargeSession]) -> some View {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: calMonthDate)
        let firstDay = cal.date(from: comps) ?? calMonthDate
        let range = cal.range(of: .day, in: .month, for: firstDay) ?? 1..<31
        let firstWeekday = cal.component(.weekday, from: firstDay) - 1 // 0=周日
        let monthPrefix = ChargeFormatters.monthKeyFormatter.string(from: firstDay)
        let todayKey = ChargeFormatters.dayKeyFormatter.string(from: Date())

        var map: [String: (count: Int, sec: TimeInterval)] = [:]
        for s in allSessions {
            let k = ChargeFormatters.dayKeyFormatter.string(from: s.startTime)
            if k.hasPrefix(monthPrefix) {
                let cur = map[k] ?? (0, 0)
                map[k] = (cur.count + 1, cur.sec + s.durationSec)
            }
        }

        let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
        let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

        return VStack(spacing: 6) {
            LazyVGrid(columns: cols, spacing: 4) {
                ForEach(weekdays, id: \.self) { w in
                    Text(w)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            LazyVGrid(columns: cols, spacing: 4) {
                ForEach(0..<firstWeekday, id: \.self) { _ in
                    Color.clear.frame(height: 44)
                }
                ForEach(Array(range), id: \.self) { day in
                    let ds = String(format: "%@-%02d", monthPrefix, day)
                    let info = map[ds]
                    let isSel = ds == selectedDayKey
                    let isToday = ds == todayKey

                    Button {
                        selectedDayKey = ds
                    } label: {
                        VStack(spacing: 1) {
                            Text("\(day)")
                                .font(.caption.weight(.semibold))
                            if let info, info.count > 0 {
                                Text("\(info.count)次")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(isSel ? .white : .blue)
                                Text(ChargeFormatters.formatDurationCompact(info.sec))
                                    .font(.system(size: 8))
                                    .foregroundStyle(isSel ? .white.opacity(0.9) : .green)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(isSel ? Color.green : (isToday ? Color.green.opacity(0.14) : Color.clear))
                        )
                        .foregroundStyle(isSel ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
