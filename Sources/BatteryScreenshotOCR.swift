import Foundation
import ImageIO
import UIKit
import Vision

enum BatteryScreenshotOCRError: LocalizedError {
    case invalidImage
    case noAppsFound

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            return "无法读取所选截图"
        case .noAppsFound:
            return "未在截图中识别到应用耗电列表，请截取「设置 → 电池」下方的 App 耗电排行区域"
        }
    }
}

enum BatteryScreenshotOCR {
    private struct TextBox {
        let text: String
        let minX: CGFloat
        let maxX: CGFloat
        let minY: CGFloat
        let maxY: CGFloat
        var midY: CGFloat { (minY + maxY) * 0.5 }
    }

    private static let ignoredExactNames: Set<String> = [
        "电池", "设置", "返回", "电池电量", "活动", "电量", "充电",
        "过去24小时", "过去 24 小时", "过去10天", "过去 10 天",
        "最后充电至", "屏幕活跃", "屏幕关闭", "平均屏幕活跃", "平均屏幕关闭",
        "显示活动", "显示电池用量", "显示全部", "电池用量", "按App显示的电池用量",
        "各App电池用量", "各 App 电池用量", "App电池用量", "App 电池用量",
        "电池健康", "电池健康与充电", "低电量模式", "优化电池充电", "洞察与建议",
        "日", "一", "二", "三", "四", "五", "六", "今天", "昨天", "上午", "下午",
        "Battery", "Settings", "Battery Level", "Activity", "Last 24 Hours",
        "Last 10 Days", "Screen Active", "Screen Idle", "Show Activity",
        "Show Battery Usage", "BATTERY USAGE BY APP"
    ]

    static func parse(images: [UIImage]) async throws -> [AppBatteryItem] {
        var merged: [String: AppBatteryItem] = [:]
        var order: [String] = []

        for img in images {
            let parsed = (try? await parse(image: img)) ?? []
            for item in parsed {
                let key = normalizeAppKey(item.appName)
                if let existing = merged[key] {
                    let bestPct = max(existing.percent, item.percent)
                    let bestScreen = maxOptional(existing.screenMinutes, item.screenMinutes)
                    let bestBg = maxOptional(existing.backgroundMinutes, item.backgroundMinutes)
                    merged[key] = AppBatteryItem(
                        id: existing.id,
                        appName: existing.appName.count >= item.appName.count ? existing.appName : item.appName,
                        percent: bestPct,
                        screenMinutes: bestScreen,
                        backgroundMinutes: bestBg
                    )
                } else {
                    merged[key] = item
                    order.append(key)
                }
            }
        }

        let result = order.compactMap { merged[$0] }
            .sorted { a, b in
                if a.percent != b.percent { return a.percent > b.percent }
                return (a.screenMinutes ?? 0) > (b.screenMinutes ?? 0)
            }

        guard !result.isEmpty else {
            throw BatteryScreenshotOCRError.noAppsFound
        }
        return result
    }

    static func parse(image: UIImage) async throws -> [AppBatteryItem] {
        guard let cgImg = makeCGImage(from: image) else {
            throw BatteryScreenshotOCRError.invalidImage
        }
        let orientation = cgImageOrientation(from: image.imageOrientation)

        let boxes: [TextBox] = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { req, err in
                    if let err {
                        continuation.resume(throwing: err)
                        return
                    }
                    let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                    let parsedBoxes: [TextBox] = obs.compactMap { o in
                        guard let top = o.topCandidates(1).first else { return nil }
                        let str = top.string.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !str.isEmpty else { return nil }
                        let b = o.boundingBox
                        return TextBox(text: str, minX: b.minX, maxX: b.maxX, minY: b.minY, maxY: b.maxY)
                    }
                    continuation.resume(returning: parsedBoxes)
                }
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
                request.usesLanguageCorrection = true

                let handler = VNImageRequestHandler(cgImage: cgImg, orientation: orientation, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }

        let items = extractAppItems(from: boxes)
        guard !items.isEmpty else {
            throw BatteryScreenshotOCRError.noAppsFound
        }
        return items
    }

    private static func extractAppItems(from rawBoxes: [TextBox]) -> [AppBatteryItem] {
        // 去掉顶部状态栏与底部小白条区域
        let boxes = rawBoxes.filter { $0.midY < 0.94 && $0.midY > 0.025 }

        // 如果图中存在“按App显示的电池用量 / 显示活动 / 显示电池用量”锚点，记录其纵坐标以跳过上方图表区域
        var listCeilingY: CGFloat = 0.94
        for b in boxes {
            let t = b.text.replacingOccurrences(of: " ", with: "")
            if t.contains("电池用量") || t.contains("显示活动") || t.contains("显示电池用量") || t.lowercased().contains("batteryusagebyapp") {
                listCeilingY = min(listCeilingY, b.minY + 0.01)
            }
        }

        var results: [AppBatteryItem] = []
        var usedKeys: Set<String> = []

        // 1. 优先通过右侧独立百分比列进行行匹配（最精准）
        let pctBoxes = boxes.filter { box in
            guard box.midY <= listCeilingY + 0.02 else { return false }
            guard box.minX >= 0.62 else { return false }
            return parseStandalonePercent(box.text) != nil
        }.sorted { $0.midY > $1.midY }

        for pctBox in pctBoxes {
            guard let pct = parseStandalonePercent(pctBox.text) else { continue }

            // 找同一行左侧的应用名文本框
            let sameRowLeft = boxes.filter { b in
                b.maxX < pctBox.minX + 0.02 &&
                b.minX < 0.62 &&
                abs(b.midY - pctBox.midY) < 0.030
            }.sorted { $0.minX < $1.minX }

            let candidateName = cleanAppName(sameRowLeft.map(\.text).joined(separator: " "))
            guard isValidAppName(candidateName) else { continue }

            // 找正下方紧邻的亮屏 / 后台活动时长行
            let belowBoxes = boxes.filter { b in
                let dy = pctBox.midY - b.midY
                return dy > 0.012 && dy < 0.062 && b.minX < 0.78 && b.maxX > 0.08
            }.sorted { a, b in
                if abs(a.midY - b.midY) < 0.012 { return a.minX < b.minX }
                return a.midY > b.midY
            }

            let detailText = belowBoxes.map(\.text).joined(separator: " ")
            let (screenMin, bgMin) = parseUsageMinutes(detailText)

            let key = normalizeAppKey(candidateName)
            if !usedKeys.contains(key) {
                usedKeys.insert(key)
                results.append(AppBatteryItem(
                    appName: candidateName,
                    percent: pct,
                    screenMinutes: screenMin,
                    backgroundMinutes: bgMin
                ))
            }
        }

        // 2. 兜底匹配：单行合并识别成 "微信 38%" 的情形
        if results.isEmpty {
            let regex = try? NSRegularExpression(pattern: "^(.{1,26}?)\\s+<?(\\d{1,3})%$")
            for b in boxes.sorted(by: { $0.midY > $1.midY }) {
                guard b.midY <= listCeilingY + 0.02 else { continue }
                let str = b.text
                let range = NSRange(str.startIndex..<str.endIndex, in: str)
                guard let m = regex?.firstMatch(in: str, range: range),
                      let r1 = Range(m.range(at: 1), in: str),
                      let r2 = Range(m.range(at: 2), in: str),
                      let pct = Int(str[r2]), pct >= 1, pct <= 100 else { continue }
                let name = cleanAppName(String(str[r1]))
                guard isValidAppName(name) else { continue }
                let key = normalizeAppKey(name)
                if !usedKeys.contains(key) {
                    usedKeys.insert(key)
                    results.append(AppBatteryItem(appName: name, percent: pct, screenMinutes: nil, backgroundMinutes: nil))
                }
            }
        }

        return results.sorted { $0.percent > $1.percent }
    }

    private static func parseStandalonePercent(_ text: String) -> Int? {
        let t = text.replacingOccurrences(of: " ", with: "")
        if t == "<1%" || t == "＜1%" { return 1 }
        guard t.hasSuffix("%") else { return nil }
        let numStr = String(t.dropLast())
        guard let v = Int(numStr), v >= 1, v <= 100 else { return nil }
        return v
    }

    private static func cleanAppName(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // 去掉列表行首可能误识别的小图标字符或符号
        let trimChars = CharacterSet(charactersIn: "·•●○▪▫>-_|/\\[]()（） ")
        s = s.trimmingCharacters(in: trimChars)
        // 去掉末尾误带入的“—”或时长片段
        if let idx = s.range(of: "屏幕使用") {
            s = String(s[..<idx.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }

    private static func isValidAppName(_ name: String) -> Bool {
        guard name.count >= 1, name.count <= 32 else { return false }
        if ignoredExactNames.contains(name) { return false }
        let noSpace = name.replacingOccurrences(of: " ", with: "")
        if ignoredExactNames.contains(noSpace) { return false }
        // 跳过纯数字、纯时间、纯百分比或带典型系统抬头词汇的行
        if Double(noSpace) != nil { return false }
        if noSpace.hasSuffix("%") || noSpace.contains("小时前") || noSpace.contains("最后充电") { return false }
        if noSpace.hasPrefix("屏幕使用") || noSpace.hasPrefix("屏幕活跃") || noSpace.hasPrefix("后台") { return false }
        if noSpace.contains("电池用量") || noSpace.contains("显示活动") || noSpace.contains("平均屏幕") { return false }
        if noSpace.range(of: "^\\d{1,2}[:：]\\d{2}$", options: .regularExpression) != nil { return false }
        return true
    }

    private static func parseUsageMinutes(_ text: String) -> (screen: Int?, bg: Int?) {
        let cleaned = text.replacingOccurrences(of: " ", with: "")
        var screenMin: Int? = nil
        var bgMin: Int? = nil

        // 中文格式：屏幕使用2小时15分钟 / 屏幕使用48分钟 / 亮屏1小时20分
        if let m = matchMinutes(in: cleaned, prefixPattern: "(?:屏幕使用|屏幕活跃|亮屏|已使用|前台)") {
            screenMin = m
        }
        // 后台格式：后台18分钟 / 后台活动1小时5分钟 / 后台1分钟
        if let m = matchMinutes(in: cleaned, prefixPattern: "(?:后台活动|后台)") {
            bgMin = m
        }

        // 英文兜底：2h 15m on screen / 18m background
        if screenMin == nil, let m = matchEnglishMinutes(in: text.lowercased(), suffixPattern: "on\\s*screen") {
            screenMin = m
        }
        if bgMin == nil, let m = matchEnglishMinutes(in: text.lowercased(), suffixPattern: "background") {
            bgMin = m
        }
        return (screenMin, bgMin)
    }

    private static func matchMinutes(in text: String, prefixPattern: String) -> Int? {
        let p = "\(prefixPattern)(?:(\\d+)\\s*(?:小时|时))?(?:(\\d+)\\s*(?:分钟|分))?"
        guard let regex = try? NSRegularExpression(pattern: p) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = regex.firstMatch(in: text, range: range) else { return nil }
        let hrs: Int = {
            guard m.range(at: 1).location != NSNotFound, let r = Range(m.range(at: 1), in: text) else { return 0 }
            return Int(text[r]) ?? 0
        }()
        let mins: Int = {
            guard m.range(at: 2).location != NSNotFound, let r = Range(m.range(at: 2), in: text) else { return 0 }
            return Int(text[r]) ?? 0
        }()
        let total = hrs * 60 + mins
        return total > 0 ? total : nil
    }

    private static func matchEnglishMinutes(in text: String, suffixPattern: String) -> Int? {
        let p = "(?:(\\d+)\\s*h)?\\s*(?:(\\d+)\\s*m)?\\s*\(suffixPattern)"
        guard let regex = try? NSRegularExpression(pattern: p) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = regex.firstMatch(in: text, range: range) else { return nil }
        let hrs: Int = {
            guard m.range(at: 1).location != NSNotFound, let r = Range(m.range(at: 1), in: text) else { return 0 }
            return Int(text[r]) ?? 0
        }()
        let mins: Int = {
            guard m.range(at: 2).location != NSNotFound, let r = Range(m.range(at: 2), in: text) else { return 0 }
            return Int(text[r]) ?? 0
        }()
        let total = hrs * 60 + mins
        return total > 0 ? total : nil
    }

    private static func normalizeAppKey(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: " ", with: "")
    }

    private static func maxOptional(_ a: Int?, _ b: Int?) -> Int? {
        switch (a, b) {
        case let (x?, y?): return max(x, y)
        case let (x?, nil): return x
        case let (nil, y?): return y
        case (nil, nil): return nil
        }
    }

    private static func makeCGImage(from image: UIImage) -> CGImage? {
        if let cg = image.cgImage { return cg }
        let renderer = UIGraphicsImageRenderer(size: image.size)
        let rendered = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
        return rendered.cgImage
    }

    private static func cgImageOrientation(from ui: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch ui {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
