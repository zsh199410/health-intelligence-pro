import Foundation

// Build 122 线A：心脏十期（心率年度、血氧年度，年内四季拆分）。
// 年度口径同 Build 120：上一完整自然年 + 本年至今（单列、本年
// 还没过完不与整年比），逐年拆年内第 1–4 季度日均中位数。
// 输入均为日值趋势点，先按自然日取日中位数，只算完整日（今天
// 未过完不进，未来单列排除）。心率/血氧趋势扩载至近 800 天以
// 完整覆盖上一自然年；窗口外单列。心率日均含活动时段，血氧
// 日均含白天采样、最低日均不是夜间最低值；逐年与年内逐季差
// 多与活动量、作息和佩戴有关，不证明身体变化、不代表心脏
// 好坏；无记录不填零、不冒充正常，不套外部阈值。

private func heartPhase10Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 日中位数按完整日归组；今天、未来与窗口外分别计数。
private struct HeartPhase10Daily {
    let byDay: [Date: Double]
    /// 本年 1 月 1 日 00:00。
    let currentYearStart: Date
    /// 上一完整自然年 1 月 1 日 00:00（窗口起点）。
    let windowStart: Date
    let outsideWindowDays: Int
    let todayExcluded: Int
    let futureExcluded: Int
}

private func heartPhase10Daily(_ points: [TrendPoint], now: Date,
                               calendar: Calendar) -> HeartPhase10Daily {
    let today = calendar.startOfDay(for: now)
    let year = calendar.component(.year, from: today)
    let currentYearStart = calendar.date(
        from: DateComponents(year: year, month: 1, day: 1)) ?? today
    let windowStart = calendar.date(byAdding: .year, value: -1,
                                    to: currentYearStart) ?? today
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
        guard let median = heartPhase10Median(values) else { continue }
        if day < windowStart { outside += 1 } else { byDay[day] = median }
    }
    return HeartPhase10Daily(byDay: byDay,
                             currentYearStart: currentYearStart,
                             windowStart: windowStart,
                             outsideWindowDays: outside,
                             todayExcluded: todayExcluded,
                             futureExcluded: futureExcluded)
}

/// index 0 为上一完整自然年，1 为本年至今；
/// quarters 为年内第 1–4 季度日均值组。
private func heartPhase10YearDays(_ daily: HeartPhase10Daily, index: Int,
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

private func heartPhase10Exclusions(outside: Int, today: Int,
                                    future: Int) -> String {
    var text = ""
    if outside > 0 { text += "\(outside) 天在窗口外，未计入年度。" }
    if today > 0 { text += "今天未过完，\(today) 条记录未计入。" }
    if future > 0 { text += "\(future) 条记录时间在未来，未计入。" }
    return text
}

// MARK: - 心率年度（年内四季拆分）

/// 心率日均上一完整自然年 + 本年至今逐年中位数与年内四季拆分；
/// 本年还没过完，两年不直接比多少。
public struct HeartRateAnnualSplitCalendar: Sendable {
    public struct Year: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentYear: Bool
        public let recordedDays: Int
        public let medianDaily: Double?
        public let quarterMedianDaily: [Double?]
        public var id: Int { index }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：有记录 %d 天 · 日均中位数 %.0f 次/分",
                              label, recordedDays, medianDaily)
            let names = ["第1季度", "第2季度", "第3季度", "第4季度"]
            let parts = zip(names, quarterMedianDaily).compactMap { name, value in
                value.map { String(format: "%@ %.0f", name, $0) }
            }
            if !parts.isEmpty {
                text += "（" + parts.joined(separator: "、") + "）"
            }
            return text
        }
    }

    public let years: [Year]
    public let yearsWithData: Int
    public let outsideWindowDays: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        var text: String
        if yearsWithData > 0 {
            text = "本年至今只含截至昨日的完整日、本年还没过完，单独列出不与整年比，两年不直接比多少。"
        } else {
            text = "上一年与本年至今没有可读取的完整日日均心率记录，年度无从对照。没有记录不代表心率正常，只是没测或没同步。"
        }
        text += "日均含活动时段，逐年与年内逐季差多与活动量、作息和佩戴有关，不证明身体变化、不代表心脏好坏。"
        text += heartPhase10Exclusions(outside: outsideWindowDays,
                                       today: todayExcluded,
                                       future: futureExcluded)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateAnnualSplitCalendar {
        let daily = heartPhase10Daily(points, now: now, calendar: calendar)
        var years: [Year] = []
        for index in 0..<2 {
            let year = heartPhase10YearDays(daily, index: index,
                                            calendar: calendar)
            years.append(Year(
                index: index, label: year.label,
                isCurrentYear: index == 1,
                recordedDays: year.values.count,
                medianDaily: heartPhase10Median(year.values),
                quarterMedianDaily: year.quarters.map(heartPhase10Median)))
        }
        return HeartRateAnnualSplitCalendar(
            years: years,
            yearsWithData: years.filter { $0.recordedDays > 0 }.count,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded)
    }
}

// MARK: - 血氧年度（年内四季拆分）

/// 血氧日均上一完整自然年 + 本年至今逐年中位数、最低日均与
/// 年内四季拆分；本年还没过完，两年不直接比多少。
public struct OxygenAnnualSplitCalendar: Sendable {
    public struct Year: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentYear: Bool
        public let recordedDays: Int
        public let medianDaily: Double?
        public let minDaily: Double?
        public let quarterMedianDaily: [Double?]
        public var id: Int { index }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：有记录 %d 天 · 日均中位数 %.1f%%",
                              label, recordedDays, medianDaily)
            if let minDaily {
                text += String(format: " · 最低日均 %.1f%%", minDaily)
            }
            let names = ["第1季度", "第2季度", "第3季度", "第4季度"]
            let parts = zip(names, quarterMedianDaily).compactMap { name, value in
                value.map { String(format: "%@ %.1f%%", name, $0) }
            }
            if !parts.isEmpty {
                text += "（" + parts.joined(separator: "、") + "）"
            }
            return text
        }
    }

    public let years: [Year]
    public let yearsWithData: Int
    public let outsideWindowDays: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        var text: String
        if yearsWithData > 0 {
            text = "本年至今只含截至昨日的完整日、本年还没过完，单独列出不与整年比，两年不直接比多少。"
        } else {
            text = "上一年与本年至今没有可读取的完整日血氧日均记录，年度无从对照。没有记录不代表血氧正常，只是没测或没同步。"
        }
        text += "日均含白天采样，最低日均不是夜间最低值，逐年与年内逐季差不证明身体变化，只和自己的历史比，不套外部阈值判断。"
        text += heartPhase10Exclusions(outside: outsideWindowDays,
                                       today: todayExcluded,
                                       future: futureExcluded)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenAnnualSplitCalendar {
        let daily = heartPhase10Daily(points, now: now, calendar: calendar)
        var years: [Year] = []
        for index in 0..<2 {
            let year = heartPhase10YearDays(daily, index: index,
                                            calendar: calendar)
            years.append(Year(
                index: index, label: year.label,
                isCurrentYear: index == 1,
                recordedDays: year.values.count,
                medianDaily: heartPhase10Median(year.values),
                minDaily: year.values.min(),
                quarterMedianDaily: year.quarters.map(heartPhase10Median)))
        }
        return OxygenAnnualSplitCalendar(
            years: years,
            yearsWithData: years.filter { $0.recordedDays > 0 }.count,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded)
    }
}
