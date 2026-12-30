import Foundation

/// 压力分析区的纯聚合（原创实现，借鉴同类 App 的分析信息架构，
/// 不复制其算法与视觉资产）。
///
/// 口径：
/// - 输入是日级趋势点（`TrendPoint`）与小时输入（`StressHourInput`），
///   全部来自已有真实记录；缺失日不补零、不插值。
/// - 中位数/高低点/分布只描述记录本身；「哪天最累」是相对说法：
///   HRV 取星期中位数最低的一天、静息心率取最高的一天，
///   样本不足（该星期几少于 2 天）不下结论。
/// - 压力本身仍是生理负荷信号估算（见 `StressCalculator`），
///   本文件不产生新的压力分数。
public enum StressAnalysisRange: String, CaseIterable, Sendable {
    case week = "周"
    case month = "月"
    case year = "年"

    public var days: Int {
        switch self {
        case .week: return 7
        case .month: return 30
        case .year: return 365
        }
    }
}

public struct StressAnalysisSummary: Sendable {
    public struct Extreme: Sendable {
        public let value: Double
        public let date: Date
    }

    public struct WeekdayMedian: Sendable {
        /// 1 = 周一 … 7 = 周日。
        public let weekday: Int
        public let median: Double?
        public let recordedDays: Int
        public var name: String { StressAnalysis.weekdayName(weekday) }
    }

    public let range: StressAnalysisRange
    public let recordedDays: Int
    public let median: Double?
    public let lowest: Extreme?
    public let highest: Extreme?
    /// 四分位分布：P25 / P75，样本少于 4 天为 nil。
    public let lowerQuartile: Double?
    public let upperQuartile: Double?
    public let weekdays: [WeekdayMedian]
    /// 窗口内有记录的自然日（startOfDay），供记录日历打点。
    public let recordedDates: [Date]

    public var isEmpty: Bool { recordedDays == 0 }
}

public struct StressHourBucket: Sendable {
    /// 0 = 凌晨 0–5 时，1 = 上午 6–11 时，2 = 下午 12–17 时，3 = 晚上 18–23 时。
    public let index: Int
    public let name: String
    public let heartRateMedian: Double?
    public let hrvMedian: Double?
    public let sampleHours: Int
}

public enum StressAnalysis {
    public static func weekdayName(_ weekday: Int) -> String {
        switch weekday {
        case 1: return "周一"
        case 2: return "周二"
        case 3: return "周三"
        case 4: return "周四"
        case 5: return "周五"
        case 6: return "周六"
        case 7: return "周日"
        default: return "—"
        }
    }

    /// 窗口：含今天在内的最近 `range.days` 个自然日；未来点排除。
    public static func summarize(
        points: [TrendPoint], range: StressAnalysisRange,
        now: Date, calendar: Calendar = .current
    ) -> StressAnalysisSummary {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(range.days - 1), to: today) ?? today
        // 同一天多点取中位数，避免单日多样本把统计带偏。
        var byDay: [Date: [Double]] = [:]
        for point in points where point.value.isFinite {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day >= start && day <= today else { continue }
            byDay[day, default: []].append(point.value)
        }
        let daily: [(date: Date, value: Double)] = byDay
            .map { (date: $0.key, value: median($0.value) ?? 0) }
            .sorted { $0.date < $1.date }
        let values = daily.map(\.value)

        var weekdayValues: [Int: [Double]] = [:]
        for entry in daily {
            // Calendar weekday: 1 = 周日 … 7 = 周六，转成 1 = 周一 … 7 = 周日。
            let raw = calendar.component(.weekday, from: entry.date)
            let weekday = raw == 1 ? 7 : raw - 1
            weekdayValues[weekday, default: []].append(entry.value)
        }
        let weekdays = (1...7).map { weekday in
            StressAnalysisSummary.WeekdayMedian(
                weekday: weekday,
                median: median(weekdayValues[weekday] ?? []),
                recordedDays: weekdayValues[weekday]?.count ?? 0
            )
        }

        return StressAnalysisSummary(
            range: range,
            recordedDays: daily.count,
            median: median(values),
            lowest: daily.min(by: { $0.value < $1.value })
                .map { StressAnalysisSummary.Extreme(value: $0.value, date: $0.date) },
            highest: daily.max(by: { $0.value < $1.value })
                .map { StressAnalysisSummary.Extreme(value: $0.value, date: $0.date) },
            lowerQuartile: values.count >= 4 ? percentile(values, 0.25) : nil,
            upperQuartile: values.count >= 4 ? percentile(values, 0.75) : nil,
            weekdays: weekdays,
            recordedDates: daily.map(\.date)
        )
    }

    /// 「一周哪天最累」的相对结论。`lowerIsTired` 为 true 时（HRV）
    /// 取中位数最低的星期几，为 false 时（静息心率）取最高。
    /// 每个候选星期几至少 2 天记录，且至少两个星期几可比，否则 nil。
    public static func mostTiredWeekday(
        _ summary: StressAnalysisSummary, lowerIsTired: Bool
    ) -> StressAnalysisSummary.WeekdayMedian? {
        let candidates = summary.weekdays.filter { $0.recordedDays >= 2 && $0.median != nil }
        guard candidates.count >= 2 else { return nil }
        return lowerIsTired
            ? candidates.min(by: { ($0.median ?? 0) < ($1.median ?? 0) })
            : candidates.max(by: { ($0.median ?? 0) < ($1.median ?? 0) })
    }

    /// 时段聚合：把小时输入按凌晨/上午/下午/晚上四段取中位数。
    /// 无样本的时段中位数为 nil、sampleHours 为 0，不补零。
    public static func hourBuckets(
        hours: [StressHourInput], calendar: Calendar = .current
    ) -> [StressHourBucket] {
        let names = ["凌晨", "上午", "下午", "晚上"]
        return (0..<4).map { index in
            let inBucket = hours.filter {
                calendar.component(.hour, from: $0.hourStart) / 6 == index
            }
            let heartRates = inBucket.compactMap(\.heartRateMedian).filter { $0.isFinite }
            let hrvs = inBucket.compactMap(\.hrvMedian).filter { $0.isFinite }
            return StressHourBucket(
                index: index, name: names[index],
                heartRateMedian: median(heartRates),
                hrvMedian: median(hrvs),
                sampleHours: max(heartRates.count, hrvs.count)
            )
        }
    }

    /// 导出文本：只写已有统计与口径说明，缺失明示，不作诊断。
    public static func exportText(
        metricName: String, unit: String,
        summary: StressAnalysisSummary, buckets: [StressHourBucket],
        lowerIsTired: Bool
    ) -> String {
        var lines = ["压力分析 · \(metricName)（近\(summary.range.days)天）"]
        lines.append("有记录 \(summary.recordedDays) 天，缺失日不补零。")
        if let median = summary.median {
            lines.append("中位数 \(format(median)) \(unit)。")
        } else {
            lines.append("暂无足够记录计算中位数。")
        }
        if let low = summary.lowest, let high = summary.highest {
            lines.append("最低 \(format(low.value)) \(unit)，最高 \(format(high.value)) \(unit)。")
        }
        if let tired = mostTiredWeekday(summary, lowerIsTired: lowerIsTired),
           let value = tired.median {
            lines.append("一周里\(tired.name)相对最累（\(metricName)中位数 \(format(value)) \(unit)，\(tired.recordedDays) 天记录）。")
        }
        for bucket in buckets where bucket.sampleHours > 0 {
            var parts: [String] = []
            if let hr = bucket.heartRateMedian { parts.append("心率中位数 \(format(hr)) 次/分") }
            if let hrv = bucket.hrvMedian { parts.append("HRV 中位数 \(format(hrv)) 毫秒") }
            if parts.isEmpty == false {
                lines.append("\(bucket.name)：\(parts.joined(separator: "，"))。")
            }
        }
        lines.append("压力为生理负荷信号估算，依据 HRV、静息心率、静息时段心率与呼吸频率相对个人基线的变化，不是压力诊断。")
        return lines.joined(separator: "\n")
    }

    static func median(_ values: [Double]) -> Double? {
        let sorted = values.filter { $0.isFinite }.sorted()
        guard sorted.isEmpty == false else { return nil }
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    static func percentile(_ values: [Double], _ fraction: Double) -> Double? {
        let sorted = values.filter { $0.isFinite }.sorted()
        guard sorted.isEmpty == false else { return nil }
        let rank = fraction * Double(sorted.count - 1)
        let lower = Int(rank.rounded(.down))
        let upper = min(lower + 1, sorted.count - 1)
        let weight = rank - Double(lower)
        return sorted[lower] * (1 - weight) + sorted[upper] * weight
    }

    private static func format(_ value: Double) -> String {
        value == value.rounded()
            ? String(format: "%.0f", value)
            : String(format: "%.1f", value)
    }
}
