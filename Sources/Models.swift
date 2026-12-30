import Foundation
import UIKit

struct IPhoneModelSpec: Identifiable, Hashable {
    let id: String
    let name: String
    let designMah: Int
    let nominalVoltage: Double

    static let all: [IPhoneModelSpec] = [
        IPhoneModelSpec(id: "ip18pm", name: "iPhone 18 Pro Max", designMah: 5000, nominalVoltage: 3.88),
        IPhoneModelSpec(id: "ip18p", name: "iPhone 18 Pro", designMah: 3850, nominalVoltage: 3.88),
        IPhoneModelSpec(id: "ip18", name: "iPhone 18", designMah: 3750, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip17pm", name: "iPhone 17 Pro Max", designMah: 4823, nominalVoltage: 3.87),
        IPhoneModelSpec(id: "ip17p", name: "iPhone 17 Pro", designMah: 3750, nominalVoltage: 3.87),
        IPhoneModelSpec(id: "ip17", name: "iPhone 17 / Air", designMah: 3600, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip16pm", name: "iPhone 16 Pro Max", designMah: 4685, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip16p", name: "iPhone 16 Pro", designMah: 3582, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip16plus", name: "iPhone 16 Plus", designMah: 4674, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip16", name: "iPhone 16", designMah: 3561, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip15pm", name: "iPhone 15 Pro Max", designMah: 4422, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip15p", name: "iPhone 15 Pro", designMah: 3274, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip15", name: "iPhone 15", designMah: 3349, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip14pm", name: "iPhone 14 Pro Max", designMah: 4323, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip14", name: "iPhone 14 / 14 Pro", designMah: 3279, nominalVoltage: 3.86),
        IPhoneModelSpec(id: "ip13", name: "iPhone 13 系列", designMah: 3227, nominalVoltage: 3.85),
        IPhoneModelSpec(id: "custom", name: "自定义机型容量", designMah: 4000, nominalVoltage: 3.85)
    ]

    static func hardwareIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        return mirror.children.reduce("") { acc, elem in
            guard let v = elem.value as? Int8, v != 0 else { return acc }
            return acc + String(UnicodeScalar(UInt8(v)))
        }
    }

    static func detectCurrentModel() -> IPhoneModelSpec {
        let code = hardwareIdentifier()
        switch code {
        case "iPhone19,2": return all[0]
        case "iPhone19,1": return all[1]
        case "iPhone19,3", "iPhone19,4": return all[2]
        case "iPhone18,2": return all[3]
        case "iPhone18,1": return all[4]
        case "iPhone18,3", "iPhone18,4": return all[5]
        case "iPhone17,2": return all[6]
        case "iPhone17,1": return all[7]
        case "iPhone17,4": return all[8]
        case "iPhone17,3": return all[9]
        case "iPhone16,2": return all[10]
        case "iPhone16,1": return all[11]
        case "iPhone15,4", "iPhone15,5": return all[12]
        case "iPhone15,3": return all[13]
        case "iPhone15,2", "iPhone14,7", "iPhone14,8": return all[14]
        case "iPhone14,2", "iPhone14,3", "iPhone14,4", "iPhone14,5": return all[15]
        default: return all[6] // 默认 iPhone 16 Pro Max，可在体检页随时校准
        }
    }
}

enum ChargeMode: String, Codable, CaseIterable, Identifiable {
    case wired
    case magsafe
    case powerbank
    case car

    var id: String { rawValue }

    var label: String {
        switch self {
        case .wired: return "有线充电"
        case .magsafe: return "无线/MagSafe"
        case .powerbank: return "充电宝"
        case .car: return "车载充电"
        }
    }

    var icon: String {
        switch self {
        case .wired: return "🔌"
        case .magsafe: return "🧲"
        case .powerbank: return "🔋"
        case .car: return "🚗"
        }
    }
}

struct HardwareBatteryReport: Codable, Equatable {
    var reportDate: String
    var importedAt: Date
    var cycleCount: Int?
    var designCapacity: Int?
    var nominalCapacity: Int?
    var maxFcc: Int?
    var appleHealthPct: Double?
    var realHealthPct: Double?
    var maxTempC: Double?
    var minTempC: Double?
    var avgTempC: Double?
    var maxVoltageV: Double?
    var minVoltageV: Double?
    var operatingHours: Int?
    var highSocHours: Int?
    var maxChargeCurrentMa: Int?
}

struct HardwareSnapshot: Codable, Identifiable, Equatable {
    var id: String { reportDate }
    var reportDate: String
    var cycleCount: Int?
    var nominalCapacity: Int?
    var realHealthPct: Double?
    var maxTempC: Double?
    var maxVoltageV: Double?
}

struct BatteryProfile: Codable, Equatable {
    var modelId: String
    var designCapacityMah: Int
    var currentCapacityMah: Int
    var healthPercent: Double
    var nominalVoltage: Double
    var cycleCount: Int?
    var electricityPrice: Double
    var hardwareReport: HardwareBatteryReport?
    var hardwareHistory: [HardwareSnapshot]

    static func makeDefault() -> BatteryProfile {
        let detected = IPhoneModelSpec.detectCurrentModel()
        return BatteryProfile(
            modelId: detected.id,
            designCapacityMah: detected.designMah,
            currentCapacityMah: detected.designMah,
            healthPercent: 100.0,
            nominalVoltage: detected.nominalVoltage,
            cycleCount: nil,
            electricityPrice: 0.6,
            hardwareReport: nil,
            hardwareHistory: []
        )
    }
}

struct ActiveChargeSession: Codable, Equatable {
    var id: String
    var startTime: Date
    var startLevel: Int?
    var peakThermalRaw: Int
    var chargeMode: ChargeMode
    var lowPowerMode: Bool
    var source: String
    var lastHeartbeatAt: Date? = nil
    var lastKnownLevel: Int? = nil
}

struct ChargeSession: Codable, Identifiable, Equatable {
    var id: String
    var startTime: Date
    var endTime: Date
    var durationSec: TimeInterval
    var startLevel: Int?
    var endLevel: Int?
    var peakThermalRaw: Int?
    var chargeMode: ChargeMode
    var lowPowerMode: Bool?
    var source: String

    var gainPercent: Int? {
        guard let s = startLevel, let e = endLevel, e >= s else { return nil }
        return e - s
    }

    func chargedMah(effectiveCapacity: Int) -> Int? {
        guard let g = gainPercent else { return nil }
        return Int(round(Double(g) / 100.0 * Double(effectiveCapacity)))
    }

    func chargedWh(effectiveCapacity: Int, nominalVoltage: Double) -> Double? {
        guard let mah = chargedMah(effectiveCapacity: effectiveCapacity) else { return nil }
        return round((Double(mah) / 1000.0 * nominalVoltage) * 100.0) / 100.0
    }

    func avgWatts(effectiveCapacity: Int, nominalVoltage: Double) -> Double? {
        guard let g = gainPercent, g > 0, durationSec >= 30,
              let wh = chargedWh(effectiveCapacity: effectiveCapacity, nominalVoltage: nominalVoltage) else {
            return nil
        }
        let hrs = durationSec / 3600.0
        guard hrs > 0 else { return nil }
        let w = wh / hrs
        guard w > 0.2 && w <= 120.0 else { return nil }
        return round(w * 10.0) / 10.0
    }

    var speedPctPerMin: Double? {
        guard let g = gainPercent, g > 0, durationSec >= 30 else { return nil }
        return round((Double(g) / (durationSec / 60.0)) * 100.0) / 100.0
    }

    func speedTier(effectiveCapacity: Int, nominalVoltage: Double) -> String? {
        guard let w = avgWatts(effectiveCapacity: effectiveCapacity, nominalVoltage: nominalVoltage) else { return nil }
        if w >= 18 { return "快充" }
        if w >= 10 { return "中速" }
        if w >= 5 { return "标准" }
        return "慢充/涓流"
    }

    var equivCycle: Double {
        guard let g = gainPercent else { return 0 }
        return round((Double(g) / 100.0) * 100.0) / 100.0
    }

    var isLowStart: Bool { (startLevel ?? 100) < 20 }
    var isFullEnd: Bool { (endLevel ?? 0) >= 98 }
    var isHealthyRange: Bool {
        guard let s = startLevel, let e = endLevel else { return false }
        return s >= 20 && e <= 85
    }
    var isOverLong: Bool { durationSec > 3 * 3600 }
}

struct BatterySample: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var timestamp: Date
    var level: Int
    var isCharging: Bool
    var thermalRaw: Int
    var lowPowerMode: Bool
    var source: String
}

struct ActiveDischargeSession: Codable, Equatable {
    var id: String
    var startTime: Date
    var startLevel: Int
    var peakThermalRaw: Int
    var lowPowerUsed: Bool
}

struct DischargeSession: Codable, Identifiable, Equatable {
    var id: String
    var startTime: Date
    var endTime: Date
    var durationSec: TimeInterval
    var startLevel: Int
    var endLevel: Int
    var peakThermalRaw: Int?
    var lowPowerUsed: Bool?

    var dropPercent: Int { max(0, startLevel - endLevel) }

    func drainedMah(effectiveCapacity: Int) -> Int {
        Int(round(Double(dropPercent) / 100.0 * Double(effectiveCapacity)))
    }

    func drainedWh(effectiveCapacity: Int, nominalVoltage: Double) -> Double {
        round((Double(drainedMah(effectiveCapacity: effectiveCapacity)) / 1000.0 * nominalVoltage) * 100.0) / 100.0
    }

    var drainPctPerHour: Double? {
        guard dropPercent > 0, durationSec >= 600 else { return nil }
        let hrs = durationSec / 3600.0
        guard hrs > 0 else { return nil }
        return round((Double(dropPercent) / hrs) * 10.0) / 10.0
    }

    var estFullBatteryHours: Double? {
        guard let rate = drainPctPerHour, rate > 0.2 else { return nil }
        return round((100.0 / rate) * 10.0) / 10.0
    }

    var drainSpeedLabel: String? {
        guard let r = drainPctPerHour else { return nil }
        if r <= 4.0 { return "非常省电" }
        if r <= 8.0 { return "掉电正常" }
        if r <= 14.0 { return "掉电偏快" }
        return "耗电较快"
    }

    var isOvernightIdle: Bool {
        let cal = Calendar.current
        let sh = cal.component(.hour, from: startTime)
        let eh = cal.component(.hour, from: endTime)
        return durationSec >= 4 * 3600 && (sh >= 22 || sh <= 2) && (eh >= 5 && eh <= 11)
    }
}

struct LiveDrainStatus {
    let startTime: Date
    let startLevel: Int
    let currentLevel: Int
    let elapsedSec: TimeInterval
    let dropPercent: Int
    let drainedMah: Int
    let drainedWh: Double
    let drainRatePerHour: Double?
    let isHistoricalRateEstimate: Bool
    let rateVsBaselinePct: Int?
    let eta20Hours: Double?
    let eta20TimeText: String?
    let estRemainingHours: Double?
    let estEmptyTimeText: String?
    let isWarmOrHot: Bool
}

struct DrainSummary {
    var totalDropPct: Int = 0
    var totalDrainedMah: Int = 0
    var totalDrainedWh: Double = 0
    var totalDurationSec: TimeInterval = 0
    var sessionCount: Int = 0
    var avgDrainRatePerHour: Double? = nil
    var estFullHours: Double? = nil
}

struct DailyDrainStat: Identifiable {
    var id: String { dateKey }
    let dateKey: String
    let shortLabel: String
    var dropPercent: Int
    var drainedMah: Int
    var avgRatePerHour: Double?
}

struct DrainSegmentPeak {
    let startTime: Date
    let endTime: Date
    let startLevel: Int
    let endLevel: Int
    let dropPercent: Int
    let ratePerHour: Double
}

struct OvernightDrainReport {
    let latestDateText: String?
    let latestDropPct: Int?
    let latestDurationSec: TimeInterval?
    let latestRatePerHour: Double?
    let avgRatePerHour: Double?
    let nightCount: Int
    let gradeLabel: String
    let gradeColorName: String // "green", "blue", "orange", "gray"
}

struct BatteryBandDrainStat: Identifiable {
    let id: String
    let label: String
    let rangeText: String
    let ratePerHour: Double
    let sampleMinutes: Int
}

struct DrainDiagnostics {
    let avgDailyDropPct: Double
    let avgDailyBatteryEquiv: Double
    let longestEnduranceSec: TimeInterval
    let fastDrainCount: Int
    let hotDrainCount: Int
    let fastestWindow: DrainSegmentPeak?
    let slowestWindow: DrainSegmentPeak?
    let overnight: OvernightDrainReport
    let bandStats: [BatteryBandDrainStat]
    let tips: [String]
}

enum BatteryLiquidColorStyle: String, Codable, CaseIterable, Identifiable {
    case autoByCharacter
    case iceBlue
    case rubyRed
    case emerald
    case mercury

    var id: String { rawValue }

    var label: String {
        switch self {
        case .autoByCharacter: return "随角色自动"
        case .iceBlue:         return "冰蓝水晶"
        case .rubyRed:         return "炽红琉璃"
        case .emerald:         return "翡翠水晶"
        case .mercury:         return "墨银水银"
        }
    }
}

struct EvaMangaStage: Identifiable, Hashable {
    let id: String        // Assets.xcassets 名称
    let stageCode: String // 如 "STAGE.63"
    let title: String     // 如 "應戰"
    let character: String // "明日香" / "绫波丽" / "葛城美里"
    let group: String     // "asuka" / "rei" / "misato"

    static let all: [EvaMangaStage] = [
        EvaMangaStage(id: "EvaStage63", stageCode: "STAGE.63", title: "應戰", character: "绫波丽", group: "rei"),
        EvaMangaStage(id: "EvaStage22", stageCode: "STAGE.22", title: "明日香攻擊", character: "明日香", group: "asuka"),
        EvaMangaStage(id: "EvaStage13", stageCode: "STAGE.13", title: "白色傷痕", character: "绫波丽", group: "rei"),
        EvaMangaStage(id: "EvaStage36", stageCode: "STAGE.36", title: "告白", character: "明日香", group: "asuka"),
        EvaMangaStage(id: "EvaStage49", stageCode: "STAGE.49", title: "…Kiss.", character: "绫波丽", group: "rei"),
        EvaMangaStage(id: "EvaStage57", stageCode: "STAGE.57", title: "第五適任者", character: "明日香", group: "asuka"),
        EvaMangaStage(id: "EvaStage64", stageCode: "STAGE.64", title: "涙", character: "绫波丽", group: "rei"),
        EvaMangaStage(id: "EvaStage24", stageCode: "STAGE.24", title: "不協和音", character: "明日香", group: "asuka"),
        EvaMangaStage(id: "EvaStage50", stageCode: "STAGE.50", title: "到我心裏…", character: "葛城美里", group: "misato")
    ]

    static func stages(for preset: AppThemePreset) -> [EvaMangaStage] {
        switch preset {
        case .evaManga: return all
        case .evaAsuka: return all.filter { $0.group == "asuka" }
        case .evaRei:   return all.filter { $0.group == "rei" }
        case .classic:  return all
        }
    }
}

enum AppThemePreset: String, Codable, CaseIterable, Identifiable {
    case evaManga
    case evaAsuka
    case evaRei
    case classic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .evaManga: return "全员 9 页轮换"
        case .evaAsuka: return "仅看明日香 (4页)"
        case .evaRei:   return "仅看绫波丽 (4页)"
        case .classic:  return "纯白极简风"
        }
    }

    var shortCode: String {
        switch self {
        case .evaManga: return "ALL 9 STAGES"
        case .evaAsuka: return "ASUKA · 02"
        case .evaRei:   return "REI · 00"
        case .classic:  return "MINIMAL"
        }
    }

    var isEvaStyle: Bool {
        self != .classic
    }
}

enum MangaBackdropLayout: String, Codable, CaseIterable, Identifiable {
    case single
    case collage

    var id: String { rawValue }

    var label: String {
        switch self {
        case .single:  return "完整单页扉页"
        case .collage: return "多格日漫分镜"
        }
    }
}

struct ThemeSettings: Codable, Equatable {
    var preset: AppThemePreset = .evaManga
    var mangaFilterEnabled: Bool = true
    var showHalftoneAndLines: Bool = false
    var layout: MangaBackdropLayout = .single
    var backdropOpacity: Double = 0.96
    var photoFilenames: [String] = []
    var activeSingleIndex: Int = 0
    var lightPaperMode: Bool? = true
    var pinnedStageId: String? = nil
    var batteryLiquidStyle: BatteryLiquidColorStyle? = .autoByCharacter
}

struct PersistedState: Codable {
    var version: Int = 1
    var deviceName: String? = nil
    var ignoreShortUnder5s: Bool = false
    var antiFlickerMergeEnabled: Bool? = true
    var autoFullScreen3DOnCharge: Bool? = false
    var themeSettings: ThemeSettings? = nil
    var defaultChargeMode: ChargeMode = .wired
    var batteryProfile: BatteryProfile = .makeDefault()
    var activeSession: ActiveChargeSession? = nil
    var sessions: [ChargeSession] = []
    var activeDischarge: ActiveDischargeSession? = nil
    var dischargeSessions: [DischargeSession]? = nil
    var batterySamples: [BatterySample]? = nil
}

struct ChargeSummary {
    var count: Int = 0
    var totalDurationSec: TimeInterval = 0
    var avgDurationSec: TimeInterval = 0
    var maxDurationSec: TimeInterval = 0
    var totalGainPct: Int = 0
    var totalMah: Int = 0
    var totalWh: Double = 0
    var equivCycles: Double = 0
    var avgWatts: Double? = nil
}

struct DailyChargeStat: Identifiable {
    var id: String { dateKey }
    let dateKey: String
    let shortLabel: String
    let fullLabel: String
    var count: Int
    var durationMin: Double
    var durationSec: TimeInterval
}

struct HourBucket: Identifiable {
    var id: Int { hour }
    let hour: Int
    let count: Int
    var isNight: Bool { hour >= 22 || hour <= 6 }
}

struct BatteryInsights {
    let score: Int
    let hours: [HourBucket]
    let peakHour: Int?
    let lowStartCount: Int
    let fullEndCount: Int
    let overLongCount: Int
    let healthyRatio: Int?
    let avgIntervalHours: Double?
    let avgSpeedPctPerMin: Double
    let avgWatts: Double?
    let totalMah: Int
    let totalWh: Double
    let totalKwh: Double
    let estCostYuan: Double
    let equivCycles: Double
    let tips: [String]
}

struct LiveEstimate {
    let elapsedSec: TimeInterval
    let estMahAdded: Int?
    let estWhAdded: Double?
    let eta80Text: String?
    let eta100Text: String?
}

enum ChargeFormatters {
    static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static let monthKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static let startRangeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "M月d日 HH:mm"
        f.locale = Locale(identifier: "zh_CN")
        return f
    }()

    static let hhmmFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.locale = Locale(identifier: "zh_CN")
        return f
    }()

    static let fullTimestampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static func formatDurationLong(_ sec: TimeInterval) -> String {
        let total = max(0, Int(sec))
        if total == 0 { return "0 秒" }
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return "\(h)小时\(m)分" }
        if m > 0 { return "\(m)分\(s)秒" }
        return "\(s)秒"
    }

    static func formatDurationCompact(_ sec: TimeInterval) -> String {
        let total = max(0, Int(sec))
        if total == 0 { return "0分" }
        let totalMin = total / 60
        if totalMin == 0 { return "\(total)秒" }
        let h = totalMin / 60
        let m = totalMin % 60
        if h > 0 { return m > 0 ? "\(h)h\(m)m" : "\(h)小时" }
        return "\(m)分"
    }

    static func formatClock(_ sec: TimeInterval) -> String {
        let total = max(0, Int(sec))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    static func formatTimeRange(start: Date, end: Date?, isActive: Bool) -> String {
        let head = startRangeFormatter.string(from: start)
        if isActive || end == nil { return "\(head) ~ 充电中" }
        return "\(head) ~ \(hhmmFormatter.string(from: end!))"
    }

    static func thermalLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "凉爽正常"
        case .fair: return "轻微温热"
        case .serious: return "机身偏热"
        case .critical: return "过热预警"
        @unknown default: return "正常"
        }
    }
}
