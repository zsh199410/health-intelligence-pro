import Foundation

/// Build 118 线A：今日页九期纯逻辑（步数季度 + 能量季度）。
/// 口径：步数与活动能量均为每日累计量，同日多点取最大值，
/// 只算完整日（今天未过完不进，未来单列排除）；季度为
/// 3 个完整自然季度 + 本季度至今（只含截至昨日的完整日，
/// 不与整季比），逐季拆季内首月/次月/末月日中位数，最近
/// 一个完整季度与上一个完整季度逐日合并中位数对照（各满
/// 20 天）。只列 3 个完整季度：步数/能量趋势只读近 400 天，
/// 再早的完整季度落在读窗外会低估，不硬凑。与八期月历
/// 区别：本期看逐季走向与季内逐月构成。逐季差多与天气、
/// 作息、佩戴和是否带手机有关，不证明身体变化、不代表活动
/// 够不够；无记录不填零、不等于没活动，只和自己的历史比，
/// 不打健康分。窗口外单列。
public enum TodayDeepeningPhase9 {

    // MARK: - 步数季度（季内三月拆分）

    public struct StepsQuarter: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentQuarter: Bool
        public let recordedDays: Int
        public let medianDailySteps: Double?
        public let monthMedianSteps: [Double?]
        public var id: Int { index }
        public var lineText: String {
            guard let medianDailySteps else {
                return "\(label)：没有步数记录（不填零，也不等于没活动）"
            }
            var text = "\(label)：有记录 \(recordedDays) 天 · 日中位数 \(formatNumber(medianDailySteps)) 步"
            let names = ["首月", "次月", "末月"]
            let parts = zip(names, monthMedianSteps).compactMap { name, value in
                value.map { "\(name) \(formatNumber($0))" }
            }
            if parts.count == 3 {
                text += "（" + parts.joined(separator: "、") + "）"
            }
            return text
        }
    }

    public struct StepsQuarterlyCalendar: Equatable, Sendable {
        /// 由旧到新 4 个季度：3 个完整季度 + 本季度至今。
        public let quarters: [StepsQuarter]
        public let quartersWithData: Int
        /// 最近 / 上一个完整季度合并日中位数；各满 20 天才给。
        public let recentMedianSteps: Double?
        public let priorMedianSteps: Double?
        public let outsideWindowDays: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 步数 3 个完整季度 + 本季度至今逐季日中位数与季内三月
    /// 拆分；最近季 vs 上季各满 20 天才对照，差不足 500 步
    /// 说基本接近。本季度至今只含截至昨日完整日、不与整季比。
    public static func stepsQuarterlyCalendar(points: [TrendPoint],
                                              now: Date,
                                              calendar: Calendar)
        -> StepsQuarterlyCalendar {
        let daily = quarterlyDaily(points: points, now: now, calendar: calendar)
        var quarters: [StepsQuarter] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<4 {
            let quarter = quarterValues(daily, index: index, calendar: calendar)
            if index == 1 { prior = quarter.values }
            else if index == 2 { recent = quarter.values }
            quarters.append(StepsQuarter(
                index: index, label: quarter.label,
                isCurrentQuarter: index == 3,
                recordedDays: quarter.values.count,
                medianDailySteps: median(quarter.values),
                monthMedianSteps: quarter.months.map(median)))
        }
        let enough = recent.count >= 20 && prior.count >= 20
        let recentMedian = enough ? median(recent) : nil
        let priorMedian = enough ? median(prior) : nil
        let quartersWithData = quarters.filter { $0.recordedDays > 0 }.count

        var summary: String
        if let recentMedian, let priorMedian {
            let diff = recentMedian - priorMedian
            summary = "步数季度：最近一个完整季度日中位数 \(formatNumber(recentMedian)) 步，上一个完整季度 \(formatNumber(priorMedian)) 步"
            if abs(diff) < 500 {
                summary += "，基本接近（差 \(formatNumber(diff)) 步）"
            } else if diff > 0 {
                summary += "，高约 \(formatNumber(diff)) 步"
            } else {
                summary += "，低约 \(formatNumber(-diff)) 步"
            }
            summary += "。"
        } else if quartersWithData > 0 {
            summary = "步数季度：最近一个完整季度与上一个完整季度各满 20 天记录才对照，目前还不够，先逐季看。"
        } else {
            summary = "步数季度：最近 4 个季度没有可读取的完整日步数记录，季度无从对照。没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "本季度至今只含截至昨日的完整日、不与整季比；逐季与季内逐月差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够。"
        summary += exclusions(daily)
        return StepsQuarterlyCalendar(
            quarters: quarters, quartersWithData: quartersWithData,
            recentMedianSteps: recentMedian,
            priorMedianSteps: priorMedian,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 能量季度（季内三月拆分）

    public struct EnergyQuarter: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentQuarter: Bool
        public let recordedDays: Int
        public let medianDailyKcal: Double?
        public let monthMedianKcal: [Double?]
        public var id: Int { index }
        public var lineText: String {
            guard let medianDailyKcal else {
                return "\(label)：没有活动能量记录（不填零，也不等于没活动）"
            }
            var text = "\(label)：有记录 \(recordedDays) 天 · 日中位数 \(formatNumber(medianDailyKcal)) 千卡"
            let names = ["首月", "次月", "末月"]
            let parts = zip(names, monthMedianKcal).compactMap { name, value in
                value.map { "\(name) \(formatNumber($0))" }
            }
            if parts.count == 3 {
                text += "（" + parts.joined(separator: "、") + "）"
            }
            return text
        }
    }

    public struct EnergyQuarterlyCalendar: Equatable, Sendable {
        public let quarters: [EnergyQuarter]
        public let quartersWithData: Int
        public let recentMedianKcal: Double?
        public let priorMedianKcal: Double?
        public let outsideWindowDays: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 活动能量 3 个完整季度 + 本季度至今逐季日中位数与季内
    /// 三月拆分；最近季 vs 上季各满 20 天才对照，差不足 10%
    /// 说基本接近。本季度至今不与整季比。
    public static func energyQuarterlyCalendar(points: [TrendPoint],
                                               now: Date,
                                               calendar: Calendar)
        -> EnergyQuarterlyCalendar {
        let daily = quarterlyDaily(points: points, now: now, calendar: calendar)
        var quarters: [EnergyQuarter] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<4 {
            let quarter = quarterValues(daily, index: index, calendar: calendar)
            if index == 1 { prior = quarter.values }
            else if index == 2 { recent = quarter.values }
            quarters.append(EnergyQuarter(
                index: index, label: quarter.label,
                isCurrentQuarter: index == 3,
                recordedDays: quarter.values.count,
                medianDailyKcal: median(quarter.values),
                monthMedianKcal: quarter.months.map(median)))
        }
        let enough = recent.count >= 20 && prior.count >= 20
        let recentMedian = enough ? median(recent) : nil
        let priorMedian = enough ? median(prior) : nil
        let quartersWithData = quarters.filter { $0.recordedDays > 0 }.count

        var summary: String
        if let recentMedian, let priorMedian, priorMedian > 0 {
            let pctValue = Int(((recentMedian - priorMedian)
                / priorMedian * 100).rounded())
            summary = "能量季度：最近一个完整季度日中位数 \(formatNumber(recentMedian)) 千卡，上一个完整季度 \(formatNumber(priorMedian)) 千卡"
            if abs(pctValue) < 10 {
                summary += "，基本接近（差约 \(pctValue)%）"
            } else if pctValue > 0 {
                summary += "，高约 \(pctValue)%"
            } else {
                summary += "，低约 \(-pctValue)%"
            }
            summary += "。"
        } else if let recentMedian, let priorMedian {
            // 上季中位数为 0 时百分比无从算，只报两个中位数。
            summary = "能量季度：最近一个完整季度日中位数 \(formatNumber(recentMedian)) 千卡，上一个完整季度 \(formatNumber(priorMedian)) 千卡，上季中位数为 0、百分比无从对照，先逐季看。"
        } else if quartersWithData > 0 {
            summary = "能量季度：最近一个完整季度与上一个完整季度各满 20 天记录才对照，目前还不够，先逐季看。"
        } else {
            summary = "能量季度：最近 4 个季度没有可读取的完整日活动能量记录，季度无从对照。没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "本季度至今只含截至昨日的完整日、不与整季比；逐季与季内逐月差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够。"
        summary += exclusions(daily)
        return EnergyQuarterlyCalendar(
            quarters: quarters, quartersWithData: quartersWithData,
            recentMedianKcal: recentMedian,
            priorMedianKcal: priorMedian,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 内部

    private struct QuarterlyDaily {
        let byDay: [Date: Double]
        let currentQuarterStart: Date
        let outsideWindowDays: Int
        let todayExcluded: Int
        let futureExcluded: Int
    }

    /// 每日累计量取同日最大值，只算完整日；今天、未来与
    /// 4 个季度窗口外分别计数，负值与非有限值不计。
    private static func quarterlyDaily(points: [TrendPoint],
                                       now: Date,
                                       calendar: Calendar) -> QuarterlyDaily {
        let todayStart = calendar.startOfDay(for: now)
        let parts = calendar.dateComponents([.year, .month], from: todayStart)
        let quarterFirstMonth = ((parts.month ?? 1) - 1) / 3 * 3 + 1
        let currentQuarterStart = calendar.date(
            from: DateComponents(year: parts.year, month: quarterFirstMonth,
                                 day: 1)) ?? todayStart
        let windowStart = calendar.date(byAdding: .month, value: -9,
                                        to: currentQuarterStart) ?? todayStart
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
        return QuarterlyDaily(byDay: byDay,
                              currentQuarterStart: currentQuarterStart,
                              outsideWindowDays: outside,
                              todayExcluded: todayExcluded,
                              futureExcluded: futureExcluded)
    }

    /// index 0...2 为 3 个完整季度（旧→新），3 为本季度至今；
    /// months 为季内首月/次月/末月的日值组。
    private static func quarterValues(_ daily: QuarterlyDaily, index: Int,
                                      calendar: Calendar)
        -> (label: String, values: [Double], months: [[Double]]) {
        guard let start = calendar.date(byAdding: .month,
                                        value: (index - 3) * 3,
                                        to: daily.currentQuarterStart),
              let end = calendar.date(byAdding: .month, value: 3, to: start)
        else { return ("", [], [[], [], []]) }
        var values: [Double] = []
        var months: [[Double]] = [[], [], []]
        for (day, value) in daily.byDay where day >= start && day < end {
            values.append(value)
            let monthOffset = calendar.dateComponents([.month], from: start,
                                                      to: day).month ?? 0
            if (0..<3).contains(monthOffset) { months[monthOffset].append(value) }
        }
        let parts = calendar.dateComponents([.year, .month], from: start)
        let quarter = ((parts.month ?? 1) - 1) / 3 + 1
        let base = "\(parts.year ?? 0)年第\(quarter)季度"
        let label = index == 3 ? "本季度至今（\(base)）" : base
        return (label, values, months)
    }

    private static func exclusions(_ daily: QuarterlyDaily) -> String {
        var text = ""
        if daily.outsideWindowDays > 0 {
            text += "\(daily.outsideWindowDays) 天在窗口外，未计入季度。"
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
