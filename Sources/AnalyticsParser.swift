import Foundation

enum AnalyticsParseError: LocalizedError {
    case empty
    case noBatteryFields

    var errorDescription: String? {
        switch self {
        case .empty:
            return "日志内容为空"
        case .noBatteryFields:
            return "未找到 iPhone 电池硬件字段，请选择名称以 Analytics-2026-... 开头的最新系统分析日志文件。"
        }
    }
}

enum AnalyticsParser {
    private static func extractFirstNumber(in text: String, patterns: [String]) -> Double? {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            if let match = regex.firstMatch(in: text, options: [], range: fullRange),
               match.numberOfRanges > 1 {
                let sub = nsText.substring(with: match.range(at: 1))
                if let val = Double(sub) {
                    return val
                }
            }
        }
        return nil
    }

    private static func normalizeTempC(_ raw: Double?) -> Double? {
        guard var v = raw else { return nil }
        if v > 2000 && v < 4000 {
            v = (v / 10.0) - 273.15
        } else if abs(v) > 1000 {
            v = v / 100.0
        } else if abs(v) > 85 {
            v = v / 10.0
        }
        guard v >= -30 && v <= 90 else { return nil }
        return round(v * 10.0) / 10.0
    }

    private static func normalizeVoltageV(_ raw: Double?) -> Double? {
        guard var v = raw, v > 0 else { return nil }
        if v > 100 { v = v / 1000.0 }
        guard v >= 2.0 && v <= 6.0 else { return nil }
        return round(v * 1000.0) / 1000.0
    }

    static func parse(_ rawText: String) throws -> HardwareBatteryReport {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AnalyticsParseError.empty }

        let cycleCount = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_CycleCount\"\\s*:\\s*(\\d+)",
            "\"CycleCount\"\\s*:\\s*(\\d+)"
        ])
        let designCap = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_DesignCapacity\"\\s*:\\s*(\\d+)",
            "\"DesignCapacity\"\\s*:\\s*(\\d+)"
        ])
        let nominalCap = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_NominalChargeCapacity\"\\s*:\\s*(\\d+)",
            "\"NominalChargeCapacity\"\\s*:\\s*(\\d+)"
        ])
        let maxFcc = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_MaximumFCC\"\\s*:\\s*(\\d+)",
            "\"MaximumFCC\"\\s*:\\s*(\\d+)"
        ])
        let appleHealth = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_MaximumCapacityPercent\"\\s*:\\s*(\\d+(?:\\.\\d+)?)",
            "\"MaximumCapacityPercent\"\\s*:\\s*(\\d+(?:\\.\\d+)?)"
        ])
        let rawMaxTemp = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_MaximumTemperature\"\\s*:\\s*(-?\\d+(?:\\.\\d+)?)",
            "\"MaximumTemperature\"\\s*:\\s*(-?\\d+(?:\\.\\d+)?)"
        ])
        let rawMinTemp = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_MinimumTemperature\"\\s*:\\s*(-?\\d+(?:\\.\\d+)?)",
            "\"MinimumTemperature\"\\s*:\\s*(-?\\d+(?:\\.\\d+)?)"
        ])
        let rawAvgTemp = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_AverageTemperature\"\\s*:\\s*(-?\\d+(?:\\.\\d+)?)",
            "\"AverageTemperature\"\\s*:\\s*(-?\\d+(?:\\.\\d+)?)"
        ])
        let rawMaxVolt = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_MaximumPackVoltage\"\\s*:\\s*(\\d+(?:\\.\\d+)?)",
            "\"last_value_MaximumVoltage\"\\s*:\\s*(\\d+(?:\\.\\d+)?)",
            "\"MaximumVoltage\"\\s*:\\s*(\\d+(?:\\.\\d+)?)"
        ])
        let rawMinVolt = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_MinimumPackVoltage\"\\s*:\\s*(\\d+(?:\\.\\d+)?)",
            "\"last_value_MinimumVoltage\"\\s*:\\s*(\\d+(?:\\.\\d+)?)",
            "\"MinimumVoltage\"\\s*:\\s*(\\d+(?:\\.\\d+)?)"
        ])
        let rawOpTime = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_TotalOperatingTime\"\\s*:\\s*(\\d+)",
            "\"TotalOperatingTime\"\\s*:\\s*(\\d+)"
        ])
        let rawHighSoc = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_TimeAtHighSoc\"\\s*:\\s*(\\d+)",
            "\"TimeAtHighSoc\"\\s*:\\s*(\\d+)"
        ])
        let rawMaxChargeMa = extractFirstNumber(in: trimmed, patterns: [
            "\"last_value_MaximumChargeCurrent\"\\s*:\\s*(\\d+)",
            "\"MaximumChargeCurrent\"\\s*:\\s*(\\d+)"
        ])

        let hasCore = cycleCount != nil || designCap != nil || nominalCap != nil || appleHealth != nil || rawMaxVolt != nil || rawMaxTemp != nil
        guard hasCore else { throw AnalyticsParseError.noBatteryFields }

        var realHealth: Double? = nil
        if let nom = nominalCap, let des = designCap, des > 0 {
            realHealth = round((nom / des) * 1000.0) / 10.0
        } else if let ah = appleHealth {
            realHealth = round(ah * 10.0) / 10.0
        }

        // 尝试从日志中提取日期
        var reportDate = ChargeFormatters.dayKeyFormatter.string(from: Date())
        if let regex = try? NSRegularExpression(pattern: "20\\d{2}-\\d{2}-\\d{2}") {
            let nsText = trimmed as NSString
            if let m = regex.firstMatch(in: trimmed, range: NSRange(location: 0, length: nsText.length)) {
                reportDate = nsText.substring(with: m.range)
            }
        }

        return HardwareBatteryReport(
            reportDate: reportDate,
            importedAt: Date(),
            cycleCount: cycleCount.map { Int(round($0)) },
            designCapacity: designCap.map { Int(round($0)) },
            nominalCapacity: nominalCap.map { Int(round($0)) },
            maxFcc: maxFcc.map { Int(round($0)) },
            appleHealthPct: appleHealth.map { round($0 * 10.0) / 10.0 },
            realHealthPct: realHealth,
            maxTempC: normalizeTempC(rawMaxTemp),
            minTempC: normalizeTempC(rawMinTemp),
            avgTempC: normalizeTempC(rawAvgTemp),
            maxVoltageV: normalizeVoltageV(rawMaxVolt),
            minVoltageV: normalizeVoltageV(rawMinVolt),
            operatingHours: rawOpTime.map { Int(round($0 / 60.0)) },
            highSocHours: rawHighSoc.map { Int(round($0 / 60.0)) },
            maxChargeCurrentMa: rawMaxChargeMa.map { abs(Int(round($0))) }
        )
    }

    static func sampleReport() -> HardwareBatteryReport {
        let json = """
        {
          "reportDate": "\(ChargeFormatters.dayKeyFormatter.string(from: Date()))",
          "last_value_CycleCount": 168,
          "last_value_DesignCapacity": 4685,
          "last_value_NominalChargeCapacity": 4542,
          "last_value_MaximumFCC": 4720,
          "last_value_MaximumCapacityPercent": 97,
          "last_value_MaximumTemperature": 41.2,
          "last_value_AverageTemperature": 29.8,
          "last_value_MinimumTemperature": 16.5,
          "last_value_MaximumPackVoltage": 4438,
          "last_value_MinimumPackVoltage": 3315,
          "last_value_TotalOperatingTime": 184200,
          "last_value_TimeAtHighSoc": 24600,
          "last_value_MaximumChargeCurrent": 5420
        }
        """
        return (try? parse(json)) ?? HardwareBatteryReport(
            reportDate: ChargeFormatters.dayKeyFormatter.string(from: Date()),
            importedAt: Date(),
            cycleCount: 168,
            designCapacity: 4685,
            nominalCapacity: 4542,
            maxFcc: 4720,
            appleHealthPct: 97,
            realHealthPct: 96.9,
            maxTempC: 41.2,
            minTempC: 16.5,
            avgTempC: 29.8,
            maxVoltageV: 4.438,
            minVoltageV: 3.315,
            operatingHours: 3070,
            highSocHours: 410,
            maxChargeCurrentMa: 5420
        )
    }
}
