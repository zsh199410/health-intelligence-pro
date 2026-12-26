import Foundation

/// Build 123 线A：今日页十期纯逻辑（步数年度 + 能量年度）。
/// 年度口径同 Build 120：上一完整自然年 + 本年至今（单列、
/// 本年还没过完不与整年比，两年不直接比多少），逐年拆年内
/// 第 1–4 季度日中位数。步数与活动能量均为每日累计量，同日
/// 多点取最大值，只算完整日（今天未过完不进，未来单列
/// 排除）；步数/能量趋势扩载至近 800 天以完整覆盖上一自然
/// 年，窗口外单列。与九期季度区别：本期看逐年走向与年内
/// 逐季构成。逐年与年内逐季差多与天气、作息、佩戴和是否
/// 带手机有关，不证明身体变化、不代表活动够不够；无记录
/// 不填零、不等于没活动，只和自己的历史比，不打健康分。
public enum TodayDeepeningPhase10 {

    // MARK: - 步数年度（年内四季拆分）

    public struct StepsYear: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentYear: Bool
        public let recordedDays: Int
        public let medianDailySteps: Double?
        public let quarterMedianSteps: [Double?]
        public var id: Int { index }
        public var lineText: String {
            guard let medianDailySteps else {
                return "\(label)：没有步数记录（不填零，也不等于没活动）"
            }
            var text = "\(label)：有记录 \(recordedDays) 天 · 日中位数 \(formatNumber(medianDailySteps)) 步"
            let names = ["第1季度", "第2季度", "第3季度", "第4季度"]
            let parts = zip(names, quarterMedianSteps).compactMap { name, value in
                value.map { "\(name) \(formatNumber($0))" }
            }
            if !parts.isEmpty {
                text += "（" + parts.joined(separator: "、") + "）"
            }
            return text
        }
    }

    public struct StepsAnnualCalendar: Equatable, Sendable {
        /// 由旧到新 2 年：上一完整自然年 + 本年至今。
        public let years: [StepsYear]
        public let yearsWithData: Int
        public let outsideWindowDays: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 步数上一完整自然年 + 本年至今逐年日中位数与年内四季
    /// 拆分；本年还没过完，两年不直接比多少。
    public static func stepsAnnualCalendar(points: [TrendPoint],
                                           now: Date,
                                           calendar: Calendar)
        -> StepsAnnualCalendar {
        let daily = annualDaily(points: points, now: now, calendar: calendar)
        var years: [StepsYear] = []
        for index in 0..<2 {
            let year = yearValues(daily, index: index, calendar: calendar)
            years.append(StepsYear(
                index: index, label: year.label,
                isCurrentYear: index == 1,
                recordedDays: year.values.count,
                medianDailySteps: median(year.values),
                quarterMedianSteps: year.quarters.map(median)))
        }
        let yearsWithData = years.filter { $0.recordedDays > 0 }.count
        var summary: String
        if yearsWithData > 0 {
            summary = "步数年度：本年至今只含截至昨日的完整日、本年还没过完，单独列出不与整年比，两年不直接比多少。"
        } else {
            summary = "步数年度：上一年与本年至今没有可读取的完整日步数记录，年度无从对照。没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "逐年与年内逐季差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够。"
        summary += exclusions(daily)
        return StepsAnnualCalendar(
            years: years, yearsWithData: yearsWithData,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 能量年度（年内四季拆分）

    public struct EnergyYear: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentYear: Bool
        public let recordedDays: Int
        public let medianDailyKcal: Double?
        public let quarterMedianKcal: [Double?]
        public var id: Int { index }
        public var lineText: String {
            guard let medianDailyKcal else {
                return "\(label)：没有活动能量记录（不填零，也不等于没活动）"
            }
            var text = "\(label)：有记录 \(recordedDays) 天 · 日中位数 \(formatNumber(medianDailyKcal)) 千卡"
            let names = ["第1季度", "第2季度", "第3季度", "第4季度"]
            let parts = zip(names, quarterMedianKcal).compactMap { name, value in
                value.map { "\(name) \(formatNumber($0))" }
            }
            if !parts.isEmpty {
                text += "（" + parts.joined(separator: "、") + "）"
            }
            return text
        }
    }

    public struct EnergyAnnualCalendar: Equatable, Sendable {
        public let years: [EnergyYear]
        public let yearsWithData: Int
        public let outsideWindowDays: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 活动能量上一完整自然年 + 本年至今逐年日中位数与年内
    /// 四季拆分；本年还没过完，两年不直接比多少。
    public static func energyAnnualCalendar(points: [TrendPoint],
                                            now: Date,
                                            calendar: Calendar)
        -> EnergyAnnualCalendar {
        let daily = annualDaily(points: points, now: now, calendar: calendar)
        var years: [EnergyYear] = []
        for index in 0..<2 {
            let year = yearValues(daily, index: index, calendar: calendar)
            years.append(EnergyYear(
                index: index, label: year.label,
                isCurrentYear: index == 1,
                recordedDays: year.values.count,
                medianDailyKcal: median(year.values),
                quarterMedianKcal: year.quarters.map(median)))
        }
        let yearsWithData = years.filter { $0.recordedDays > 0 }.count
        var summary: String
        if yearsWithData > 0 {
            summary = "能量年度：本年至今只含截至昨日的完整日、本年还没过完，单独列出不与整年比，两年不直接比多少。"
        } else {
            summary = "能量年度：上一年与本年至今没有可读取的完整日活动能量记录，年度无从对照。没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "逐年与年内逐季差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够。"
        summary += exclusions(daily)
        return EnergyAnnualCalendar(
            years: years, yearsWithData: yearsWithData,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 内部

    private struct AnnualDaily {
        let byDay: [Date: Double]
        let currentYearStart: Date
        let outsideWindowDays: Int
        let todayExcluded: Int
        let futureExcluded: Int
    }

    /// 每日累计量取同日最大值，只算完整日；今天、未来与
    /// 两年窗口外分别计数，负值与非有限值不计。
    private static func annualDaily(points: [TrendPoint],
                                    now: Date,
                                    calendar: Calendar) -> AnnualDaily {
        let todayStart = calendar.startOfDay(for: now)
        let year = calendar.component(.year, from: todayStart)
        let currentYearStart = calendar.date(
            from: DateComponents(year: year, month: 1, day: 1)) ?? todayStart
        let windowStart = calendar.date(byAdding: .year, value: -1,
                                        to: currentYearStart) ?? todayStart
        var byDay: [Date: Double] = [:]
        var todayExcluded = 0
        var futureExcluded = 0
        for point in points where point.value.isFinite && point.value >= 0 {
            if point.recordedAt > now { futureExcluded += 1; continue }
            let day = calendar.startOfDay(for: point.recordedAt)
            if day >= todayStart { todayExcluded += 1; continue }
            byDay[day] = max(byDay[day] ?? 0, point.value)
        }
        var outside = 0
        for day in Array(byDay.keys) where day < windowStart {
            byDay.removeValue(forKey: day)
            outside += 1
        }
        return AnnualDaily(byDay: byDay,
                           currentYearStart: currentYearStart,
                           outsideWindowDays: outside,
                           todayExcluded: todayExcluded,
                           futureExcluded: futureExcluded)
    }

    /// index 0 为上一完整自然年，1 为本年至今；
    /// quarters 为年内第 1–4 季度日值组。
    private static func yearValues(_ daily: AnnualDaily, index: Int,
                                   calendar: Calendar)
        -> (label: String, values: [Double], quarters: [[Double]]) {
        guard let start = calendar.date(byAdding: .year, value: index - 1,
                                        to: daily.currentYearStart),
              let end = calendar.date(byAdding: .year, value: 1, to: start)
        else { return ("", [], [[], [], [], []]) }
        var values: [Double] = []
        var quarters: [[Double]] = [[], [], [], []]
        for (day, value) in daily.byDay where day >= start && day < end {
            values.append(value)
            let month = calendar.component(.month, from: day)
            quarters[(month - 1) / 3].append(value)
        }
        let year = calendar.component(.year, from: start)
        let label = index == 1 ? "本年至今（\(year)年）" : "\(year)年"
        return (label, values, quarters)
    }

    private static func exclusions(_ daily: AnnualDaily) -> String {
        var text = ""
        if daily.outsideWindowDays > 0 {
            text += "\(daily.outsideWindowDays) 天在窗口外，未计入年度。"
        }
        if daily.todayExcluded > 0 {
            text += "今天未过完，\(daily.todayExcluded) 条记录未计入。"
        }
        if daily.futureExcluded > 0 {
            text += "\(daily.futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    private static func median(_ values: [Double]) -> Double? {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    static func formatNumber(_ value: Double) -> String {
        if value == value.rounded() && abs(value) < 1_000_000 {
            return String(Int(value))
        }
        return String(format: "%.0f", value)
    }
}
