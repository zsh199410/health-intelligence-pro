import Foundation

/// Build 113 线A：今日页八期纯逻辑（步数月历 + 能量月历）。
/// 口径：步数与活动能量均为每日累计量，同日多点取最大值，
/// 只算完整日（今天未过完不进，未来单列排除）；月历为
/// 6 个完整自然月 + 本月至今（只含截至昨日的完整日，不与
/// 整月比），逐月拆上半月（1–15 日）与下半月（16 日至
/// 月末）日中位数，近 3 个完整月与此前 3 个完整月逐日合并
/// 中位数对照（各满 12 天）。与七期周历区别：本期看逐月
/// 走向与月内前后半段。逐月差多与天气、作息、佩戴和是否
/// 带手机有关，不证明身体变化、不代表活动够不够；无记录
/// 不填零、不等于没活动，只和自己的历史比，不打健康分。
/// 复用已扩载 400 天趋势，7 个月窗口外单列。
public enum TodayDeepeningPhase8 {

    // MARK: - 步数月历（上下半月拆分）

    public struct StepsMonth: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentMonth: Bool
        public let recordedDays: Int
        public let medianDailySteps: Double?
        public let firstHalfMedianSteps: Double?
        public let secondHalfMedianSteps: Double?
        public var id: Int { index }
        public var lineText: String {
            guard let medianDailySteps else {
                return "\(label)：没有步数记录（不填零，也不等于没活动）"
            }
            var text = "\(label)：有记录 \(recordedDays) 天 · 日中位数 \(formatNumber(medianDailySteps)) 步"
            if let firstHalfMedianSteps, let secondHalfMedianSteps {
                text += "（上半月 \(formatNumber(firstHalfMedianSteps))、下半月 \(formatNumber(secondHalfMedianSteps))）"
            }
            return text
        }
    }

    public struct StepsMonthlyCalendar: Equatable, Sendable {
        /// 由旧到新 7 个月：6 个完整月 + 本月至今。
        public let months: [StepsMonth]
        public let monthsWithData: Int
        /// 近 3 / 此前 3 个完整月合并日中位数；各满 12 天才给。
        public let recentMedianSteps: Double?
        public let priorMedianSteps: Double?
        public let outsideWindowDays: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 步数 6 个完整月 + 本月至今逐月日中位数与上下半月拆分；
    /// 近 3 vs 此前 3 个完整月各满 12 天才对照，差不足 500 步
    /// 说基本接近。本月至今只含截至昨日完整日、不与整月比。
    public static func stepsMonthlyCalendar(points: [TrendPoint],
                                            now: Date,
                                            calendar: Calendar)
        -> StepsMonthlyCalendar {
        let daily = monthlyDaily(points: points, now: now, calendar: calendar)
        var months: [StepsMonth] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<7 {
            let month = monthValues(daily, index: index, calendar: calendar)
            if index < 3 { prior += month.values }
            else if index < 6 { recent += month.values }
            months.append(StepsMonth(
                index: index, label: month.label,
                isCurrentMonth: index == 6,
                recordedDays: month.values.count,
                medianDailySteps: median(month.values),
                firstHalfMedianSteps: median(month.firstHalf),
                secondHalfMedianSteps: median(month.secondHalf)))
        }
        let enough = recent.count >= 12 && prior.count >= 12
        let recentMedian = enough ? median(recent) : nil
        let priorMedian = enough ? median(prior) : nil
        let monthsWithData = months.filter { $0.recordedDays > 0 }.count

        var summary: String
        if let recentMedian, let priorMedian {
            let diff = recentMedian - priorMedian
            summary = "步数月历：近 3 个完整月日中位数 \(formatNumber(recentMedian)) 步，此前 3 个完整月 \(formatNumber(priorMedian)) 步"
            if abs(diff) < 500 {
                summary += "，基本接近（差 \(formatNumber(diff)) 步）"
            } else if diff > 0 {
                summary += "，高约 \(formatNumber(diff)) 步"
            } else {
                summary += "，低约 \(formatNumber(-diff)) 步"
            }
            summary += "。"
        } else if monthsWithData > 0 {
            summary = "步数月历：近 3 个完整月与此前 3 个完整月各满 12 天记录才对照，目前还不够，先逐月看。"
        } else {
            summary = "步数月历：最近 7 个月没有可读取的完整日步数记录，月历无从对照。没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "本月至今只含截至昨日的完整日、不与整月比；逐月与上下半月差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够。"
        summary += exclusions(daily)
        return StepsMonthlyCalendar(
            months: months, monthsWithData: monthsWithData,
            recentMedianSteps: recentMedian,
            priorMedianSteps: priorMedian,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 能量月历（上下半月拆分）

    public struct EnergyMonth: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentMonth: Bool
        public let recordedDays: Int
        public let medianDailyKcal: Double?
        public let firstHalfMedianKcal: Double?
        public let secondHalfMedianKcal: Double?
        public var id: Int { index }
        public var lineText: String {
            guard let medianDailyKcal else {
                return "\(label)：没有活动能量记录（不填零，也不等于没活动）"
            }
            var text = "\(label)：有记录 \(recordedDays) 天 · 日中位数 \(formatNumber(medianDailyKcal)) 千卡"
            if let firstHalfMedianKcal, let secondHalfMedianKcal {
                text += "（上半月 \(formatNumber(firstHalfMedianKcal))、下半月 \(formatNumber(secondHalfMedianKcal))）"
            }
            return text
        }
    }

    public struct EnergyMonthlyCalendar: Equatable, Sendable {
        public let months: [EnergyMonth]
        public let monthsWithData: Int
        public let recentMedianKcal: Double?
        public let priorMedianKcal: Double?
        public let outsideWindowDays: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 活动能量 6 个完整月 + 本月至今逐月日中位数与上下半月
    /// 拆分；近 3 vs 此前 3 个完整月各满 12 天才对照，差不足
    /// 10% 说基本接近。本月至今不与整月比。
    public static func energyMonthlyCalendar(points: [TrendPoint],
                                             now: Date,
                                             calendar: Calendar)
        -> EnergyMonthlyCalendar {
        let daily = monthlyDaily(points: points, now: now, calendar: calendar)
        var months: [EnergyMonth] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<7 {
            let month = monthValues(daily, index: index, calendar: calendar)
            if index < 3 { prior += month.values }
            else if index < 6 { recent += month.values }
            months.append(EnergyMonth(
                index: index, label: month.label,
                isCurrentMonth: index == 6,
                recordedDays: month.values.count,
                medianDailyKcal: median(month.values),
                firstHalfMedianKcal: median(month.firstHalf),
                secondHalfMedianKcal: median(month.secondHalf)))
        }
        let enough = recent.count >= 12 && prior.count >= 12
        let recentMedian = enough ? median(recent) : nil
        let priorMedian = enough ? median(prior) : nil
        let monthsWithData = months.filter { $0.recordedDays > 0 }.count

        var summary: String
        if let recentMedian, let priorMedian, priorMedian > 0 {
            let pctValue = Int(((recentMedian - priorMedian)
                / priorMedian * 100).rounded())
            summary = "能量月历：近 3 个完整月日中位数 \(formatNumber(recentMedian)) 千卡，此前 3 个完整月 \(formatNumber(priorMedian)) 千卡"
            if abs(pctValue) < 10 {
                summary += "，基本接近（差约 \(pctValue)%）"
            } else if pctValue > 0 {
                summary += "，高约 \(pctValue)%"
            } else {
                summary += "，低约 \(-pctValue)%"
            }
            summary += "。"
        } else if let recentMedian, let priorMedian {
            // 此前中位数为 0 时百分比无从算，只报两个中位数。
            summary = "能量月历：近 3 个完整月日中位数 \(formatNumber(recentMedian)) 千卡，此前 3 个完整月 \(formatNumber(priorMedian)) 千卡，此前中位数为 0、百分比无从对照，先逐月看。"
        } else if monthsWithData > 0 {
            summary = "能量月历：近 3 个完整月与此前 3 个完整月各满 12 天记录才对照，目前还不够，先逐月看。"
        } else {
            summary = "能量月历：最近 7 个月没有可读取的完整日活动能量记录，月历无从对照。没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "本月至今只含截至昨日的完整日、不与整月比；逐月与上下半月差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够。"
        summary += exclusions(daily)
        return EnergyMonthlyCalendar(
            months: months, monthsWithData: monthsWithData,
            recentMedianKcal: recentMedian,
            priorMedianKcal: priorMedian,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 内部

    private struct MonthlyDaily {
        let byDay: [Date: Double]
        let currentMonthStart: Date
        let outsideWindowDays: Int
        let todayExcluded: Int
        let futureExcluded: Int
    }

    /// 每日累计量取同日最大值，只算完整日；今天、未来与
    /// 7 个月窗口外分别计数，负值与非有限值不计。
    private static func monthlyDaily(points: [TrendPoint],
                                     now: Date,
                                     calendar: Calendar) -> MonthlyDaily {
        let todayStart = calendar.startOfDay(for: now)
        let parts = calendar.dateComponents([.year, .month], from: todayStart)
        let currentMonthStart = calendar.date(
            from: DateComponents(year: parts.year, month: parts.month, day: 1))
            ?? todayStart
        let windowStart = calendar.date(byAdding: .month, value: -6,
                                        to: currentMonthStart) ?? todayStart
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
        return MonthlyDaily(byDay: byDay,
                            currentMonthStart: currentMonthStart,
                            outsideWindowDays: outside,
                            todayExcluded: todayExcluded,
                            futureExcluded: futureExcluded)
    }

    /// index 0...5 为 6 个完整月（旧→新），6 为本月至今。
    private static func monthValues(_ daily: MonthlyDaily, index: Int,
                                    calendar: Calendar)
        -> (label: String, values: [Double], firstHalf: [Double],
            secondHalf: [Double]) {
        guard let start = calendar.date(byAdding: .month, value: index - 6,
                                        to: daily.currentMonthStart),
              let end = calendar.date(byAdding: .month, value: 1, to: start)
        else { return ("", [], [], []) }
        var values: [Double] = []
        var firstHalf: [Double] = []
        var secondHalf: [Double] = []
        for (day, value) in daily.byDay where day >= start && day < end {
            values.append(value)
            if calendar.component(.day, from: day) <= 15 {
                firstHalf.append(value)
            } else {
                secondHalf.append(value)
            }
        }
        let parts = calendar.dateComponents([.year, .month], from: start)
        let base = "\(parts.year ?? 0)年\(parts.month ?? 0)月"
        let label = index == 6 ? "本月至今（\(base)）" : base
        return (label, values, firstHalf, secondHalf)
    }

    private static func exclusions(_ daily: MonthlyDaily) -> String {
        var text = ""
        if daily.outsideWindowDays > 0 {
            text += "\(daily.outsideWindowDays) 天在 7 个月窗口外，未计入月历。"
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
