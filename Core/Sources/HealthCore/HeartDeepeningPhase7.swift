import Foundation

// Build 107 线A：心脏七期（心率周历、血氧周历，工作日/周末拆分）。
// 口径：输入均为日值趋势点，先按自然日取日中位数，只算完整日
// （今天未过完不进，未来单列排除）；周历为周一起始的 8 个完整
// 自然周 + 本周至今（只含截至昨日的完整日，不与整周比），逐周拆
// 工作日（周一至周五）与周末（周六周日）日均中位数。与三期区间
// 停留周历/血氧周历、五期血氧完整周周历区别：本期逐周拆工作日与
// 周末。心率日均含活动时段，血氧日均含白天采样、最低日均不是夜间
// 最低值；逐周差多与活动量、作息和佩戴有关，不证明身体变化、
// 不代表心脏好坏；无记录不填零、不冒充正常，不套外部阈值。

private func heartPhase7Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 日中位数按完整日归组；今天、未来与 9 周窗口外分别计数。
private struct HeartPhase7Daily {
    let byDay: [Date: Double]
    let currentWeekStart: Date
    let windowStart: Date
    let outsideWindowDays: Int
    let todayExcluded: Int
    let futureExcluded: Int
}

private func heartPhase7Daily(_ points: [TrendPoint], now: Date,
                              calendar: Calendar) -> HeartPhase7Daily {
    let today = calendar.startOfDay(for: now)
    let weekday = calendar.component(.weekday, from: today) // 1=周日
    let daysSinceMonday = (weekday + 5) % 7
    let currentWeekStart = calendar.date(
        byAdding: .day, value: -daysSinceMonday, to: today) ?? today
    let windowStart = calendar.date(
        byAdding: .day, value: -56, to: currentWeekStart) ?? today
    var grouped: [Date: [Double]] = [:]
    var todayExcluded = 0
    var futureExcluded = 0
    for point in points where point.value.isFinite && point.value > 0 {
        if point.recordedAt > now { futureExcluded += 1; continue }
        let day = calendar.startOfDay(for: point.recordedAt)
        if day >= today { todayExcluded += 1; continue }
        grouped[day, default: []].append(point.value)
    }
    var byDay: [Date: Double] = [:]
    var outside = 0
    for (day, values) in grouped {
        guard let median = heartPhase7Median(values) else { continue }
        if day < windowStart { outside += 1 } else { byDay[day] = median }
    }
    return HeartPhase7Daily(byDay: byDay,
                            currentWeekStart: currentWeekStart,
                            windowStart: windowStart,
                            outsideWindowDays: outside,
                            todayExcluded: todayExcluded,
                            futureExcluded: futureExcluded)
}

private func heartPhase7WeekDays(_ daily: HeartPhase7Daily, index: Int,
                                 calendar: Calendar)
    -> (label: String, values: [Double], weekday: [Double],
        weekend: [Double]) {
    guard let start = calendar.date(byAdding: .day, value: -7 * (8 - index),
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

private func heartPhase7Exclusions(outside: Int, today: Int,
                                   future: Int) -> String {
    var text = ""
    if outside > 0 { text += "\(outside) 天在 9 周窗口外，未计入周历。" }
    if today > 0 { text += "今天未过完，\(today) 条记录未计入。" }
    if future > 0 { text += "\(future) 条记录时间在未来，未计入。" }
    return text
}

// MARK: - 心率周历（工作日/周末拆分）

/// 心率日均 8 个完整周 + 本周至今逐周中位数与工作日/周末拆分，
/// 近 4 个完整周与此前 4 个完整周逐日合并中位数对照（各满 8 天）。
public struct HeartRateWeeklySplitCalendar: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentWeek: Bool
        public let recordedDays: Int
        public let medianDaily: Double?
        public let weekdayMedianDaily: Double?
        public let weekendMedianDaily: Double?
        public var id: Int { index }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：有记录 %d 天 · 日均中位数 %.0f 次/分",
                              label, recordedDays, medianDaily)
            if let weekdayMedianDaily, let weekendMedianDaily {
                text += String(format: "（工作日 %.0f、周末 %.0f）",
                               weekdayMedianDaily, weekendMedianDaily)
            }
            return text
        }
    }

    public let weeks: [Week]
    public let weeksWithData: Int
    public let recentMedianDaily: Double?
    public let priorMedianDaily: Double?
    public let outsideWindowDays: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        var text: String
        if let recentMedianDaily, let priorMedianDaily {
            let diff = recentMedianDaily - priorMedianDaily
            text = String(format: "近 4 个完整周日均中位数 %.0f 次/分，此前 4 个完整周 %.0f 次/分",
                          recentMedianDaily, priorMedianDaily)
            if abs(diff) < 2 {
                text += String(format: "，基本接近（差 %.0f 次/分）。", diff)
            } else if diff > 0 {
                text += String(format: "，高约 %.0f 次/分。", diff)
            } else {
                text += String(format: "，低约 %.0f 次/分。", -diff)
            }
        } else if weeksWithData > 0 {
            text = "近 4 个完整周与此前 4 个完整周各满 8 天记录才对照，目前还不够，先逐周看。"
        } else {
            text = "最近 9 周没有可读取的完整日日均心率记录，周历无从对照。没有记录不代表心率正常，只是没测或没同步。"
        }
        text += "本周至今只含截至昨日的完整日、不与整周比；日均含活动时段，逐周与工作日/周末差多与活动量、作息和佩戴有关，不证明身体变化、不代表心脏好坏。"
        text += heartPhase7Exclusions(outside: outsideWindowDays,
                                      today: todayExcluded,
                                      future: futureExcluded)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateWeeklySplitCalendar {
        let daily = heartPhase7Daily(points, now: now, calendar: calendar)
        var weeks: [Week] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<9 {
            let week = heartPhase7WeekDays(daily, index: index,
                                           calendar: calendar)
            if index < 4 { prior += week.values }
            else if index < 8 { recent += week.values }
            weeks.append(Week(
                index: index, label: week.label,
                isCurrentWeek: index == 8,
                recordedDays: week.values.count,
                medianDaily: heartPhase7Median(week.values),
                weekdayMedianDaily: heartPhase7Median(week.weekday),
                weekendMedianDaily: heartPhase7Median(week.weekend)))
        }
        let enough = recent.count >= 8 && prior.count >= 8
        return HeartRateWeeklySplitCalendar(
            weeks: weeks,
            weeksWithData: weeks.filter { $0.recordedDays > 0 }.count,
            recentMedianDaily: enough ? heartPhase7Median(recent) : nil,
            priorMedianDaily: enough ? heartPhase7Median(prior) : nil,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded)
    }
}

// MARK: - 血氧周历（工作日/周末拆分）

/// 血氧日均 8 个完整周 + 本周至今逐周中位数、最低日均与
/// 工作日/周末拆分，近 4 个完整周与此前 4 个完整周对照（各满 8 天）。
public struct OxygenWeeklySplitCalendar: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentWeek: Bool
        public let recordedDays: Int
        public let medianDaily: Double?
        public let minDaily: Double?
        public let weekdayMedianDaily: Double?
        public let weekendMedianDaily: Double?
        public var id: Int { index }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：有记录 %d 天 · 日均中位数 %.1f%%",
                              label, recordedDays, medianDaily)
            if let minDaily {
                text += String(format: " · 最低日均 %.1f%%", minDaily)
            }
            if let weekdayMedianDaily, let weekendMedianDaily {
                text += String(format: "（工作日 %.1f%%、周末 %.1f%%）",
                               weekdayMedianDaily, weekendMedianDaily)
            }
            return text
        }
    }

    public let weeks: [Week]
    public let weeksWithData: Int
    public let recentMedianDaily: Double?
    public let priorMedianDaily: Double?
    public let outsideWindowDays: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        var text: String
        if let recentMedianDaily, let priorMedianDaily {
            let diff = recentMedianDaily - priorMedianDaily
            text = String(format: "近 4 个完整周日均中位数 %.1f%%，此前 4 个完整周 %.1f%%",
                          recentMedianDaily, priorMedianDaily)
            if abs(diff) < 0.5 {
                text += String(format: "，基本接近（差 %.1f 个百分点）。", diff)
            } else if diff > 0 {
                text += String(format: "，高约 %.1f 个百分点。", diff)
            } else {
                text += String(format: "，低约 %.1f 个百分点。", -diff)
            }
        } else if weeksWithData > 0 {
            text = "近 4 个完整周与此前 4 个完整周各满 8 天记录才对照，目前还不够，先逐周看。"
        } else {
            text = "最近 9 周没有可读取的完整日血氧日均记录，周历无从对照。没有记录不代表血氧正常，只是没测或没同步。"
        }
        text += "本周至今只含截至昨日的完整日、不与整周比；日均含白天采样，最低日均不是夜间最低值，逐周与工作日/周末差不证明身体变化，只和自己的历史比，不套外部阈值判断。"
        text += heartPhase7Exclusions(outside: outsideWindowDays,
                                      today: todayExcluded,
                                      future: futureExcluded)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenWeeklySplitCalendar {
        let daily = heartPhase7Daily(points, now: now, calendar: calendar)
        var weeks: [Week] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<9 {
            let week = heartPhase7WeekDays(daily, index: index,
                                           calendar: calendar)
            if index < 4 { prior += week.values }
            else if index < 8 { recent += week.values }
            weeks.append(Week(
                index: index, label: week.label,
                isCurrentWeek: index == 8,
                recordedDays: week.values.count,
                medianDaily: heartPhase7Median(week.values),
                minDaily: week.values.min(),
                weekdayMedianDaily: heartPhase7Median(week.weekday),
                weekendMedianDaily: heartPhase7Median(week.weekend)))
        }
        let enough = recent.count >= 8 && prior.count >= 8
        return OxygenWeeklySplitCalendar(
            weeks: weeks,
            weeksWithData: weeks.filter { $0.recordedDays > 0 }.count,
            recentMedianDaily: enough ? heartPhase7Median(recent) : nil,
            priorMedianDaily: enough ? heartPhase7Median(prior) : nil,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded)
    }
}
