import Foundation

// Build 112 线A：心脏八期（心率月历、血氧月历，上下半月拆分）。
// 口径：输入均为日值趋势点，先按自然日取日中位数，只算完整日
// （今天未过完不进，未来单列排除）；月历为 6 个完整自然月 +
// 本月至今（只含截至昨日的完整日，不与整月比），逐月拆上半月
// （1–15 日）与下半月（16 日至月末）日均中位数。与七期周历
// 区别：本期看逐月走向与月内前后半段。心率日均含活动时段，
// 血氧日均含白天采样、最低日均不是夜间最低值；逐月差多与
// 活动量、作息和佩戴有关，不证明身体变化、不代表心脏好坏；
// 无记录不填零、不冒充正常，不套外部阈值。复用已扩载 400 天
// 趋势，7 个月窗口外单列。

private func heartPhase8Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 日中位数按完整日归组；今天、未来与 7 个月窗口外分别计数。
private struct HeartPhase8Daily {
    let byDay: [Date: Double]
    /// 本月 1 日 00:00。
    let currentMonthStart: Date
    /// 6 个完整月首月 1 日 00:00（窗口起点）。
    let windowStart: Date
    let outsideWindowDays: Int
    let todayExcluded: Int
    let futureExcluded: Int
}

private func heartPhase8Daily(_ points: [TrendPoint], now: Date,
                              calendar: Calendar) -> HeartPhase8Daily {
    let today = calendar.startOfDay(for: now)
    let parts = calendar.dateComponents([.year, .month], from: today)
    let currentMonthStart = calendar.date(
        from: DateComponents(year: parts.year, month: parts.month, day: 1))
        ?? today
    let windowStart = calendar.date(byAdding: .month, value: -6,
                                    to: currentMonthStart) ?? today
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
        guard let median = heartPhase8Median(values) else { continue }
        if day < windowStart { outside += 1 } else { byDay[day] = median }
    }
    return HeartPhase8Daily(byDay: byDay,
                            currentMonthStart: currentMonthStart,
                            windowStart: windowStart,
                            outsideWindowDays: outside,
                            todayExcluded: todayExcluded,
                            futureExcluded: futureExcluded)
}

/// index 0...5 为 6 个完整月（旧→新），6 为本月至今。
private func heartPhase8MonthDays(_ daily: HeartPhase8Daily, index: Int,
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

private func heartPhase8Exclusions(outside: Int, today: Int,
                                   future: Int) -> String {
    var text = ""
    if outside > 0 { text += "\(outside) 天在 7 个月窗口外，未计入月历。" }
    if today > 0 { text += "今天未过完，\(today) 条记录未计入。" }
    if future > 0 { text += "\(future) 条记录时间在未来，未计入。" }
    return text
}

// MARK: - 心率月历（上下半月拆分）

/// 心率日均 6 个完整月 + 本月至今逐月中位数与上下半月拆分，
/// 近 3 个完整月与此前 3 个完整月逐日合并中位数对照（各满 12 天）。
public struct HeartRateMonthlySplitCalendar: Sendable {
    public struct Month: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentMonth: Bool
        public let recordedDays: Int
        public let medianDaily: Double?
        public let firstHalfMedianDaily: Double?
        public let secondHalfMedianDaily: Double?
        public var id: Int { index }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：有记录 %d 天 · 日均中位数 %.0f 次/分",
                              label, recordedDays, medianDaily)
            if let firstHalfMedianDaily, let secondHalfMedianDaily {
                text += String(format: "（上半月 %.0f、下半月 %.0f）",
                               firstHalfMedianDaily, secondHalfMedianDaily)
            }
            return text
        }
    }

    public let months: [Month]
    public let monthsWithData: Int
    public let recentMedianDaily: Double?
    public let priorMedianDaily: Double?
    public let outsideWindowDays: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        var text: String
        if let recentMedianDaily, let priorMedianDaily {
            let diff = recentMedianDaily - priorMedianDaily
            text = String(format: "近 3 个完整月日均中位数 %.0f 次/分，此前 3 个完整月 %.0f 次/分",
                          recentMedianDaily, priorMedianDaily)
            if abs(diff) < 2 {
                text += String(format: "，基本接近（差 %.0f 次/分）。", diff)
            } else if diff > 0 {
                text += String(format: "，高约 %.0f 次/分。", diff)
            } else {
                text += String(format: "，低约 %.0f 次/分。", -diff)
            }
        } else if monthsWithData > 0 {
            text = "近 3 个完整月与此前 3 个完整月各满 12 天记录才对照，目前还不够，先逐月看。"
        } else {
            text = "最近 7 个月没有可读取的完整日日均心率记录，月历无从对照。没有记录不代表心率正常，只是没测或没同步。"
        }
        text += "本月至今只含截至昨日的完整日、不与整月比；日均含活动时段，逐月与上下半月差多与活动量、作息和佩戴有关，不证明身体变化、不代表心脏好坏。"
        text += heartPhase8Exclusions(outside: outsideWindowDays,
                                      today: todayExcluded,
                                      future: futureExcluded)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateMonthlySplitCalendar {
        let daily = heartPhase8Daily(points, now: now, calendar: calendar)
        var months: [Month] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<7 {
            let month = heartPhase8MonthDays(daily, index: index,
                                             calendar: calendar)
            if index < 3 { prior += month.values }
            else if index < 6 { recent += month.values }
            months.append(Month(
                index: index, label: month.label,
                isCurrentMonth: index == 6,
                recordedDays: month.values.count,
                medianDaily: heartPhase8Median(month.values),
                firstHalfMedianDaily: heartPhase8Median(month.firstHalf),
                secondHalfMedianDaily: heartPhase8Median(month.secondHalf)))
        }
        let enough = recent.count >= 12 && prior.count >= 12
        return HeartRateMonthlySplitCalendar(
            months: months,
            monthsWithData: months.filter { $0.recordedDays > 0 }.count,
            recentMedianDaily: enough ? heartPhase8Median(recent) : nil,
            priorMedianDaily: enough ? heartPhase8Median(prior) : nil,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded)
    }
}

// MARK: - 血氧月历（上下半月拆分）

/// 血氧日均 6 个完整月 + 本月至今逐月中位数、最低日均与
/// 上下半月拆分，近 3 个完整月与此前 3 个完整月对照（各满 12 天）。
public struct OxygenMonthlySplitCalendar: Sendable {
    public struct Month: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentMonth: Bool
        public let recordedDays: Int
        public let medianDaily: Double?
        public let minDaily: Double?
        public let firstHalfMedianDaily: Double?
        public let secondHalfMedianDaily: Double?
        public var id: Int { index }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：有记录 %d 天 · 日均中位数 %.1f%%",
                              label, recordedDays, medianDaily)
            if let minDaily {
                text += String(format: " · 最低日均 %.1f%%", minDaily)
            }
            if let firstHalfMedianDaily, let secondHalfMedianDaily {
                text += String(format: "（上半月 %.1f%%、下半月 %.1f%%）",
                               firstHalfMedianDaily, secondHalfMedianDaily)
            }
            return text
        }
    }

    public let months: [Month]
    public let monthsWithData: Int
    public let recentMedianDaily: Double?
    public let priorMedianDaily: Double?
    public let outsideWindowDays: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        var text: String
        if let recentMedianDaily, let priorMedianDaily {
            let diff = recentMedianDaily - priorMedianDaily
            text = String(format: "近 3 个完整月日均中位数 %.1f%%，此前 3 个完整月 %.1f%%",
                          recentMedianDaily, priorMedianDaily)
            if abs(diff) < 0.5 {
                text += String(format: "，基本接近（差 %.1f 个百分点）。", diff)
            } else if diff > 0 {
                text += String(format: "，高约 %.1f 个百分点。", diff)
            } else {
                text += String(format: "，低约 %.1f 个百分点。", -diff)
            }
        } else if monthsWithData > 0 {
            text = "近 3 个完整月与此前 3 个完整月各满 12 天记录才对照，目前还不够，先逐月看。"
        } else {
            text = "最近 7 个月没有可读取的完整日血氧日均记录，月历无从对照。没有记录不代表血氧正常，只是没测或没同步。"
        }
        text += "本月至今只含截至昨日的完整日、不与整月比；日均含白天采样，最低日均不是夜间最低值，逐月与上下半月差不证明身体变化，只和自己的历史比，不套外部阈值判断。"
        text += heartPhase8Exclusions(outside: outsideWindowDays,
                                      today: todayExcluded,
                                      future: futureExcluded)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenMonthlySplitCalendar {
        let daily = heartPhase8Daily(points, now: now, calendar: calendar)
        var months: [Month] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<7 {
            let month = heartPhase8MonthDays(daily, index: index,
                                             calendar: calendar)
            if index < 3 { prior += month.values }
            else if index < 6 { recent += month.values }
            months.append(Month(
                index: index, label: month.label,
                isCurrentMonth: index == 6,
                recordedDays: month.values.count,
                medianDaily: heartPhase8Median(month.values),
                minDaily: month.values.min(),
                firstHalfMedianDaily: heartPhase8Median(month.firstHalf),
                secondHalfMedianDaily: heartPhase8Median(month.secondHalf)))
        }
        let enough = recent.count >= 12 && prior.count >= 12
        return OxygenMonthlySplitCalendar(
            months: months,
            monthsWithData: months.filter { $0.recordedDays > 0 }.count,
            recentMedianDaily: enough ? heartPhase8Median(recent) : nil,
            priorMedianDaily: enough ? heartPhase8Median(prior) : nil,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded)
    }
}
