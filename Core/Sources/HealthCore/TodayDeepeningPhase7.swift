import Foundation

/// Build 108 线A：今日页七期纯逻辑（步数周历 + 能量周历）。
/// 口径：步数与活动能量均为每日累计量，同日多点取最大值，
/// 只算完整日（今天未过完不进，未来单列排除）；周历为周一
/// 起始的 8 个完整自然周 + 本周至今（只含截至昨日的完整日，
/// 不与整周比），逐周拆工作日（周一至周五）与周末（周六周日）
/// 日中位数，近 4 个完整周与此前 4 个完整周逐日合并中位数
/// 对照（各满 8 天）。与六期年龄分布/季节趋势区别：本期看
/// 逐周走向与工作日/周末构成。逐周差多与天气、作息、佩戴和
/// 是否带手机有关，不证明身体变化、不代表活动够不够；无记录
/// 不填零、不等于没活动，只和自己的历史比，不打健康分。
public enum TodayDeepeningPhase7 {

    // MARK: - 步数周历（工作日/周末拆分）

    public struct StepsWeek: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentWeek: Bool
        public let recordedDays: Int
        public let medianDailySteps: Double?
        public let weekdayMedianSteps: Double?
        public let weekendMedianSteps: Double?
        public var id: Int { index }
        public var lineText: String {
            guard let medianDailySteps else {
                return "\(label)：没有步数记录（不填零，也不等于没活动）"
            }
            var text = "\(label)：有记录 \(recordedDays) 天 · 日中位数 \(formatNumber(medianDailySteps)) 步"
            if let weekdayMedianSteps, let weekendMedianSteps {
                text += "（工作日 \(formatNumber(weekdayMedianSteps))、周末 \(formatNumber(weekendMedianSteps))）"
            }
            return text
        }
    }

    public struct StepsWeeklyCalendar: Equatable, Sendable {
        /// 由旧到新 9 周：8 个完整周 + 本周至今。
        public let weeks: [StepsWeek]
        public let weeksWithData: Int
        /// 近 4 / 此前 4 个完整周合并日中位数；各满 8 天才给。
        public let recentMedianSteps: Double?
        public let priorMedianSteps: Double?
        public let outsideWindowDays: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 步数 8 个完整周 + 本周至今逐周日中位数与工作日/周末拆分；
    /// 近 4 vs 此前 4 个完整周各满 8 天才对照，差不足 500 步
    /// 说基本接近。本周至今只含截至昨日完整日、不与整周比。
    public static func stepsWeeklyCalendar(points: [TrendPoint],
                                           now: Date,
                                           calendar: Calendar)
        -> StepsWeeklyCalendar {
        let daily = weeklyDaily(points: points, now: now, calendar: calendar)
        var weeks: [StepsWeek] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<9 {
            let week = weekValues(daily, index: index, calendar: calendar)
            if index < 4 { prior += week.values }
            else if index < 8 { recent += week.values }
            weeks.append(StepsWeek(
                index: index, label: week.label,
                isCurrentWeek: index == 8,
                recordedDays: week.values.count,
                medianDailySteps: median(week.values),
                weekdayMedianSteps: median(week.weekday),
                weekendMedianSteps: median(week.weekend)))
        }
        let enough = recent.count >= 8 && prior.count >= 8
        let recentMedian = enough ? median(recent) : nil
        let priorMedian = enough ? median(prior) : nil
        let weeksWithData = weeks.filter { $0.recordedDays > 0 }.count

        var summary: String
        if let recentMedian, let priorMedian {
            let diff = recentMedian - priorMedian
            summary = "步数周历：近 4 个完整周日中位数 \(formatNumber(recentMedian)) 步，此前 4 个完整周 \(formatNumber(priorMedian)) 步"
            if abs(diff) < 500 {
                summary += "，基本接近（差 \(formatNumber(diff)) 步）"
            } else if diff > 0 {
                summary += "，高约 \(formatNumber(diff)) 步"
            } else {
                summary += "，低约 \(formatNumber(-diff)) 步"
            }
            summary += "。"
        } else if weeksWithData > 0 {
            summary = "步数周历：近 4 个完整周与此前 4 个完整周各满 8 天记录才对照，目前还不够，先逐周看。"
        } else {
            summary = "步数周历：最近 9 周没有可读取的完整日步数记录，周历无从对照。没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "本周至今只含截至昨日的完整日、不与整周比；逐周与工作日/周末差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够。"
        summary += exclusions(daily)
        return StepsWeeklyCalendar(
            weeks: weeks, weeksWithData: weeksWithData,
            recentMedianSteps: recentMedian,
            priorMedianSteps: priorMedian,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 能量周历（工作日/周末拆分）

    public struct EnergyWeek: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentWeek: Bool
        public let recordedDays: Int
        public let medianDailyKcal: Double?
        public let weekdayMedianKcal: Double?
        public let weekendMedianKcal: Double?
        public var id: Int { index }
        public var lineText: String {
            guard let medianDailyKcal else {
                return "\(label)：没有活动能量记录（不填零，也不等于没活动）"
            }
            var text = "\(label)：有记录 \(recordedDays) 天 · 日中位数 \(formatNumber(medianDailyKcal)) 千卡"
            if let weekdayMedianKcal, let weekendMedianKcal {
                text += "（工作日 \(formatNumber(weekdayMedianKcal))、周末 \(formatNumber(weekendMedianKcal))）"
            }
            return text
        }
    }

    public struct EnergyWeeklyCalendar: Equatable, Sendable {
        public let weeks: [EnergyWeek]
        public let weeksWithData: Int
        public let recentMedianKcal: Double?
        public let priorMedianKcal: Double?
        public let outsideWindowDays: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 活动能量 8 个完整周 + 本周至今逐周日中位数与工作日/周末
    /// 拆分；近 4 vs 此前 4 个完整周各满 8 天才对照，差不足
    /// 10% 说基本接近。本周至今不与整周比。
    public static func energyWeeklyCalendar(points: [TrendPoint],
                                            now: Date,
                                            calendar: Calendar)
        -> EnergyWeeklyCalendar {
        let daily = weeklyDaily(points: points, now: now, calendar: calendar)
        var weeks: [EnergyWeek] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<9 {
            let week = weekValues(daily, index: index, calendar: calendar)
            if index < 4 { prior += week.values }
            else if index < 8 { recent += week.values }
            weeks.append(EnergyWeek(
                index: index, label: week.label,
                isCurrentWeek: index == 8,
                recordedDays: week.values.count,
                medianDailyKcal: median(week.values),
                weekdayMedianKcal: median(week.weekday),
                weekendMedianKcal: median(week.weekend)))
        }
        let enough = recent.count >= 8 && prior.count >= 8
        let recentMedian = enough ? median(recent) : nil
        let priorMedian = enough ? median(prior) : nil
        let weeksWithData = weeks.filter { $0.recordedDays > 0 }.count

        var summary: String
        if let recentMedian, let priorMedian, priorMedian > 0 {
            let pctValue = Int(((recentMedian - priorMedian)
                / priorMedian * 100).rounded())
            summary = "能量周历：近 4 个完整周日中位数 \(formatNumber(recentMedian)) 千卡，此前 4 个完整周 \(formatNumber(priorMedian)) 千卡"
            if abs(pctValue) < 10 {
                summary += "，基本接近（差约 \(pctValue)%）"
            } else if pctValue > 0 {
                summary += "，高约 \(pctValue)%"
            } else {
                summary += "，低约 \(-pctValue)%"
            }
            summary += "。"
        } else if weeksWithData > 0 {
            summary = "能量周历：近 4 个完整周与此前 4 个完整周各满 8 天记录才对照，目前还不够，先逐周看。"
        } else {
            summary = "能量周历：最近 9 周没有可读取的完整日活动能量记录，周历无从对照。没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "本周至今只含截至昨日的完整日、不与整周比；逐周与工作日/周末差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够。"
        summary += exclusions(daily)
        return EnergyWeeklyCalendar(
            weeks: weeks, weeksWithData: weeksWithData,
            recentMedianKcal: recentMedian,
            priorMedianKcal: priorMedian,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 内部

    private struct WeeklyDaily {
        let byDay: [Date: Double]
        let currentWeekStart: Date
        let outsideWindowDays: Int
        let todayExcluded: Int
        let futureExcluded: Int
    }

    /// 每日累计量取同日最大值，只算完整日；今天、未来与
    /// 9 周窗口外分别计数，负值与非有限值不计。
    private static func weeklyDaily(points: [TrendPoint],
                                    now: Date,
                                    calendar: Calendar) -> WeeklyDaily {
        let todayStart = calendar.startOfDay(for: now)
        let weekday = calendar.component(.weekday, from: todayStart)
        let daysSinceMonday = (weekday + 5) % 7
        let currentWeekStart = calendar.date(
            byAdding: .day, value: -daysSinceMonday, to: todayStart)
            ?? todayStart
        let windowStart = calendar.date(
            byAdding: .day, value: -56, to: currentWeekStart) ?? todayStart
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
        return WeeklyDaily(byDay: byDay,
                           currentWeekStart: currentWeekStart,
                           outsideWindowDays: outside,
                           todayExcluded: todayExcluded,
                           futureExcluded: futureExcluded)
    }

    private static func weekValues(_ daily: WeeklyDaily, index: Int,
                                   calendar: Calendar)
        -> (label: String, values: [Double], weekday: [Double],
            weekend: [Double]) {
        guard let start = calendar.date(
                byAdding: .day, value: -7 * (8 - index),
                to: daily.currentWeekStart),
              let end = calendar.date(byAdding: .day, value: 7, to: start)
        else { return ("", [], [], []) }
        var values: [Double] = []
        var weekday: [Double] = []
        var weekend: [Double] = []
        for (day, value) in daily.byDay where day >= start && day < end {
            values.append(value)
            let dayOfWeek = calendar.component(.weekday, from: day)
            if dayOfWeek == 1 || dayOfWeek == 7 {
                weekend.append(value)
            } else {
                weekday.append(value)
            }
        }
        let parts = calendar.dateComponents([.month, .day], from: start)
        let label = index == 8 ? "本周至今"
            : "\(parts.month ?? 0)月\(parts.day ?? 0)日那周"
        return (label, values, weekday, weekend)
    }

    private static func exclusions(_ daily: WeeklyDaily) -> String {
        var text = ""
        if daily.outsideWindowDays > 0 {
            text += "\(daily.outsideWindowDays) 天在 9 周窗口外，未计入周历。"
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
