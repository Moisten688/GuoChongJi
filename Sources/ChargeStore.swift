import Combine
import Foundation
import SwiftUI
import UIKit

@MainActor
final class ChargeStore: ObservableObject {
    @Published var state: PersistedState
    @Published var liveBatteryPercent: Int = 0
    @Published var liveBatteryState: UIDevice.BatteryState = .unknown
    @Published var liveThermalState: ProcessInfo.ThermalState = .nominal
    @Published var liveLowPowerMode: Bool = false
    @Published var liveSystemDeviceName: String = UIDevice.current.name
    @Published var now: Date = Date()
    @Published var selectedTab: Int = 0
    @Published var toastMessage: String? = nil

    private var timerCancellable: AnyCancellable?
    private var notifCancellables: Set<AnyCancellable> = []
    private var toastTask: Task<Void, Never>?

    private var storageURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return dir.appendingPathComponent("guochongji_state_v1.json")
    }

    init() {
        self.state = Self.loadFromDisk()
        UIDevice.current.isBatteryMonitoringEnabled = true
        refreshDeviceSensors()
        setupObservers()
        startTicker()
        reconcileWithCurrentBatteryState()
    }

    private static func loadFromDisk() -> PersistedState {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let url = dir.appendingPathComponent("guochongji_state_v1.json")
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(PersistedState.self, from: data) else {
            return PersistedState()
        }
        return decoded
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(state)
            try data.write(to: storageURL, options: [.atomic])
        } catch {
            // Ignore write errors silently
        }
    }

    private func setupObservers() {
        NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshDeviceSensors()
            }
            .store(in: &notifCancellables)

        NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.handleNativeBatteryStateChange()
            }
            .store(in: &notifCancellables)

        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshDeviceSensors()
            }
            .store(in: &notifCancellables)

        NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshDeviceSensors()
            }
            .store(in: &notifCancellables)
    }

    private func startTicker() {
        timerCancellable = Timer.publish(every: 1.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] dt in
                guard let self else { return }
                if self.state.activeSession != nil {
                    self.now = dt
                }
            }
    }

    func refreshDeviceSensors() {
        let rawLevel = UIDevice.current.batteryLevel
        if rawLevel >= 0 {
            liveBatteryPercent = max(0, min(100, Int(round(rawLevel * 100))))
        }
        liveBatteryState = UIDevice.current.batteryState
        liveThermalState = ProcessInfo.processInfo.thermalState
        liveLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        liveSystemDeviceName = UIDevice.current.name

        if var active = state.activeSession {
            if liveThermalState.rawValue > active.peakThermalRaw {
                active.peakThermalRaw = liveThermalState.rawValue
                state.activeSession = active
                save()
            }
        }
    }

    var isPhysicallyCharging: Bool {
        liveBatteryState == .charging || liveBatteryState == .full
    }

    private func reconcileWithCurrentBatteryState() {
        if isPhysicallyCharging && state.activeSession == nil {
            _ = startCharge(levelOverride: currentValidBatteryLevel(), source: "native")
        }
    }

    private func handleNativeBatteryStateChange() {
        let wasCharging = isPhysicallyCharging
        refreshDeviceSensors()
        let nowCharging = isPhysicallyCharging

        if nowCharging && !wasCharging {
            _ = startCharge(levelOverride: currentValidBatteryLevel(), source: "native")
            showToast("⚡ 已接入充电器（\(liveBatteryPercent)%），自动开始计时")
        } else if !nowCharging && wasCharging && state.activeSession != nil {
            let res = stopCharge(levelOverride: currentValidBatteryLevel())
            if let finished = res.finished {
                showToast("🔋 充电结束：\(ChargeFormatters.formatDurationLong(finished.durationSec))")
            }
        }
    }

    func currentValidBatteryLevel() -> Int? {
        let raw = UIDevice.current.batteryLevel
        guard raw >= 0 else { return nil }
        return max(0, min(100, Int(round(raw * 100))))
    }

    var displayDeviceName: String {
        let sys = liveSystemDeviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        let genericNames: Set<String> = ["", "iphone", "ipad", "ipod touch"]
        if !genericNames.contains(sys.lowercased()) {
            return sys
        }
        if let saved = state.deviceName?.trimmingCharacters(in: .whitespacesAndNewlines), !saved.isEmpty {
            return saved
        }
        let detected = IPhoneModelSpec.detectCurrentModel().name
        if !detected.isEmpty && detected != "自定义机型容量" {
            return detected
        }
        return sys.isEmpty ? "我的 iPhone" : sys
    }

    func setCustomDeviceName(_ raw: String?) {
        let cleaned = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let c = cleaned, !c.isEmpty {
            state.deviceName = c
            save()
            showToast("✅ 已更新显示名称：\(c)")
        } else {
            state.deviceName = nil
            save()
            showToast("已恢复自动识别机型名称")
        }
    }

    // MARK: - URL Scheme 与系统分享文件入口
    func handleIncomingURL(_ url: URL) {
        if url.isFileURL {
            importAnalyticsFileURL(url)
            return
        }

        guard url.scheme?.lowercased() == "guochongji" else { return }
        refreshDeviceSensors()

        let action = (url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))).lowercased()
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)

        if let rawName = comps?.queryItems?.first(where: { $0.name == "name" })?.value {
            let cleanName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanName.isEmpty && state.deviceName != cleanName {
                state.deviceName = cleanName
                save()
            }
        }

        if action == "rename" {
            selectedTab = 0
            showToast("✅ 已同步手机名称：\(displayDeviceName)")
            return
        }

        let levelParam = comps?.queryItems?.first(where: { $0.name == "level" })?.value
        let parsedParamLevel = levelParam.flatMap { Int($0.filter(\.isNumber)) }
        let effectiveLevel = currentValidBatteryLevel() ?? parsedParamLevel

        if action == "connect" || action == "start" {
            let modeParam = comps?.queryItems?.first(where: { $0.name == "mode" })?.value
            let mode = modeParam.flatMap { ChargeMode(rawValue: $0) }
            let (_, already) = startCharge(levelOverride: effectiveLevel, source: "shortcut", mode: mode)
            selectedTab = 0
            if already {
                showToast("⚡ 正在持续充电计时中")
            } else {
                let lvlText = effectiveLevel.map { "（起始 \($0)%）" } ?? ""
                showToast("⚡ 已开始充电\(lvlText)，实时计时中！")
            }
        } else if action == "disconnect" || action == "stop" {
            let (finished, ignored) = stopCharge(levelOverride: effectiveLevel)
            selectedTab = 0
            if let f = finished {
                let wText = f.avgWatts(effectiveCapacity: effectiveCapacityMah, nominalVoltage: state.batteryProfile.nominalVoltage)
                    .map { " · 约\(String(format: "%.1f", $0))W" } ?? ""
                showToast("🔋 充电结束！本次 \(ChargeFormatters.formatDurationLong(f.durationSec))\(wText)")
            } else if ignored {
                showToast("已忽略 5 秒内短插误触")
            } else {
                showToast("已记录拔线状态")
            }
        }
    }

    private func importAnalyticsFileURL(_ url: URL) {
        let granted = url.startAccessingSecurityScopedResource()
        defer {
            if granted { url.stopAccessingSecurityScopedResource() }
            if url.path.contains("/Documents/Inbox/") {
                try? FileManager.default.removeItem(at: url)
            }
        }
        do {
            let data = try Data(contentsOf: url)
            let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            let rep = try AnalyticsParser.parse(text)
            applyHardwareReport(rep)
            selectedTab = 1
            let cyc = rep.cycleCount.map(String.init) ?? "--"
            let h = rep.realHealthPct.map { String(format: "%.1f%%", $0) } ?? "--"
            showToast("✅ 体检成功！循环 \(cyc)次 · 真实健康度 \(h)")
        } catch {
            selectedTab = 1
            showToast("解析失败：请选不带 session 的最新 Analytics 日志")
        }
    }

    // MARK: - 充电会话管理
    @discardableResult
    func startCharge(levelOverride: Int? = nil, source: String = "manual", mode: ChargeMode? = nil, customStart: Date = Date()) -> (ActiveChargeSession, Bool) {
        refreshDeviceSensors()
        let lvl = levelOverride ?? currentValidBatteryLevel()

        if let existing = state.activeSession {
            let elapsed = customStart.timeIntervalSince(existing.startTime)
            if elapsed < 15 {
                return (existing, true)
            }
            if elapsed > 12 * 3600 {
                _ = stopCharge(levelOverride: nil, customEnd: existing.startTime.addingTimeInterval(2 * 3600))
            } else {
                return (existing, true)
            }
        }

        let active = ActiveChargeSession(
            id: UUID().uuidString,
            startTime: customStart,
            startLevel: lvl,
            peakThermalRaw: liveThermalState.rawValue,
            chargeMode: mode ?? state.defaultChargeMode,
            lowPowerMode: liveLowPowerMode,
            source: source
        )
        state.activeSession = active
        now = Date()
        save()
        return (active, false)
    }

    @discardableResult
    func stopCharge(levelOverride: Int? = nil, customEnd: Date = Date()) -> (finished: ChargeSession?, ignoredShort: Bool) {
        refreshDeviceSensors()
        guard let active = state.activeSession else { return (nil, false) }
        let dur = max(1.0, customEnd.timeIntervalSince(active.startTime))
        state.activeSession = nil

        if state.ignoreShortUnder5s && dur < 5.0 {
            save()
            return (nil, true)
        }

        let endLvl = levelOverride ?? currentValidBatteryLevel()
        let session = ChargeSession(
            id: active.id,
            startTime: active.startTime,
            endTime: customEnd,
            durationSec: dur,
            startLevel: active.startLevel,
            endLevel: endLvl,
            peakThermalRaw: active.peakThermalRaw,
            chargeMode: active.chargeMode,
            lowPowerMode: active.lowPowerMode,
            source: active.source
        )
        state.sessions.insert(session, at: 0)
        save()
        return (session, false)
    }

    func setActiveChargeMode(_ mode: ChargeMode) {
        state.defaultChargeMode = mode
        if var active = state.activeSession {
            active.chargeMode = mode
            state.activeSession = active
        }
        save()
    }

    func deleteSession(id: String) {
        state.sessions.removeAll { $0.id == id }
        save()
        showToast("已删除充电记录")
    }

    func clearAllSessions() {
        state.activeSession = nil
        state.sessions.removeAll()
        save()
        showToast("已清空全部历史记录")
    }

    func setIgnoreShort(_ value: Bool) {
        state.ignoreShortUnder5s = value
        save()
    }

    // MARK: - 电池规格与 Apple Analytics 体检报告
    var designCapacityMah: Int {
        if let d = state.batteryProfile.hardwareReport?.designCapacity, d > 500 { return d }
        return max(500, state.batteryProfile.designCapacityMah)
    }

    var effectiveCapacityMah: Int {
        if let n = state.batteryProfile.hardwareReport?.nominalCapacity, n > 500 { return n }
        if state.batteryProfile.currentCapacityMah > 500 { return state.batteryProfile.currentCapacityMah }
        return Int(round(Double(designCapacityMah) * (state.batteryProfile.healthPercent / 100.0)))
    }

    var displayHealthPct: Double {
        state.batteryProfile.hardwareReport?.realHealthPct ?? state.batteryProfile.healthPercent
    }

    func updateProfile(modelId: String, designMah: Int, healthPct: Double, voltage: Double, cycles: Int?) {
        state.batteryProfile.modelId = modelId
        state.batteryProfile.designCapacityMah = max(500, designMah)
        state.batteryProfile.healthPercent = max(40, min(110, healthPct))
        state.batteryProfile.nominalVoltage = max(3.0, min(5.0, voltage))
        state.batteryProfile.cycleCount = cycles
        state.batteryProfile.currentCapacityMah = Int(round(Double(state.batteryProfile.designCapacityMah) * (state.batteryProfile.healthPercent / 100.0)))
        save()
        showToast("✅ 已保存 iPhone 电池规格")
    }

    func applyHardwareReport(_ report: HardwareBatteryReport) {
        state.batteryProfile.hardwareReport = report
        if let d = report.designCapacity, d > 500 { state.batteryProfile.designCapacityMah = d }
        if let n = report.nominalCapacity, n > 500 { state.batteryProfile.currentCapacityMah = n }
        if let h = report.realHealthPct { state.batteryProfile.healthPercent = h }
        if let c = report.cycleCount { state.batteryProfile.cycleCount = c }

        let snap = HardwareSnapshot(
            reportDate: report.reportDate,
            cycleCount: report.cycleCount,
            nominalCapacity: report.nominalCapacity,
            realHealthPct: report.realHealthPct,
            maxTempC: report.maxTempC,
            maxVoltageV: report.maxVoltageV
        )
        if let idx = state.batteryProfile.hardwareHistory.firstIndex(where: { $0.reportDate == snap.reportDate }) {
            state.batteryProfile.hardwareHistory[idx] = snap
        } else {
            state.batteryProfile.hardwareHistory.insert(snap, at: 0)
        }
        if state.batteryProfile.hardwareHistory.count > 24 {
            state.batteryProfile.hardwareHistory = Array(state.batteryProfile.hardwareHistory.prefix(24))
        }
        save()
    }

    // MARK: - 统计计算
    func allSessionsIncludingActive() -> [ChargeSession] {
        var list = state.sessions
        if let a = state.activeSession {
            let liveEnd = currentValidBatteryLevel()
            let pseudo = ChargeSession(
                id: a.id,
                startTime: a.startTime,
                endTime: now,
                durationSec: max(0, now.timeIntervalSince(a.startTime)),
                startLevel: a.startLevel,
                endLevel: liveEnd,
                peakThermalRaw: a.peakThermalRaw,
                chargeMode: a.chargeMode,
                lowPowerMode: a.lowPowerMode,
                source: a.source
            )
            list.insert(pseudo, at: 0)
        }
        return list.sorted { $0.startTime > $1.startTime }
    }

    func summarySince(_ since: Date?) -> ChargeSummary {
        let cap = effectiveCapacityMah
        let v = state.batteryProfile.nominalVoltage
        let all = allSessionsIncludingActive().filter { s in
            guard let since else { return true }
            return s.startTime >= since
        }

        var sum = ChargeSummary()
        sum.count = all.count
        var wattSum = 0.0
        var wattCnt = 0

        for s in all {
            sum.totalDurationSec += s.durationSec
            if s.durationSec > sum.maxDurationSec { sum.maxDurationSec = s.durationSec }
            if let g = s.gainPercent { sum.totalGainPct += g }
            if let mah = s.chargedMah(effectiveCapacity: cap) { sum.totalMah += mah }
            if let wh = s.chargedWh(effectiveCapacity: cap, nominalVoltage: v) { sum.totalWh += wh }
            if let w = s.avgWatts(effectiveCapacity: cap, nominalVoltage: v) {
                wattSum += w
                wattCnt += 1
            }
        }
        sum.totalWh = round(sum.totalWh * 100.0) / 100.0
        sum.avgDurationSec = sum.count > 0 ? (sum.totalDurationSec / Double(sum.count)) : 0
        sum.equivCycles = round((Double(sum.totalGainPct) / 100.0) * 100.0) / 100.0
        sum.avgWatts = wattCnt > 0 ? round((wattSum / Double(wattCnt)) * 10.0) / 10.0 : nil
        return sum
    }

    var todaySummary: ChargeSummary {
        summarySince(Calendar.current.startOfDay(for: Date()))
    }

    var weekSummary: ChargeSummary {
        var cal = Calendar.current
        cal.firstWeekday = 2
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        let mon = cal.date(from: comps)
        return summarySince(mon)
    }

    var monthSummary: ChargeSummary {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: Date())
        let first = cal.date(from: comps)
        return summarySince(first)
    }

    var allTimeSummary: ChargeSummary {
        summarySince(nil)
    }

    func dailyStats(days: Int) -> [DailyChargeStat] {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        guard let start = cal.date(byAdding: .day, value: -(days - 1), to: todayStart) else { return [] }

        var dict: [String: (count: Int, sec: TimeInterval)] = [:]
        for s in allSessionsIncludingActive() where s.startTime >= start {
            let k = ChargeFormatters.dayKeyFormatter.string(from: s.startTime)
            let cur = dict[k] ?? (0, 0)
            dict[k] = (cur.count + 1, cur.sec + s.durationSec)
        }

        let shortFmt = DateFormatter()
        shortFmt.dateFormat = days <= 7 ? "M/d" : "d"
        let fullFmt = DateFormatter()
        fullFmt.dateFormat = "M月d日"

        var out: [DailyChargeStat] = []
        for offset in 0..<days {
            guard let d = cal.date(byAdding: .day, value: offset, to: start) else { continue }
            let key = ChargeFormatters.dayKeyFormatter.string(from: d)
            let val = dict[key] ?? (0, 0)
            out.append(DailyChargeStat(
                dateKey: key,
                shortLabel: shortFmt.string(from: d),
                fullLabel: fullFmt.string(from: d),
                count: val.count,
                durationMin: round((val.sec / 60.0) * 10.0) / 10.0,
                durationSec: val.sec
            ))
        }
        return out
    }

    func insights() -> BatteryInsights {
        let cap = effectiveCapacityMah
        let v = state.batteryProfile.nominalVoltage
        let all = allSessionsIncludingActive()
        let completed = state.sessions

        var hourCounts = Array(repeating: 0, count: 24)
        var lowStart = 0
        var fullEnd = 0
        var healthyCnt = 0
        var withLevels = 0
        var overLong = 0
        var speedSum = 0.0
        var speedCnt = 0
        var wattSum = 0.0
        var wattCnt = 0
        var totalMah = 0
        var totalWh = 0.0
        var totalGain = 0

        let cal = Calendar.current
        for s in all {
            let h = cal.component(.hour, from: s.startTime)
            if h >= 0 && h < 24 { hourCounts[h] += 1 }
            if s.isLowStart { lowStart += 1 }
            if s.isFullEnd { fullEnd += 1 }
            if s.startLevel != nil && s.endLevel != nil {
                withLevels += 1
                if s.isHealthyRange { healthyCnt += 1 }
            }
            if s.isOverLong { overLong += 1 }
            if let sp = s.speedPctPerMin { speedSum += sp; speedCnt += 1 }
            if let w = s.avgWatts(effectiveCapacity: cap, nominalVoltage: v) { wattSum += w; wattCnt += 1 }
            if let m = s.chargedMah(effectiveCapacity: cap) { totalMah += m }
            if let wh = s.chargedWh(effectiveCapacity: cap, nominalVoltage: v) { totalWh += wh }
            if let g = s.gainPercent { totalGain += g }
        }

        var avgInterval: Double? = nil
        if completed.count >= 2 {
            var gapSum = 0.0
            for i in 0..<(completed.count - 1) {
                gapSum += max(0, completed[i].startTime.timeIntervalSince(completed[i + 1].startTime))
            }
            avgInterval = round((gapSum / Double(completed.count - 1) / 3600.0) * 10.0) / 10.0
        }

        var score = 94
        if !all.isEmpty {
            let lowR = Double(lowStart) / Double(all.count)
            let longR = Double(overLong) / Double(all.count)
            let fullR = withLevels > 0 ? Double(fullEnd) / Double(withLevels) : 0
            score = Int(round(max(55, min(100, 96 - lowR * 22 - longR * 18 - max(0, fullR - 0.5) * 14))))
        }

        let avgSp = speedCnt > 0 ? round((speedSum / Double(speedCnt)) * 100.0) / 100.0 : 1.15
        let avgW = wattCnt > 0 ? round((wattSum / Double(wattCnt)) * 10.0) / 10.0 : nil
        totalWh = round(totalWh * 100.0) / 100.0
        let totalKwh = round((totalWh / 1000.0) * 1000.0) / 1000.0
        let cost = round((totalKwh * state.batteryProfile.electricityPrice) * 100.0) / 100.0

        var peakH: Int? = nil
        var peakVal = 0
        for (idx, cnt) in hourCounts.enumerated() where cnt > peakVal {
            peakVal = cnt
            peakH = idx
        }

        var tips: [String] = []
        if lowStart > 0 {
            tips.append("有 \(lowStart) 次低于 20% 才开始充电，建议在 20%~30% 及时补电，可减缓锂电池老化。")
        }
        if overLong > 0 {
            tips.append("有 \(overLong) 次单次充电超过 3 小时，建议保持开启 iOS「优化电池充电」。")
        }
        if let maxT = state.batteryProfile.hardwareReport?.maxTempC, maxT >= 42 {
            tips.append("系统日志检测到历史最高电池温度达 \(String(format: "%.1f", maxT))°C，快充时尽量避免重度游戏。")
        }
        if tips.isEmpty {
            tips.append("当前充电习惯很健康！保持 20%–85% 浅充浅放最有利于延长 iPhone 电池寿命。")
        }

        let buckets = (0..<24).map { HourBucket(hour: $0, count: hourCounts[$0]) }
        return BatteryInsights(
            score: score,
            hours: buckets,
            peakHour: peakH,
            lowStartCount: lowStart,
            fullEndCount: fullEnd,
            overLongCount: overLong,
            healthyRatio: withLevels > 0 ? Int(round(Double(healthyCnt) / Double(withLevels) * 100.0)) : nil,
            avgIntervalHours: avgInterval,
            avgSpeedPctPerMin: avgSp,
            avgWatts: avgW,
            totalMah: totalMah,
            totalWh: totalWh,
            totalKwh: totalKwh,
            estCostYuan: cost,
            equivCycles: round((Double(totalGain) / 100.0) * 100.0) / 100.0,
            tips: tips
        )
    }

    func liveEstimate() -> LiveEstimate? {
        guard let active = state.activeSession else { return nil }
        let elapsed = max(0, now.timeIntervalSince(active.startTime))
        let cap = effectiveCapacityMah
        let v = state.batteryProfile.nominalVoltage
        let speed = insights().avgSpeedPctPerMin

        let currentPct = currentValidBatteryLevel() ?? active.startLevel
        let gainedPct: Int? = {
            if let s = active.startLevel, let c = currentPct, c >= s { return c - s }
            return nil
        }()

        let mahAdded = gainedPct.map { Int(round(Double($0) / 100.0 * Double(cap))) }
        let whAdded = mahAdded.map { round((Double($0) / 1000.0 * v) * 100.0) / 100.0 }

        var eta80: String? = nil
        var eta100: String? = nil
        if let cur = currentPct, cur < 100 {
            if cur < 80 {
                let min80 = Double(80 - cur) / speed
                let min100 = min80 + (20.0 / (speed * 0.45))
                eta80 = ChargeFormatters.hhmmFormatter.string(from: now.addingTimeInterval(min80 * 60))
                eta100 = ChargeFormatters.hhmmFormatter.string(from: now.addingTimeInterval(min100 * 60))
            } else {
                let min100 = Double(100 - cur) / (speed * 0.45)
                eta100 = ChargeFormatters.hhmmFormatter.string(from: now.addingTimeInterval(min100 * 60))
            }
        }

        return LiveEstimate(
            elapsedSec: elapsed,
            estMahAdded: mahAdded,
            estWhAdded: whAdded,
            eta80Text: eta80,
            eta100Text: eta100
        )
    }

    // MARK: - CSV & JSON 导出与恢复
    func makeCSVExportURL() -> URL? {
        let cap = effectiveCapacityMah
        let v = state.batteryProfile.nominalVoltage
        var lines: [String] = ["\u{FEFF}开始时间,结束时间,充电方式,充电时长(分钟),起始电量(%),结束电量(%),充入电量(%),充入容量(mAh),充入能量(Wh),平均功率(W),充电速度(%/分),等效循环"]
        for s in allSessionsIncludingActive() {
            let startStr = ChargeFormatters.fullTimestampFormatter.string(from: s.startTime)
            let isAct = state.activeSession?.id == s.id
            let endStr = isAct ? "充电中" : ChargeFormatters.fullTimestampFormatter.string(from: s.endTime)
            let mins = String(format: "%.1f", s.durationSec / 60.0)
            let mah = s.chargedMah(effectiveCapacity: cap).map(String.init) ?? ""
            let wh = s.chargedWh(effectiveCapacity: cap, nominalVoltage: v).map { String(format: "%.2f", $0) } ?? ""
            let w = s.avgWatts(effectiveCapacity: cap, nominalVoltage: v).map { String(format: "%.1f", $0) } ?? ""
            let sp = s.speedPctPerMin.map { String(format: "%.2f", $0) } ?? ""
            let cyc = s.equivCycle > 0 ? String(format: "%.2f", s.equivCycle) : ""
            lines.append("\(startStr),\(endStr),\(s.chargeMode.label),\(mins),\(s.startLevel.map(String.init) ?? ""),\(s.endLevel.map(String.init) ?? ""),\(s.gainPercent.map(String.init) ?? ""),\(mah),\(wh),\(w),\(sp),\(cyc)")
        }
        let csv = lines.joined(separator: "\r\n")
        let prefix = safeFileNamePrefix()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(prefix)_充电记录_\(ChargeFormatters.dayKeyFormatter.string(from: Date())).csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func makeJSONBackupURL() -> URL? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        guard let data = try? enc.encode(state) else { return nil }
        let prefix = safeFileNamePrefix()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(prefix)_备份_\(ChargeFormatters.dayKeyFormatter.string(from: Date())).json")
        try? data.write(to: url)
        return url
    }

    private func safeFileNamePrefix() -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?*\"<>|\n\r")
        let cleaned = displayDeviceName.components(separatedBy: invalid).joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "iPhone" : cleaned
    }

    func importJSONBackup(from data: Data) throws -> Int {
        let decoded = try JSONDecoder().decode(PersistedState.self, from: data)
        state = decoded
        save()
        return decoded.sessions.count
    }

    func showToast(_ msg: String) {
        toastTask?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = msg
        }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                toastMessage = nil
            }
        }
    }
}
