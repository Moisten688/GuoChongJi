import BackgroundTasks
import Combine
import Foundation
import SwiftUI
import UIKit

@MainActor
final class ChargeStore: ObservableObject {
    static let bgRefreshIdentifier = "com.guochongji.app.batterySample"
    static let autoResumeGapSec: TimeInterval = 90
    private static var didRegisterBGTask = false
    private static weak var sharedInstance: ChargeStore?

    @Published var state: PersistedState
    @Published var liveBatteryPercent: Int = 0
    @Published var liveBatteryState: UIDevice.BatteryState = .unknown
    @Published var liveThermalState: ProcessInfo.ThermalState = .nominal
    @Published var liveLowPowerMode: Bool = false
    @Published var liveSystemDeviceName: String = UIDevice.current.name
    @Published var now: Date = Date()
    @Published var selectedTab: Int = 0
    @Published var toastMessage: String? = nil
    @Published var showFullScreen3D: Bool = false
    @Published var showThemePicker: Bool = false
    @Published var wallpaperOriginals: [String: UIImage] = [:]
    @Published var wallpaperMonochromes: [String: UIImage] = [:]

    private var timerCancellable: AnyCancellable?
    private var notifCancellables: Set<AnyCancellable> = []
    private var toastTask: Task<Void, Never>?
    private var pendingDisconnectTask: Task<Void, Never>?
    private var pendingDisconnectAt: Date?
    private var pendingDisconnectLevel: Int?
    private var lastManualStopAt: Date?
    private var tickCounter: Int = 0
    private var chargingStepBaseLevel: Int = 0
    private var chargingStepStartDate: Date = Date()
    private var observedSecPerPercent: Double? = nil
    private var cachedAvgSpeedPctPerMin: Double = 1.15
    private var lastRawDevicePercent: Int? = nil
    private var exactLevelOverride: Int? = nil
    private var exactLevelOverrideAt: Date? = nil

    private var storageURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return dir.appendingPathComponent("guochongji_state_v1.json")
    }

    init() {
        self.state = Self.loadFromDisk()
        Self.sharedInstance = self
        UIDevice.current.isBatteryMonitoringEnabled = true
        refreshDeviceSensors()
        chargingStepBaseLevel = liveBatteryPercent
        chargingStepStartDate = Date()
        cachedAvgSpeedPctPerMin = insights().avgSpeedPctPerMin
        loadSavedWallpapers()
        setupObservers()
        startTicker()
        reconcileWithCurrentBatteryState()
        registerBackgroundSamplingIfNeeded()
        scheduleNextBackgroundRefresh()
    }

    private func registerBackgroundSamplingIfNeeded() {
        guard !Self.didRegisterBGTask else { return }
        Self.didRegisterBGTask = true
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.bgRefreshIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            refreshTask.expirationHandler = {
                refreshTask.setTaskCompleted(success: false)
            }
            Task { @MainActor in
                ChargeStore.sharedInstance?.performBackgroundSample()
                ChargeStore.sharedInstance?.scheduleNextBackgroundRefresh()
                refreshTask.setTaskCompleted(success: true)
            }
        }
    }

    func scheduleNextBackgroundRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: Self.bgRefreshIdentifier)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    private func performBackgroundSample() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        refreshDeviceSensors(sampleSource: "bg")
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
                self?.refreshDeviceSensors(sampleSource: "battery")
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
                self.tickCounter += 1
                if self.state.activeSession != nil {
                    self.now = dt
                    if self.tickCounter % 30 == 0, var active = self.state.activeSession {
                        active.lastHeartbeatAt = dt
                        active.lastKnownLevel = self.currentValidBatteryLevel() ?? self.liveBatteryPercent
                        self.state.activeSession = active
                        self.save()
                    }
                } else if self.state.activeDischarge != nil && self.tickCounter % 10 == 0 {
                    self.now = dt
                }
            }
    }

    private func rawDeviceBatteryLevel() -> Int? {
        let raw = UIDevice.current.batteryLevel
        guard raw >= 0 else { return nil }
        return max(0, min(100, Int(round(raw * 100))))
    }

    private func applyExactLevelHint(_ exactLevel: Int) {
        let clamped = max(0, min(100, exactLevel))
        exactLevelOverride = clamped
        exactLevelOverrideAt = Date()
        lastRawDevicePercent = rawDeviceBatteryLevel()
        liveBatteryPercent = clamped
        chargingStepBaseLevel = clamped
        chargingStepStartDate = Date()
    }

    func refreshDeviceSensors(sampleSource: String? = nil) {
        let nowDate = Date()
        if let rawPercent = rawDeviceBatteryLevel() {
            let effectivePercent: Int
            if let exact = exactLevelOverride,
               let exactAt = exactLevelOverrideAt,
               nowDate.timeIntervalSince(exactAt) < 900,
               (lastRawDevicePercent == nil || rawPercent == lastRawDevicePercent) {
                if lastRawDevicePercent == nil {
                    lastRawDevicePercent = rawPercent
                }
                effectivePercent = exact
            } else {
                exactLevelOverride = nil
                exactLevelOverrideAt = nil
                lastRawDevicePercent = rawPercent
                effectivePercent = rawPercent
            }

            if state.activeSession != nil && effectivePercent != chargingStepBaseLevel {
                if effectivePercent > chargingStepBaseLevel {
                    let dt = nowDate.timeIntervalSince(chargingStepStartDate)
                    let diff = effectivePercent - chargingStepBaseLevel
                    if dt >= 8 && dt <= 900 && diff > 0 {
                        let measured = dt / Double(diff)
                        observedSecPerPercent = observedSecPerPercent.map { $0 * 0.35 + measured * 0.65 } ?? measured
                    }
                }
                chargingStepBaseLevel = effectivePercent
                chargingStepStartDate = nowDate
            }
            liveBatteryPercent = effectivePercent
        }
        liveBatteryState = UIDevice.current.batteryState
        liveThermalState = ProcessInfo.processInfo.thermalState
        liveLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        liveSystemDeviceName = UIDevice.current.name

        var dirty = false
        if var active = state.activeSession {
            if active.startLevel == nil, let validLvl = currentValidBatteryLevel() {
                active.startLevel = validLvl
                dirty = true
            }
            if liveThermalState.rawValue > active.peakThermalRaw {
                active.peakThermalRaw = liveThermalState.rawValue
                dirty = true
            }
            let validNow = currentValidBatteryLevel() ?? liveBatteryPercent
            if active.lastKnownLevel != validNow || active.lastHeartbeatAt == nil {
                active.lastKnownLevel = validNow
                active.lastHeartbeatAt = nowDate
                dirty = true
            }
            if dirty {
                state.activeSession = active
            }
        }
        if var dis = state.activeDischarge {
            var disDirty = false
            if liveThermalState.rawValue > dis.peakThermalRaw {
                dis.peakThermalRaw = liveThermalState.rawValue
                disDirty = true
            }
            if liveLowPowerMode && !dis.lowPowerUsed {
                dis.lowPowerUsed = true
                disDirty = true
            }
            if disDirty {
                state.activeDischarge = dis
                dirty = true
            }
        }
        if dirty {
            save()
        }
        if let src = sampleSource {
            recordBatterySample(source: src)
        }
    }

    var isPhysicallyCharging: Bool {
        liveBatteryState == .charging || liveBatteryState == .full
    }

    var isAntiFlickerEnabled: Bool {
        state.antiFlickerMergeEnabled ?? true
    }

    func setAntiFlickerMerge(_ value: Bool) {
        state.antiFlickerMergeEnabled = value
        save()
    }

    var isAutoFullScreen3DEnabled: Bool {
        state.autoFullScreen3DOnCharge ?? false
    }

    func setAutoFullScreen3D(_ value: Bool) {
        state.autoFullScreen3DOnCharge = value
        save()
    }

    // MARK: - EVA 黑白漫画扉页主题管理（严格使用内置 9 张贞本义行 STAGE 漫画扉页）
    var theme: ThemeSettings {
        state.themeSettings ?? ThemeSettings()
    }

    var isLightMangaPaper: Bool {
        theme.preset.isEvaStyle && (theme.lightPaperMode ?? true)
    }

    /// 自动解析当前 3D 水晶电池应使用的液态色系（支持随角色自动切换：绫波丽冰蓝 / 明日香炽红 / 美里墨银 / 离电墨银）
    var resolvedLiquidStyle: BatteryLiquidColorStyle {
        let chosen = theme.batteryLiquidStyle ?? .autoByCharacter
        if chosen != .autoByCharacter {
            return chosen
        }
        guard state.activeSession != nil else {
            return .mercury
        }
        switch currentMangaStage()?.group {
        case "rei":    return .iceBlue
        case "asuka":  return .rubyRed
        case "misato": return .mercury
        default:       return .emerald
        }
    }

    var activeAccentColor: Color {
        switch resolvedLiquidStyle {
        case .iceBlue:         return Color(red: 0.08, green: 0.58, blue: 0.85)
        case .rubyRed:         return Color(red: 0.85, green: 0.15, blue: 0.22)
        case .emerald:         return Color(red: 0.08, green: 0.66, blue: 0.42)
        case .mercury:         return Color(red: 0.22, green: 0.25, blue: 0.30)
        case .autoByCharacter: return Color(red: 0.08, green: 0.58, blue: 0.85)
        }
    }

    func subTabWatermarkAsset(for tab: Int) -> String {
        switch tab {
        case 1: return "EvaStage24" // 掉电分析：柔和偏白明日香与真嗣
        case 2: return "EvaStage22" // 电池体检：纯白底明日香
        case 3: return "EvaStage13" // 统计日历：纯白底绫波丽
        case 4: return "EvaStage50" // 设置：纯白底葛城美里
        default: return currentMangaStage()?.id ?? "EvaStage63"
        }
    }

    func updateTheme(_ mutate: (inout ThemeSettings) -> Void) {
        var current = state.themeSettings ?? ThemeSettings()
        mutate(&current)
        state.themeSettings = current
        save()
    }

    private func loadSavedWallpapers() {
        // 从旧版升级到 v2.0 时，一次性迁移至纯白底人物 + 自动角色水晶电池配色
        if var existing = state.themeSettings, existing.batteryLiquidStyle == nil {
            existing.lightPaperMode = true
            existing.layout = .single
            existing.showHalftoneAndLines = false
            existing.backdropOpacity = 0.96
            existing.photoFilenames = []
            existing.activeSingleIndex = 0
            existing.pinnedStageId = nil
            existing.batteryLiquidStyle = .autoByCharacter
            state.themeSettings = existing
            save()
        }
    }

    func activeStages() -> [EvaMangaStage] {
        EvaMangaStage.stages(for: theme.preset)
    }

    func currentMangaStage() -> EvaMangaStage? {
        let pool = activeStages()
        guard !pool.isEmpty else { return nil }
        if let pinned = theme.pinnedStageId,
           let matched = EvaMangaStage.all.first(where: { $0.id == pinned }) {
            return matched
        }
        let idx = abs(theme.activeSingleIndex) % pool.count
        return pool[idx]
    }

    func currentMangaStagePosition() -> (index: Int, total: Int) {
        let pool = activeStages()
        guard !pool.isEmpty else { return (0, 0) }
        if let pinned = theme.pinnedStageId,
           let i = pool.firstIndex(where: { $0.id == pinned }) {
            return (i + 1, pool.count)
        }
        return ((abs(theme.activeSingleIndex) % pool.count) + 1, pool.count)
    }

    func activeBackdropImages() -> [UIImage] {
        let pool = activeStages()
        guard !pool.isEmpty else { return [] }

        var ordered: [EvaMangaStage] = []
        if let current = currentMangaStage() {
            ordered.append(current)
            if let curPos = pool.firstIndex(where: { $0.id == current.id }) {
                for offset in 1..<pool.count {
                    ordered.append(pool[(curPos + offset) % pool.count])
                }
            } else {
                ordered.append(contentsOf: pool)
            }
        } else {
            ordered = pool
        }
        return ordered.compactMap { UIImage(named: $0.id) }
    }

    func advanceWallpaperRotation() {
        let pool = activeStages()
        guard pool.count > 1, theme.pinnedStageId == nil else { return }
        updateTheme { t in
            t.activeSingleIndex = (t.activeSingleIndex + 1) % pool.count
        }
    }

    func stepMangaStage(by delta: Int) {
        let pool = activeStages()
        guard !pool.isEmpty else { return }
        let currentIdx: Int = {
            if let pinned = theme.pinnedStageId,
               let idx = pool.firstIndex(where: { $0.id == pinned }) {
                return idx
            }
            return abs(theme.activeSingleIndex) % pool.count
        }()
        let nextIdx = ((currentIdx + delta) % pool.count + pool.count) % pool.count
        let wasPinned = theme.pinnedStageId != nil
        updateTheme { t in
            t.activeSingleIndex = nextIdx
            t.pinnedStageId = wasPinned ? pool[nextIdx].id : nil
        }
    }

    func selectMangaStage(_ stage: EvaMangaStage) {
        updateTheme { t in
            if !t.preset.isEvaStyle {
                t.preset = .evaManga
            }
            let pool = EvaMangaStage.stages(for: t.preset)
            if let idx = pool.firstIndex(where: { $0.id == stage.id }) {
                t.activeSingleIndex = idx
            } else {
                t.preset = .evaManga
                t.activeSingleIndex = EvaMangaStage.all.firstIndex(where: { $0.id == stage.id }) ?? 0
            }
            t.pinnedStageId = stage.id
        }
    }

    func enableAutoRotateStages() {
        updateTheme { t in
            t.pinnedStageId = nil
        }
        showToast("🔀 已开启充电自动轮换全部漫画扉页")
    }

    func addThemeWallpapers(_ images: [UIImage]) {}
    func removeThemeWallpaper(filename: String) {}
    func clearThemeWallpapers() {}

    private func cancelPendingDisconnect() {
        pendingDisconnectTask?.cancel()
        pendingDisconnectTask = nil
        pendingDisconnectAt = nil
        pendingDisconnectLevel = nil
    }

    private func scheduleDisconnectConfirmation(delaySec: Double, levelOverride: Int?) {
        pendingDisconnectTask?.cancel()
        if pendingDisconnectAt == nil {
            pendingDisconnectAt = Date()
        }
        if let lvl = levelOverride {
            pendingDisconnectLevel = lvl
        }
        let waitNs = UInt64(max(0.2, delaySec) * 1_000_000_000)
        pendingDisconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: waitNs)
            guard !Task.isCancelled else { return }
            self?.finalizePendingDisconnectIfStillUnplugged(forceOnBackground: false)
        }
    }

    private func finalizePendingDisconnectIfStillUnplugged(forceOnBackground: Bool) {
        refreshDeviceSensors()
        // 只要物理状态恢复充电/充满，立刻取消断连，保持同一次充电不断开
        if isPhysicallyCharging {
            cancelPendingDisconnect()
            return
        }
        // iOS 偶尔在切后台/唤醒瞬间返回 .unknown，绝不能误判为拔线
        if liveBatteryState == .unknown && !forceOnBackground {
            cancelPendingDisconnect()
            return
        }
        let endAt = pendingDisconnectAt ?? Date()
        let lvl = pendingDisconnectLevel ?? currentValidBatteryLevel()
        cancelPendingDisconnect()

        guard state.activeSession != nil else { return }
        let res = stopCharge(levelOverride: lvl, customEnd: endAt, isManualStop: false)
        if !forceOnBackground {
            if let f = res.finished {
                let wText = f.avgWatts(effectiveCapacity: effectiveCapacityMah, nominalVoltage: state.batteryProfile.nominalVoltage)
                    .map { " · 约\(String(format: "%.1f", $0))W" } ?? ""
                showToast("🔋 充电结束！本次 \(ChargeFormatters.formatDurationLong(f.durationSec))\(wText)")
            } else if res.ignoredShort {
                showToast("已忽略 5 秒内短插误触")
            }
        }
    }

    func handleAppBecameActive() {
        refreshDeviceSensors(sampleSource: "open")
        if isPhysicallyCharging {
            cancelPendingDisconnect()
            if state.activeSession == nil {
                _ = startCharge(levelOverride: currentValidBatteryLevel(), source: "native")
            } else if let active = state.activeSession,
                      let cur = currentValidBatteryLevel(),
                      let st = active.startLevel,
                      cur < st - 5 {
                // 上次充电记录已过期（后台期间已拔线并明显掉电，现重新插电），自动结算旧段并开启新段
                _ = startCharge(levelOverride: cur, source: "native")
            }
        } else if liveBatteryState == .unplugged {
            if let active = state.activeSession, active.source != "manual" {
                let hb = active.lastHeartbeatAt ?? active.startTime
                if Date().timeIntervalSince(hb) > 20 {
                    // 后台期间已经拔线，直接用最后一次有效心跳结算，防止残留脏起始电量
                    let inferredEnd = min(Date(), max(active.startTime.addingTimeInterval(5), hb))
                    _ = stopCharge(levelOverride: active.lastKnownLevel ?? currentValidBatteryLevel(), customEnd: inferredEnd, isManualStop: false)
                } else {
                    scheduleDisconnectConfirmation(delaySec: isAntiFlickerEnabled ? 4.0 : 0.5, levelOverride: currentValidBatteryLevel())
                }
            } else if state.activeSession == nil && state.activeDischarge == nil, let lvl = currentValidBatteryLevel() {
                startDischarge(level: lvl)
            }
        }
    }

    func handleAppEnteredBackground() {
        if var active = state.activeSession {
            active.lastHeartbeatAt = Date()
            active.lastKnownLevel = currentValidBatteryLevel() ?? liveBatteryPercent
            state.activeSession = active
            save()
        }
        if pendingDisconnectAt != nil {
            finalizePendingDisconnectIfStillUnplugged(forceOnBackground: true)
        }
        scheduleNextBackgroundRefresh()
    }

    private func reconcileWithCurrentBatteryState() {
        if isPhysicallyCharging {
            if state.activeSession == nil {
                _ = startCharge(levelOverride: currentValidBatteryLevel(), source: "native")
            } else if let active = state.activeSession,
                      let cur = currentValidBatteryLevel(),
                      let st = active.startLevel,
                      cur < st - 5 {
                _ = startCharge(levelOverride: cur, source: "native")
            }
        } else if liveBatteryState == .unplugged {
            if let active = state.activeSession, active.source != "manual" {
                let hb = active.lastHeartbeatAt ?? active.startTime
                let inferredEnd = min(Date(), max(active.startTime.addingTimeInterval(5), hb))
                _ = stopCharge(levelOverride: active.lastKnownLevel ?? currentValidBatteryLevel(), customEnd: inferredEnd, isManualStop: false)
            }
            if state.activeSession == nil && state.activeDischarge == nil, let lvl = currentValidBatteryLevel() {
                startDischarge(level: lvl)
            }
        }
        recordBatterySample(source: "open")
    }

    private func handleNativeBatteryStateChange() {
        let rawState = UIDevice.current.batteryState
        // 关键修复：系统偶发返回 .unknown 时绝不能误当成拔线断充
        if rawState == .unknown {
            refreshDeviceSensors()
            return
        }

        let wasCharging = isPhysicallyCharging
        refreshDeviceSensors()
        let nowCharging = isPhysicallyCharging

        if nowCharging {
            let hadPending = (pendingDisconnectTask != nil)
            cancelPendingDisconnect()
            if state.activeSession == nil {
                let (_, resumed) = startCharge(levelOverride: currentValidBatteryLevel(), source: "native")
                if resumed {
                    showToast("检测到充电器短暂波动，已自动续接本次充电")
                } else {
                    showToast("已接入充电器（\(liveBatteryPercent)%），自动开始计时")
                }
            } else if hadPending {
                showToast("充电连接已稳定，继续计时")
            }
        } else if liveBatteryState == .unplugged && state.activeSession != nil && (wasCharging || pendingDisconnectTask == nil) {
            // 关键修复：6 秒断充防抖，过滤多口快充头 PD 重协商 / 无线充瞬断 / 线材轻晃
            let delay = isAntiFlickerEnabled ? 6.0 : 0.5
            scheduleDisconnectConfirmation(delaySec: delay, levelOverride: currentValidBatteryLevel())
        }
    }

    /// O(1) 实时平滑两位小数电量计算：整数位 100% 锁定 iOS 真实电量，小数位按当前实测充电速率平滑递增，每次真跳格自动校准
    func smoothChargingPercent(at date: Date) -> Double {
        let base = liveBatteryPercent
        guard state.activeSession != nil else { return Double(base) }
        if base >= 100 { return 100.0 }

        let fallbackSec = 60.0 / max(0.35, min(2.5, cachedAvgSpeedPctPerMin))
        let baseExpected: Double
        if let obs = observedSecPerPercent {
            baseExpected = obs
        } else {
            baseExpected = base >= 80 ? fallbackSec * 2.1 : fallbackSec
        }
        let expected = max(14.0, min(240.0, baseExpected))
        let elapsed = max(0.0, date.timeIntervalSince(chargingStepStartDate))
        let linearCutoff = expected * 0.85
        let frac: Double
        if elapsed <= linearCutoff {
            frac = elapsed / expected
        } else {
            let extra = elapsed - linearCutoff
            frac = 0.85 + 0.14 * (1.0 - exp(-extra / max(10.0, expected * 0.45)))
        }
        return Double(base) + min(0.99, max(0.0, frac))
    }

    func currentValidBatteryLevel() -> Int? {
        let raw = rawDeviceBatteryLevel()
        if let exact = exactLevelOverride,
           let exactAt = exactLevelOverrideAt,
           Date().timeIntervalSince(exactAt) < 900,
           (raw == nil || lastRawDevicePercent == nil || raw == lastRawDevicePercent) {
            return exact
        }
        return raw
    }

    func calibrateActiveStartLevel(_ newLevel: Int) {
        let clamped = max(0, min(100, newLevel))
        guard var active = state.activeSession else { return }
        active.startLevel = clamped
        state.activeSession = active
        if Date().timeIntervalSince(active.startTime) < 240 {
            applyExactLevelHint(clamped)
            active.lastKnownLevel = clamped
            state.activeSession = active
        }
        save()
        showToast("✅ 已将本次起始电量校准为 \(clamped)%")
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
            importSharedFileURL(url)
            return
        }

        guard url.scheme?.lowercased() == "guochongji" else { return }
        refreshDeviceSensors(sampleSource: "shortcut")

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

        if action == "sample" || action == "ping" {
            recordBatterySample(source: "shortcut", force: true)
            selectedTab = 1
            showToast("📍 已记录电量曲线采样点：\(liveBatteryPercent)%")
            return
        }

        let levelParam = comps?.queryItems?.first(where: { $0.name == "level" })?.value
        let parsedParamLevel: Int? = levelParam
            .flatMap { Int($0.filter(\.isNumber)) }
            .flatMap { (0...100).contains($0) ? $0 : nil }
        let isTestSource = comps?.queryItems?.first(where: { $0.name == "test" })?.value == "1"
        if let exact = parsedParamLevel, !isTestSource {
            applyExactLevelHint(exact)
        }
        // 关键修复：快捷指令传入的电池电量是精准到 1% 的真值，必须优先于 iOS App 5% 取整的 UIDevice 接口！
        let effectiveLevel = parsedParamLevel ?? currentValidBatteryLevel()

        if action == "connect" || action == "start" {
            cancelPendingDisconnect()
            let modeParam = comps?.queryItems?.first(where: { $0.name == "mode" })?.value
            let mode = modeParam.flatMap { ChargeMode(rawValue: $0) }
            let src = isTestSource ? "test" : "shortcut"
            let (_, resumedOrAlready) = startCharge(
                levelOverride: effectiveLevel,
                source: src,
                mode: mode,
                isExactLevel: parsedParamLevel != nil
            )
            selectedTab = 0
            if resumedOrAlready {
                let lvlText = state.activeSession?.startLevel.map { "（起始 \($0)%）" } ?? ""
                showToast("已自动续接本次充电\(lvlText)，持续计时中")
            } else {
                let lvlText = effectiveLevel.map { "（起始 \($0)%）" } ?? ""
                showToast("已开始充电\(lvlText)，实时计时中")
            }
        } else if action == "disconnect" || action == "stop" {
            selectedTab = 0
            refreshDeviceSensors()
            if isPhysicallyCharging {
                // 收到拔线指令但硬件已经重新通电（快充重握手/自动化误勾），延迟 3 秒复核，不误断
                scheduleDisconnectConfirmation(delaySec: 3.0, levelOverride: effectiveLevel)
                showToast("⚡ 检测到仍在供电，防抖复核中…")
            } else if isAntiFlickerEnabled && state.activeSession != nil {
                scheduleDisconnectConfirmation(delaySec: 4.0, levelOverride: effectiveLevel)
                showToast("🔋 检测到拔线，4 秒后确认结算（重连将自动续接）")
            } else {
                let (finished, ignored) = stopCharge(levelOverride: effectiveLevel, isManualStop: false)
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
    }

    private func importSharedFileURL(_ url: URL) {
        let granted = url.startAccessingSecurityScopedResource()
        let isInbox = url.path.contains("/Documents/Inbox/")

        let rawData: Data?
        do {
            rawData = try Data(contentsOf: url)
        } catch {
            rawData = nil
        }

        if granted { url.stopAccessingSecurityScopedResource() }
        if isInbox {
            try? FileManager.default.removeItem(at: url)
        }

        guard let data = rawData else {
            showToast("读取分享文件失败")
            return
        }

        do {
            let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            let rep = try AnalyticsParser.parse(text)
            applyHardwareReport(rep)
            selectedTab = 2
            let cyc = rep.cycleCount.map(String.init) ?? "--"
            let h = rep.realHealthPct.map { String(format: "%.1f%%", $0) } ?? "--"
            showToast("✅ 体检成功！循环 \(cyc)次 · 真实健康度 \(h)")
        } catch {
            selectedTab = 2
            showToast("解析失败：请选不带 session 的最新 Analytics 日志")
        }
    }

    // MARK: - 充电会话管理
    @discardableResult
    func startCharge(levelOverride: Int? = nil, source: String = "manual", mode: ChargeMode? = nil, customStart: Date = Date(), isExactLevel: Bool = false) -> (ActiveChargeSession, Bool) {
        cancelPendingDisconnect()
        refreshDeviceSensors()
        let lvl = levelOverride ?? currentValidBatteryLevel()

        if var existing = state.activeSession {
            let elapsed = customStart.timeIntervalSince(existing.startTime)
            let hbGap = customStart.timeIntervalSince(existing.lastHeartbeatAt ?? existing.startTime)
            let levelDropped = (lvl != nil && existing.startLevel != nil && lvl! < existing.startLevel! - 5)

            // 1. 刚启动 60 秒内的重复触发（常见于 scenePhase.active 先于 onOpenURL 触发）：合并为同一次，并用更精准的快捷指令 1% 电量覆盖起始电量！
            if elapsed <= 60 && hbGap <= 60 && (!levelDropped || isExactLevel) {
                var updated = false
                if let l = lvl, (isExactLevel || existing.startLevel == nil) {
                    existing.startLevel = l
                    existing.lastKnownLevel = l
                    chargingStepBaseLevel = l
                    chargingStepStartDate = Date()
                    updated = true
                }
                if let m = mode, existing.chargeMode != m {
                    existing.chargeMode = m
                    updated = true
                }
                if source == "shortcut" && existing.source == "native" {
                    existing.source = "shortcut"
                    updated = true
                }
                if updated {
                    existing.lastHeartbeatAt = customStart
                    state.activeSession = existing
                    save()
                }
                return (existing, true)
            }

            // 2. 过期/跨次残留会话判定：超时 12 小时、当前电量低于记录起始电量、或快捷指令新插线且距上次心跳已超过防抖窗口
            let isStaleReconnect = (source == "shortcut" && hbGap > (isAntiFlickerEnabled ? Self.autoResumeGapSec : 15))
            if elapsed > 12 * 3600 || levelDropped || isStaleReconnect {
                let fallbackEnd = existing.lastHeartbeatAt ?? existing.startTime.addingTimeInterval(min(max(60, elapsed), 2 * 3600))
                let safeEnd = min(customStart, max(existing.startTime.addingTimeInterval(5), fallbackEnd))
                _ = stopCharge(levelOverride: existing.lastKnownLevel, customEnd: safeEnd, isManualStop: false)
            } else {
                return (existing, true)
            }
        }

        // 关键修复：90 秒内充电器断连重连自动续接同一条充电记录（但严禁续接模拟测试记录或电量已大幅变化的记录）
        if isAntiFlickerEnabled && source != "manual" && source != "test", let last = state.sessions.first {
            let gap = customStart.timeIntervalSince(last.endTime)
            let wasRecentManualStop = lastManualStopAt.map { abs($0.timeIntervalSince(last.endTime)) < 5 } ?? false
            let notTestSession = last.source != "test"
            let levelCompatible: Bool = {
                guard let cur = lvl else { return true }
                if let st = last.startLevel, cur < st - 5 { return false }
                if let en = last.endLevel, abs(cur - en) > 6 { return false }
                return true
            }()
            if gap >= -5 && gap <= Self.autoResumeGapSec && !wasRecentManualStop && notTestSession && levelCompatible {
                state.sessions.removeFirst()
                state.activeDischarge = nil
                let resumed = ActiveChargeSession(
                    id: last.id,
                    startTime: last.startTime,
                    startLevel: last.startLevel ?? lvl,
                    peakThermalRaw: max(last.peakThermalRaw ?? 0, liveThermalState.rawValue),
                    chargeMode: mode ?? last.chargeMode,
                    lowPowerMode: last.lowPowerMode ?? liveLowPowerMode,
                    source: last.source,
                    lastHeartbeatAt: customStart,
                    lastKnownLevel: lvl ?? liveBatteryPercent
                )
                state.activeSession = resumed
                now = Date()
                chargingStepBaseLevel = lvl ?? liveBatteryPercent
                chargingStepStartDate = Date()
                recordBatterySample(source: source, force: true, levelOverride: lvl, isChargingOverride: true)
                save()
                return (resumed, true)
            }
        }

        finishDischargeIfNeeded(endLevel: lvl, endTime: customStart)

        let active = ActiveChargeSession(
            id: UUID().uuidString,
            startTime: customStart,
            startLevel: lvl,
            peakThermalRaw: liveThermalState.rawValue,
            chargeMode: mode ?? state.defaultChargeMode,
            lowPowerMode: liveLowPowerMode,
            source: source,
            lastHeartbeatAt: customStart,
            lastKnownLevel: lvl ?? liveBatteryPercent
        )
        state.activeSession = active
        now = Date()
        advanceWallpaperRotation()
        chargingStepBaseLevel = lvl ?? liveBatteryPercent
        chargingStepStartDate = Date()
        observedSecPerPercent = nil
        cachedAvgSpeedPctPerMin = insights().avgSpeedPctPerMin
        recordBatterySample(source: source, force: true, levelOverride: lvl, isChargingOverride: true)
        save()
        return (active, false)
    }

    @discardableResult
    func stopCharge(levelOverride: Int? = nil, customEnd: Date = Date(), isManualStop: Bool = false) -> (finished: ChargeSession?, ignoredShort: Bool) {
        cancelPendingDisconnect()
        refreshDeviceSensors()
        guard let active = state.activeSession else { return (nil, false) }
        let dur = max(1.0, customEnd.timeIntervalSince(active.startTime))
        state.activeSession = nil
        if isManualStop {
            lastManualStopAt = customEnd
        }

        let endLvl = levelOverride ?? currentValidBatteryLevel()

        if state.ignoreShortUnder5s && dur < 5.0 {
            if let el = endLvl {
                startDischarge(level: el, startTime: customEnd)
            }
            save()
            return (nil, true)
        }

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
        cachedAvgSpeedPctPerMin = insights().avgSpeedPctPerMin
        observedSecPerPercent = nil
        if let el = endLvl {
            startDischarge(level: el, startTime: customEnd)
        }
        recordBatterySample(source: "disconnect", force: true, levelOverride: endLvl, isChargingOverride: false)
        save()
        return (session, false)
    }

    @discardableResult
    func mergeShortFragmentedSessions(maxGapSec: TimeInterval = 90) -> Int {
        guard state.sessions.count >= 2 else { return 0 }
        let sorted = state.sessions.sorted { $0.startTime < $1.startTime }
        var merged: [ChargeSession] = []
        var mergedCount = 0

        for item in sorted {
            if var prev = merged.last {
                let gap = item.startTime.timeIntervalSince(prev.endTime)
                if gap >= -10 && gap <= maxGapSec {
                    let newEnd = max(prev.endTime, item.endTime)
                    prev.endTime = newEnd
                    prev.durationSec = max(1.0, newEnd.timeIntervalSince(prev.startTime))
                    if let el = item.endLevel { prev.endLevel = el }
                    prev.peakThermalRaw = max(prev.peakThermalRaw ?? 0, item.peakThermalRaw ?? 0)
                    prev.lowPowerMode = (prev.lowPowerMode ?? false) || (item.lowPowerMode ?? false)
                    merged[merged.count - 1] = prev
                    mergedCount += 1
                    continue
                }
            }
            merged.append(item)
        }

        if mergedCount > 0 {
            state.sessions = merged.sorted { $0.startTime > $1.startTime }
            cachedAvgSpeedPctPerMin = insights().avgSpeedPctPerMin
            save()
            showToast("✅ 已将 \(mergedCount) 条短断连碎片合并为连续充电记录")
        } else {
            showToast("当前记录都很完整，没有可合并的短断连碎片")
        }
        return mergedCount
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
        cachedAvgSpeedPctPerMin = insights().avgSpeedPctPerMin
        save()
        showToast("已删除充电记录")
    }

    func clearAllSessions() {
        state.activeSession = nil
        state.sessions.removeAll()
        cachedAvgSpeedPctPerMin = 1.15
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
        let modelChanged = (state.batteryProfile.modelId != modelId)
        state.batteryProfile.modelId = modelId
        state.batteryProfile.designCapacityMah = max(500, designMah)
        state.batteryProfile.healthPercent = max(40, min(110, healthPct))
        state.batteryProfile.nominalVoltage = max(3.0, min(5.0, voltage))
        state.batteryProfile.cycleCount = cycles
        state.batteryProfile.currentCapacityMah = Int(round(Double(state.batteryProfile.designCapacityMah) * (state.batteryProfile.healthPercent / 100.0)))
        // 关键修复：手动保存电池规格时同步更新/清除旧报告覆盖项，避免点击过「示例数据体验」后手动校准不生效
        if modelChanged {
            state.batteryProfile.hardwareReport = nil
        } else if var rep = state.batteryProfile.hardwareReport {
            rep.designCapacity = state.batteryProfile.designCapacityMah
            rep.nominalCapacity = state.batteryProfile.currentCapacityMah
            rep.realHealthPct = state.batteryProfile.healthPercent
            if let c = cycles { rep.cycleCount = c }
            state.batteryProfile.hardwareReport = rep
        }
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
        // 性能优化：O(1) 直接复用缓存均速，避免每秒重算全量历史 insights()
        let speed = max(0.35, cachedAvgSpeedPctPerMin)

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

    // MARK: - 深度掉电监测与续航诊断
    var dischargeList: [DischargeSession] {
        state.dischargeSessions ?? []
    }

    var sampleList: [BatterySample] {
        state.batterySamples ?? []
    }

    func recordBatterySample(source: String, force: Bool = false, levelOverride: Int? = nil, isChargingOverride: Bool? = nil) {
        guard let lvl = levelOverride ?? currentValidBatteryLevel() else { return }
        let chg = isChargingOverride ?? (state.activeSession != nil || isPhysicallyCharging)
        let current = Date()
        var samples = state.batterySamples ?? []

        if !force, let last = samples.last {
            let dt = current.timeIntervalSince(last.timestamp)
            if dt < 60 && last.level == lvl && last.isCharging == chg {
                return
            }
        }

        samples.append(BatterySample(
            timestamp: current,
            level: lvl,
            isCharging: chg,
            thermalRaw: liveThermalState.rawValue,
            lowPowerMode: liveLowPowerMode,
            source: source
        ))

        let cutoff = current.addingTimeInterval(-14 * 24 * 3600)
        samples = samples.filter { $0.timestamp >= cutoff }
        if samples.count > 1200 {
            samples = Array(samples.suffix(1200))
        }
        state.batterySamples = samples
        save()
    }

    func startDischarge(level: Int, startTime: Date = Date()) {
        state.activeDischarge = ActiveDischargeSession(
            id: UUID().uuidString,
            startTime: startTime,
            startLevel: max(0, min(100, level)),
            peakThermalRaw: liveThermalState.rawValue,
            lowPowerUsed: liveLowPowerMode
        )
        save()
    }

    func finishDischargeIfNeeded(endLevel: Int?, endTime: Date = Date()) {
        guard let active = state.activeDischarge else { return }
        state.activeDischarge = nil
        let finalLevel = endLevel ?? currentValidBatteryLevel() ?? active.startLevel
        let dur = max(0, endTime.timeIntervalSince(active.startTime))
        let drop = max(0, active.startLevel - finalLevel)

        // 至少离电 2 分钟且有掉电，或待机超过 30 分钟才入库
        guard dur >= 120 && (drop >= 1 || dur >= 1800) else {
            save()
            return
        }

        let dis = DischargeSession(
            id: active.id,
            startTime: active.startTime,
            endTime: endTime,
            durationSec: dur,
            startLevel: active.startLevel,
            endLevel: finalLevel,
            peakThermalRaw: active.peakThermalRaw,
            lowPowerUsed: active.lowPowerUsed
        )
        var list = state.dischargeSessions ?? []
        list.insert(dis, at: 0)
        if list.count > 200 {
            list = Array(list.prefix(200))
        }
        state.dischargeSessions = list
        save()
    }

    func deleteDischargeSession(id: String) {
        var list = state.dischargeSessions ?? []
        list.removeAll { $0.id == id }
        state.dischargeSessions = list
        save()
        showToast("已删除掉电记录")
    }

    func allDischargesIncludingActive() -> [DischargeSession] {
        var list = state.dischargeSessions ?? []
        if state.activeSession == nil, let a = state.activeDischarge {
            let curLvl = currentValidBatteryLevel() ?? liveBatteryPercent
            let pseudo = DischargeSession(
                id: a.id,
                startTime: a.startTime,
                endTime: now,
                durationSec: max(0, now.timeIntervalSince(a.startTime)),
                startLevel: a.startLevel,
                endLevel: curLvl,
                peakThermalRaw: a.peakThermalRaw,
                lowPowerUsed: a.lowPowerUsed
            )
            list.insert(pseudo, at: 0)
        }
        return list.sorted { $0.startTime > $1.startTime }
    }

    func liveDrainStatus() -> LiveDrainStatus? {
        guard state.activeSession == nil, let active = state.activeDischarge else { return nil }
        let curLvl = currentValidBatteryLevel() ?? liveBatteryPercent
        let elapsed = max(0, now.timeIntervalSince(active.startTime))
        let drop = max(0, active.startLevel - curLvl)
        let cap = effectiveCapacityMah
        let v = state.batteryProfile.nominalVoltage
        let mah = Int(round(Double(drop) / 100.0 * Double(cap)))
        let wh = round((Double(mah) / 1000.0 * v) * 100.0) / 100.0

        let baselineRate = weekDrainSummary.avgDrainRatePerHour
        var rate: Double? = nil
        var isHist = false
        if drop > 0 && elapsed >= 600 {
            let hrs = elapsed / 3600.0
            if hrs > 0 {
                rate = round((Double(drop) / hrs) * 10.0) / 10.0
            }
        }
        if rate == nil, let histRate = baselineRate, histRate > 0.2 {
            rate = histRate
            isHist = true
        }

        var vsBaseline: Int? = nil
        if !isHist, let curR = rate, let baseR = baselineRate, baseR > 0.3 {
            vsBaseline = Int(round((curR - baseR) / baseR * 100.0))
        }

        var eta20H: Double? = nil
        var eta20Txt: String? = nil
        var remHrs: Double? = nil
        var emptyText: String? = nil
        if let r = rate, r > 0.2, curLvl > 0 {
            let hrs0 = Double(curLvl) / r
            remHrs = round(hrs0 * 10.0) / 10.0
            emptyText = ChargeFormatters.hhmmFormatter.string(from: now.addingTimeInterval(hrs0 * 3600))

            if curLvl > 20 {
                let hrs20 = Double(curLvl - 20) / r
                eta20H = round(hrs20 * 10.0) / 10.0
                eta20Txt = ChargeFormatters.hhmmFormatter.string(from: now.addingTimeInterval(hrs20 * 3600))
            }
        }

        return LiveDrainStatus(
            startTime: active.startTime,
            startLevel: active.startLevel,
            currentLevel: curLvl,
            elapsedSec: elapsed,
            dropPercent: drop,
            drainedMah: mah,
            drainedWh: wh,
            drainRatePerHour: rate,
            isHistoricalRateEstimate: isHist,
            rateVsBaselinePct: vsBaseline,
            eta20Hours: eta20H,
            eta20TimeText: eta20Txt,
            estRemainingHours: remHrs,
            estEmptyTimeText: emptyText,
            isWarmOrHot: liveThermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        )
    }

    func drainSummarySince(_ since: Date?) -> DrainSummary {
        let cap = effectiveCapacityMah
        let v = state.batteryProfile.nominalVoltage
        let all = allDischargesIncludingActive().filter { d in
            guard let since else { return true }
            return d.endTime >= since || d.startTime >= since
        }

        var sum = DrainSummary()
        sum.sessionCount = all.count
        var rateSum = 0.0
        var rateCnt = 0

        for d in all {
            sum.totalDropPct += d.dropPercent
            sum.totalDurationSec += d.durationSec
            sum.totalDrainedMah += d.drainedMah(effectiveCapacity: cap)
            sum.totalDrainedWh += d.drainedWh(effectiveCapacity: cap, nominalVoltage: v)
            if let r = d.drainPctPerHour {
                rateSum += r
                rateCnt += 1
            }
        }
        sum.totalDrainedWh = round(sum.totalDrainedWh * 100.0) / 100.0
        if rateCnt > 0 {
            let avg = round((rateSum / Double(rateCnt)) * 10.0) / 10.0
            sum.avgDrainRatePerHour = avg
            if avg > 0.2 {
                sum.estFullHours = round((100.0 / avg) * 10.0) / 10.0
            }
        }
        return sum
    }

    var todayDrainSummary: DrainSummary {
        drainSummarySince(Calendar.current.startOfDay(for: Date()))
    }

    var weekDrainSummary: DrainSummary {
        let since = Calendar.current.date(byAdding: .day, value: -7, to: Date())
        return drainSummarySince(since)
    }

    func dailyDrainStats(days: Int) -> [DailyDrainStat] {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        guard let start = cal.date(byAdding: .day, value: -(days - 1), to: todayStart) else { return [] }
        let cap = effectiveCapacityMah

        var dict: [String: (drop: Int, sec: TimeInterval)] = [:]
        for d in allDischargesIncludingActive() where d.endTime >= start {
            let k = ChargeFormatters.dayKeyFormatter.string(from: d.endTime)
            let cur = dict[k] ?? (0, 0)
            dict[k] = (cur.drop + d.dropPercent, cur.sec + d.durationSec)
        }

        let shortFmt = DateFormatter()
        shortFmt.dateFormat = days <= 7 ? "M/d" : "d"

        var out: [DailyDrainStat] = []
        for offset in 0..<days {
            guard let dt = cal.date(byAdding: .day, value: offset, to: start) else { continue }
            let key = ChargeFormatters.dayKeyFormatter.string(from: dt)
            let val = dict[key] ?? (0, 0)
            let mah = Int(round(Double(val.drop) / 100.0 * Double(cap)))
            let rate: Double? = (val.drop > 0 && val.sec >= 600)
                ? round((Double(val.drop) / (val.sec / 3600.0)) * 10.0) / 10.0
                : nil
            out.append(DailyDrainStat(dateKey: key, shortLabel: shortFmt.string(from: dt), dropPercent: val.drop, drainedMah: mah, avgRatePerHour: rate))
        }
        return out
    }

    func batterySamplesInLast(hours: Double) -> [BatterySample] {
        let cutoff = Date().addingTimeInterval(-hours * 3600)
        var list = (state.batterySamples ?? []).filter { $0.timestamp >= cutoff }
            .sorted { $0.timestamp < $1.timestamp }
        if let cur = currentValidBatteryLevel() {
            let needAppend = list.last.map { Date().timeIntervalSince($0.timestamp) > 30 || $0.level != cur } ?? true
            if needAppend {
                list.append(BatterySample(
                    timestamp: Date(),
                    level: cur,
                    isCharging: state.activeSession != nil || isPhysicallyCharging,
                    thermalRaw: liveThermalState.rawValue,
                    lowPowerMode: liveLowPowerMode,
                    source: "live"
                ))
            }
        }
        return list
    }

    func drainDiagnostics() -> DrainDiagnostics {
        let all = allDischargesIncludingActive()
        let cal = Calendar.current

        // 1. 7 天日均掉电
        let stats7 = dailyDrainStats(days: 7)
        let activeDays = stats7.filter { $0.dropPercent > 0 }
        let avgDailyDrop = activeDays.isEmpty ? 0 : round((Double(activeDays.reduce(0) { $0 + $1.dropPercent }) / Double(activeDays.count)) * 10.0) / 10.0
        let avgDailyEquiv = round((avgDailyDrop / 100.0) * 100.0) / 100.0

        // 2. 单次最长续航、高耗电与发热掉电统计
        let longestSec = all.map(\.durationSec).max() ?? 0
        let fastCnt = all.filter { ($0.drainPctPerHour ?? 0) > 12.0 }.count
        let hotCnt = all.filter { ($0.peakThermalRaw ?? 0) >= ProcessInfo.ThermalState.serious.rawValue }.count

        // 3. 从近 48 小时相邻非充电采样点中找出：掉电最快时段、最省电时段、以及高/中/低电量区掉电速率
        let recent48 = batterySamplesInLast(hours: 48)
        var fastest: DrainSegmentPeak? = nil
        var slowest: DrainSegmentPeak? = nil

        var highDrop = 0.0, highHrs = 0.0
        var midDrop = 0.0, midHrs = 0.0
        var lowDrop = 0.0, lowHrs = 0.0

        var nightSamples: [(date: Date, drop: Int, durSec: TimeInterval, rate: Double)] = []

        if recent48.count >= 2 {
            for i in 0..<(recent48.count - 1) {
                let a = recent48[i]
                let b = recent48[i + 1]
                guard !a.isCharging && !b.isCharging else { continue }
                let dt = b.timestamp.timeIntervalSince(a.timestamp)
                let drop = a.level - b.level
                guard dt >= 1200, dt <= 16 * 3600, drop >= 0 else { continue } // >= 20 分钟有效放电段
                let hrs = dt / 3600.0
                let rate = round((Double(drop) / hrs) * 10.0) / 10.0

                let seg = DrainSegmentPeak(
                    startTime: a.timestamp,
                    endTime: b.timestamp,
                    startLevel: a.level,
                    endLevel: b.level,
                    dropPercent: drop,
                    ratePerHour: rate
                )
                if drop >= 2 {
                    if fastest == nil || rate > fastest!.ratePerHour {
                        fastest = seg
                    }
                }
                if dt >= 3600 {
                    if slowest == nil || rate < slowest!.ratePerHour {
                        slowest = seg
                    }
                }

                // 区间归类（按中位电量划分）
                let midLevel = (a.level + b.level) / 2
                if midLevel >= 80 {
                    highDrop += Double(drop)
                    highHrs += hrs
                } else if midLevel >= 20 {
                    midDrop += Double(drop)
                    midHrs += hrs
                } else {
                    lowDrop += Double(drop)
                    lowHrs += hrs
                }

                // 夜间待机采样段检测 (22:00~02:00 -> 05:00~11:00, >=4h)
                let sh = cal.component(.hour, from: a.timestamp)
                let eh = cal.component(.hour, from: b.timestamp)
                if dt >= 4 * 3600 && (sh >= 22 || sh <= 2) && (eh >= 5 && eh <= 11) {
                    nightSamples.append((b.timestamp, drop, dt, rate))
                }
            }
        }

        // 结合全部历史采样做电量区间统计（超过 48 小时的历史采样也纳入）
        let allSamples = (state.batterySamples ?? []).sorted { $0.timestamp < $1.timestamp }
        if allSamples.count > recent48.count {
            highDrop = 0; highHrs = 0; midDrop = 0; midHrs = 0; lowDrop = 0; lowHrs = 0
            for i in 0..<(allSamples.count - 1) {
                let a = allSamples[i]
                let b = allSamples[i + 1]
                guard !a.isCharging && !b.isCharging else { continue }
                let dt = b.timestamp.timeIntervalSince(a.timestamp)
                let drop = a.level - b.level
                guard dt >= 1200, dt <= 16 * 3600, drop >= 0 else { continue }
                let hrs = dt / 3600.0
                let midLevel = (a.level + b.level) / 2
                if midLevel >= 80 { highDrop += Double(drop); highHrs += hrs }
                else if midLevel >= 20 { midDrop += Double(drop); midHrs += hrs }
                else { lowDrop += Double(drop); lowHrs += hrs }
            }
        }

        var bands: [BatteryBandDrainStat] = []
        if highHrs >= 0.3 {
            bands.append(BatteryBandDrainStat(id: "high", label: "高电区", rangeText: "100%–80%", ratePerHour: round((highDrop / highHrs) * 10.0) / 10.0, sampleMinutes: Int(round(highHrs * 60))))
        }
        if midHrs >= 0.3 {
            bands.append(BatteryBandDrainStat(id: "mid", label: "中电区", rangeText: "80%–20%", ratePerHour: round((midDrop / midHrs) * 10.0) / 10.0, sampleMinutes: Int(round(midHrs * 60))))
        }
        if lowHrs >= 0.3 {
            bands.append(BatteryBandDrainStat(id: "low", label: "低电区", rangeText: "20% 以下", ratePerHour: round((lowDrop / lowHrs) * 10.0) / 10.0, sampleMinutes: Int(round(lowHrs * 60))))
        }

        // 4. 夜间待机掉电汇总（结合夜间 DischargeSession 与夜间采样段）
        var nightEntries: [(date: Date, drop: Int, durSec: TimeInterval, rate: Double)] = []
        for d in all where d.isOvernightIdle {
            let r = round((Double(d.dropPercent) / max(0.5, d.durationSec / 3600.0)) * 10.0) / 10.0
            nightEntries.append((d.endTime, d.dropPercent, d.durationSec, r))
        }
        for ns in nightSamples {
            let dup = nightEntries.contains { abs($0.date.timeIntervalSince(ns.date)) < 3600 }
            if !dup { nightEntries.append(ns) }
        }
        nightEntries.sort { $0.date > $1.date }

        let overnight: OvernightDrainReport = {
            guard let latest = nightEntries.first else {
                return OvernightDrainReport(
                    latestDateText: nil,
                    latestDropPct: nil,
                    latestDurationSec: nil,
                    latestRatePerHour: nil,
                    avgRatePerHour: nil,
                    nightCount: 0,
                    gradeLabel: "待采集（睡前离电放置一夜自动生成）",
                    gradeColorName: "gray"
                )
            }
            let avgR = round((nightEntries.reduce(0.0) { $0 + $1.rate } / Double(nightEntries.count)) * 10.0) / 10.0
            let grade: String
            let col: String
            if latest.rate <= 0.8 {
                grade = "极佳 · 几乎无偷跑"
                col = "green"
            } else if latest.rate <= 1.5 {
                grade = "正常待机范围"
                col = "blue"
            } else {
                grade = "偏高 · 建议排查后台/弱信号"
                col = "orange"
            }
            let fmt = DateFormatter()
            fmt.dateFormat = "M月d日"
            return OvernightDrainReport(
                latestDateText: fmt.string(from: latest.date),
                latestDropPct: latest.drop,
                latestDurationSec: latest.durSec,
                latestRatePerHour: latest.rate,
                avgRatePerHour: avgR,
                nightCount: nightEntries.count,
                gradeLabel: grade,
                gradeColorName: col
            )
        }()

        // 5. 智能诊断建议
        var tips: [String] = []
        if let nr = overnight.latestRatePerHour, nr > 1.5 {
            tips.append("最近夜间待机掉电达 \(String(format: "%.1f", nr))%/时（整晚 -\(overnight.latestDropPct ?? 0)%），建议睡前开启低电量模式或关闭不常用 App 的「后台 App 刷新」。")
        } else if let nr = overnight.latestRatePerHour, nr <= 0.8 {
            tips.append("夜间待机控制非常优秀（仅 \(String(format: "%.1f", nr))%/时），系统没有明显后台偷跑电现象。")
        }
        if hotCnt > 0 {
            tips.append("有 \(hotCnt) 段使用期间出现机身偏热/过热，高温会显著加快掉电并加速电池衰减，建议高负载时适当降低亮度。")
        }
        if fastCnt > 0 {
            tips.append("检测到 \(fastCnt) 段快速掉电（超过 12%/时），通常出现在 5G 弱信号、高亮度户外、视频拍摄或大型游戏场景。")
        }
        if let lowB = bands.first(where: { $0.id == "low" }), let midB = bands.first(where: { $0.id == "mid" }), lowB.ratePerHour > midB.ratePerHour * 1.35 {
            tips.append("20% 以下低电区掉电速度（\(String(format: "%.1f", lowB.ratePerHour))%/时）明显快于中电区，建议尽量在 20% 以上及时补电。")
        }
        if tips.isEmpty {
            tips.append("整体掉电曲线平稳健康！继续保持日常插拔记录，系统会自动为你沉淀更准确的续航预测与夜间待机基线。")
        }

        return DrainDiagnostics(
            avgDailyDropPct: avgDailyDrop,
            avgDailyBatteryEquiv: avgDailyEquiv,
            longestEnduranceSec: longestSec,
            fastDrainCount: fastCnt,
            hotDrainCount: hotCnt,
            fastestWindow: fastest,
            slowestWindow: slowest,
            overnight: overnight,
            bandStats: bands,
            tips: tips
        )
    }

    // MARK: - CSV & JSON 导出与恢复
    func makeDrainCSVExportURL() -> URL? {
        let cap = effectiveCapacityMah
        let v = state.batteryProfile.nominalVoltage
        var lines: [String] = ["\u{FEFF}离电开始时间,结束时间,离电时长(分钟),起始电量(%),结束电量(%),掉电量(%),消耗容量(mAh),消耗能量(Wh),掉电速率(%/小时),预估满电续航(小时),夜间待机,最高发热挡位"]
        for d in allDischargesIncludingActive() {
            let startStr = ChargeFormatters.fullTimestampFormatter.string(from: d.startTime)
            let isAct = state.activeSession == nil && state.activeDischarge?.id == d.id
            let endStr = isAct ? "离电中" : ChargeFormatters.fullTimestampFormatter.string(from: d.endTime)
            let mins = String(format: "%.1f", d.durationSec / 60.0)
            let mah = d.drainedMah(effectiveCapacity: cap)
            let wh = String(format: "%.2f", d.drainedWh(effectiveCapacity: cap, nominalVoltage: v))
            let rate = d.drainPctPerHour.map { String(format: "%.1f", $0) } ?? ""
            let fullH = d.estFullBatteryHours.map { String(format: "%.1f", $0) } ?? ""
            let night = d.isOvernightIdle ? "是" : "否"
            let thermal = d.peakThermalRaw.flatMap { ProcessInfo.ThermalState(rawValue: $0) }.map { ChargeFormatters.thermalLabel($0) } ?? ""
            lines.append("\(startStr),\(endStr),\(mins),\(d.startLevel),\(d.endLevel),\(d.dropPercent),\(mah),\(wh),\(rate),\(fullH),\(night),\(thermal)")
        }
        let csv = lines.joined(separator: "\r\n")
        let prefix = safeFileNamePrefix()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(prefix)_掉电续航记录_\(ChargeFormatters.dayKeyFormatter.string(from: Date())).csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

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
        cachedAvgSpeedPctPerMin = insights().avgSpeedPctPerMin
        refreshDeviceSensors()
        reconcileWithCurrentBatteryState()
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
