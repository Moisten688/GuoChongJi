import Charts
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct BatteryHealthView: View {
    @ObservedObject var store: ChargeStore

    @State private var showLogImporter = false
    @State private var showPasteArea = false
    @State private var pastedLogText = ""

    @State private var selectedModelId = ""
    @State private var designMahText = ""
    @State private var healthPctText = ""
    @State private var voltageText = ""
    @State private var cyclesText = ""

    var body: some View {
        let prof = store.state.batteryProfile
        let hw = prof.hardwareReport
        let insights = store.insights()
        let designMah = store.designCapacityMah
        let actualMah = store.effectiveCapacityMah
        let lossMah = max(0, designMah - actualMah)
        let realHealth = store.displayHealthPct
        let availWh = Double(actualMah) / 1000.0 * prof.nominalVoltage

        return NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // 1. 电池健康环与容量主卡
                    HStack(spacing: 16) {
                        healthRingView(percent: realHealth, subtitle: hw != nil ? "实测健康度" : "校准健康度")
                            .frame(width: 112, height: 112)

                        VStack(alignment: .leading, spacing: 6) {
                            Text(hw != nil ? "✅ 系统日志实测 (\(hw!.reportDate))" : "📐 机型规格推算")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(hw != nil ? Color.green.opacity(0.15) : Color(.tertiarySystemFill))
                                .foregroundStyle(hw != nil ? .green : .secondary)
                                .clipShape(Capsule())

                            kvLine("出厂设计容量", "\(designMah) mAh", .primary)
                            kvLine("当前实际容量", "\(actualMah) mAh", .green)
                            kvLine("容量累计损耗", "-\(lossMah) mAh", .orange)
                            kvLine("当前可用能量", String(format: "%.2f Wh", availWh), .primary)
                            kvLine("硬件循环次数", prof.cycleCount.map { "\($0) 次" } ?? "待导入/填写", .blue)
                        }
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // 2. 硬件电压 / 温度 / 电流 / 寿命 10 项传感器面板
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("⚡ 电压 · 温度 · 硬件传感器档案")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            Text("🌡️ \(ChargeFormatters.thermalLabel(store.liveThermalState))")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            metricBox("标称工作电压", String(format: "%.2f V", prof.nominalVoltage), .blue)
                            metricBox("硬件峰值最高电压", hw?.maxVoltageV.map { String(format: "%.3f V", $0) } ?? "--", .blue)
                            metricBox("硬件历史最低电压", hw?.minVoltageV.map { String(format: "%.3f V", $0) } ?? "--", .primary)
                            metricBox("历史最高温度", hw?.maxTempC.map { String(format: "%.1f °C", $0) } ?? "--", (hw?.maxTempC ?? 0) >= 42 ? .red : .orange)
                            metricBox("平均工作温度", hw?.avgTempC.map { String(format: "%.1f °C", $0) } ?? "--", .green)
                            metricBox("历史最低温度", hw?.minTempC.map { String(format: "%.1f °C", $0) } ?? "--", .primary)
                            metricBox("出厂满充容量 FCC", hw?.maxFcc.map { "\($0) mAh" } ?? "--", .primary)
                            metricBox("最大充电电流", hw?.maxChargeCurrentMa.map { "\($0) mA" } ?? "--", .green)
                            metricBox("电池累计工作时长", hw?.operatingHours.map { "\($0) 小时" } ?? "--", .primary)
                            metricBox("高电量停留时长", hw?.highSocHours.map { "\($0) 小时" } ?? "--", .orange)
                        }

                        Text("说明：苹果 iOS 禁止第三方 App 实时直读传感器瞬时电压/温度，上方真实硬件数据通过导入 iPhone 自带「分析数据」日志 100% 本地精准解析。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // 3. 一键导入 Apple Analytics 日志
                    VStack(alignment: .leading, spacing: 10) {
                        Text("📥 导入 iPhone 官方电池体检日志")
                            .font(.subheadline.weight(.bold))

                        VStack(alignment: .leading, spacing: 4) {
                            Text("✨ 最快方式（推荐）：打开「设置 → 隐私与安全性 → 分析与改进 → 分析数据」，点最新不带 session 的 Analytics-2026-...ips.ca.synced → 右上角分享 → 直接点本 App 图标，一秒自动解析！")
                            Text("或者先「存储到文件」，再点下方「📂 导入分析日志」手动选择文件。")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)

                        HStack(spacing: 10) {
                            Button {
                                showLogImporter = true
                            } label: {
                                Text("📂 导入分析日志")
                                    .font(.footnote.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 38)
                                    .background(Color.blue)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }

                            Button {
                                let rep = AnalyticsParser.sampleReport()
                                store.applyHardwareReport(rep)
                                syncProfileFields()
                                store.showToast("✅ 已载入示例体检数据（导入真实日志可覆盖）")
                            } label: {
                                Text("✨ 示例数据体验")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 38)
                                    .background(Color(.tertiarySystemFill))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }

                        Button(showPasteArea ? "收起日志粘贴框 ▲" : "或者直接粘贴日志文本解析 ▼") {
                            showPasteArea.toggle()
                        }
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)

                        if showPasteArea {
                            TextEditor(text: $pastedLogText)
                                .frame(height: 96)
                                .padding(6)
                                .background(Color(.tertiarySystemGroupedBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            Button("立即解析粘贴日志") {
                                do {
                                    let rep = try AnalyticsParser.parse(pastedLogText)
                                    store.applyHardwareReport(rep)
                                    syncProfileFields()
                                    showPasteArea = false
                                    pastedLogText = ""
                                    store.showToast("✅ 体检完成：循环 \(rep.cycleCount.map(String.init) ?? "--")次 · 健康度 \(rep.realHealthPct.map { String(format: "%.1f%%", $0) } ?? "--")")
                                } catch {
                                    store.showToast("解析失败：\(error.localizedDescription)")
                                }
                            }
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(Color.green)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }

                        if !prof.hardwareHistory.isEmpty {
                            Divider()
                            Text("历史体检档案（对比电池衰减）")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            ForEach(prof.hardwareHistory.prefix(5)) { h in
                                HStack {
                                    Text(h.reportDate)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("循环 \(h.cycleCount.map(String.init) ?? "--")次 · \(h.nominalCapacity.map { "\($0)mAh" } ?? "--") · \(h.realHealthPct.map { String(format: "%.1f%%", $0) } ?? "--")")
                                        .font(.caption.weight(.semibold))
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // 4. 机型与电池规格手动校准
                    VStack(alignment: .leading, spacing: 10) {
                        Text("📱 机型规格与参数校准")
                            .font(.subheadline.weight(.bold))

                        Picker("iPhone 机型", selection: $selectedModelId) {
                            ForEach(IPhoneModelSpec.all) { m in
                                Text("\(m.name) (\(m.designMah)mAh)").tag(m.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .onChange(of: selectedModelId) { _, newId in
                            if let m = IPhoneModelSpec.all.first(where: { $0.id == newId }), m.id != "custom" {
                                designMahText = String(m.designMah)
                                voltageText = String(format: "%.2f", m.nominalVoltage)
                            }
                        }

                        HStack(spacing: 10) {
                            labeledField("出厂容量 (mAh)", text: $designMahText, kb: .numberPad)
                            labeledField("健康度 (%)", text: $healthPctText, kb: .decimalPad)
                        }
                        HStack(spacing: 10) {
                            labeledField("标称电压 (V)", text: $voltageText, kb: .decimalPad)
                            labeledField("当前循环 (选填)", text: $cyclesText, kb: .numberPad)
                        }

                        Button {
                            let dMah = Int(designMahText) ?? prof.designCapacityMah
                            let hPct = Double(healthPctText) ?? prof.healthPercent
                            let volt = Double(voltageText) ?? prof.nominalVoltage
                            let cyc = Int(cyclesText)
                            store.updateProfile(modelId: selectedModelId, designMah: dMah, healthPct: hPct, voltage: volt, cycles: cyc)
                        } label: {
                            Text("保存电池规格校准")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(Color.green)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // 5. 充电习惯诊断与 24 小时时段分布图
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("🩺 充电习惯与电池养护诊断")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            Text("养护分 \(insights.score)")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color.green.opacity(0.15))
                                .foregroundStyle(.green)
                                .clipShape(Capsule())
                        }

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            metricBox("平均充电功率", insights.avgWatts.map { String(format: "%.1f W", $0) } ?? "--", .green)
                            metricBox("平均充电速度", String(format: "%.2f %%/分", insights.avgSpeedPctPerMin), .blue)
                            metricBox("累计充入总量", "\(insights.totalMah) mAh", .primary)
                            metricBox("累计耗电 / 约电费", String(format: "%.3f度 · ¥%.2f", insights.totalKwh, insights.estCostYuan), .primary)
                            metricBox("平均充电间隔", insights.avgIntervalHours.map { String(format: "%.1f 小时", $0) } ?? "--", .primary)
                            metricBox("20-85% 健康占比", insights.healthyRatio.map { "\($0)%" } ?? "--", .green)
                        }

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                            habitChip("低电(<20%)", "\(insights.lowStartCount)次")
                            habitChip("满充(≥98%)", "\(insights.fullEndCount)次")
                            habitChip("长充(>3h)", "\(insights.overLongCount)次")
                            habitChip("常充高峰", insights.peakHour.map { "\($0)时" } ?? "--")
                        }

                        Text("24 小时充电时段分布（紫为夜间 22:00–6:00）")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)

                        Chart(insights.hours) { bucket in
                            BarMark(
                                x: .value("时段", bucket.hour),
                                y: .value("次数", bucket.count)
                            )
                            .foregroundStyle(bucket.count == 0 ? Color.gray.opacity(0.2) : (bucket.isNight ? Color.purple : Color.green))
                            .cornerRadius(3)
                        }
                        .chartXScale(domain: 0...23)
                        .chartXAxis {
                            AxisMarks(values: [0, 6, 12, 18, 23]) { val in
                                AxisValueLabel {
                                    if let h = val.as(Int.self) {
                                        Text("\(h)时").font(.caption2)
                                    }
                                }
                            }
                        }
                        .frame(height: 120)

                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(insights.tips, id: \.self) { tip in
                                Text("💡 \(tip)")
                                    .font(.caption)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.green.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("🔋 电池体检")
            .onAppear {
                syncProfileFields()
            }
            .fileImporter(
                isPresented: $showLogImporter,
                allowedContentTypes: [.item]
            ) { result in
                switch result {
                case .success(let url):
                    let granted = url.startAccessingSecurityScopedResource()
                    defer { if granted { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let data = try Data(contentsOf: url)
                        let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
                        let rep = try AnalyticsParser.parse(text)
                        store.applyHardwareReport(rep)
                        syncProfileFields()
                        store.showToast("✅ 体检成功！循环 \(rep.cycleCount.map(String.init) ?? "--")次 · 健康度 \(rep.realHealthPct.map { String(format: "%.1f%%", $0) } ?? "--")")
                    } catch {
                        store.showToast("解析失败：\(error.localizedDescription)")
                    }
                case .failure(let err):
                    store.showToast("选择文件失败：\(err.localizedDescription)")
                }
            }
        }
    }

    private func syncProfileFields() {
        let p = store.state.batteryProfile
        selectedModelId = p.modelId
        designMahText = String(p.designCapacityMah)
        healthPctText = String(format: "%.1f", p.healthPercent)
        voltageText = String(format: "%.2f", p.nominalVoltage)
        cyclesText = p.cycleCount.map(String.init) ?? ""
    }

    private func healthRingView(percent: Double, subtitle: String) -> some View {
        let clamped = max(0, min(100, percent))
        let color: Color = clamped >= 85 ? .green : clamped >= 80 ? .orange : .red
        return ZStack {
            Circle()
                .stroke(Color(.tertiarySystemFill), lineWidth: 11)
            Circle()
                .trim(from: 0, to: CGFloat(clamped / 100.0))
                .stroke(color, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(String(format: "%.1f%%", clamped))
                    .font(.headline.weight(.heavy))
                    .monospacedDigit()
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func kvLine(_ key: String, _ val: String, _ color: Color) -> some View {
        HStack {
            Text(key)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(val)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
    }

    private func metricBox(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color(.tertiarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func habitChip(_ title: String, _ val: String) -> some View {
        HStack {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer()
            Text(val)
                .font(.caption2.weight(.bold))
                .monospacedDigit()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color(.tertiarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func labeledField(_ title: String, text: Binding<String>, kb: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField(title, text: text)
                .keyboardType(kb)
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(Color(.tertiarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .frame(maxWidth: .infinity)
    }
}
