import Foundation

// Build 117 线A：心脏九期（心率季度、血氧季度，季内三月拆分）。
// 口径：输入均为日值趋势点，先按自然日取日中位数，只算完整日
// （今天未过完不进，未来单列排除）；季度为 3 个完整自然季度 +
// 本季度至今（只含截至昨日的完整日，不与整季比），逐季拆季内
// 首月/次月/末月日均中位数。只列 3 个完整季度：心率/血氧趋势
// 只读近 400 天，再早的完整季度落在读窗外会低估，不硬凑。
// 与八期月历区别：本期看逐季走向与季内逐月构成。心率日均含
// 活动时段，血氧日均含白天采样、最低日均不是夜间最低值；
// 逐季差多与活动量、作息和佩戴有关，不证明身体变化、不代表
// 心脏好坏；无记录不填零、不冒充正常，不套外部阈值。窗口外单列。

private func heartPhase9Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 日中位数按完整日归组；今天、未来与窗口外分别计数。
private struct HeartPhase9Daily {
    let byDay: [Date: Double]
    /// 本季度首月 1 日 00:00。
    let currentQuarterStart: Date
    /// 3 个完整季度首季首月 1 日 00:00（窗口起点）。
    let windowStart: Date
    let outsideWindowDays: Int
    let todayExcluded: Int
    let futureExcluded: Int
}

private func heartPhase9Daily(_ points: [TrendPoint], now: Date,
                              calendar: Calendar) -> HeartPhase9Daily {
    let today = calendar.startOfDay(for: now)
    let parts = calendar.dateComponents([.year, .month], from: today)
    let quarterFirstMonth = ((parts.month ?? 1) - 1) / 3 * 3 + 1
    let currentQuarterStart = calendar.date(
        from: DateComponents(year: parts.year, month: quarterFirstMonth,
                             day: 1)) ?? today
    let windowStart = calendar.date(byAdding: .month, value: -9,
                                    to: currentQuarterStart) ?? today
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
        guard let median = heartPhase9Median(values) else { continue }
        if day < windowStart { outside += 1 } else { byDay[day] = median }
    }
    return HeartPhase9Daily(byDay: byDay,
                            currentQuarterStart: currentQuarterStart,
                            windowStart: windowStart,
                            outsideWindowDays: outside,
                            todayExcluded: todayExcluded,
                            futureExcluded: futureExcluded)
}

/// index 0...2 为 3 个完整季度（旧→新），3 为本季度至今；
/// months 为季内首月/次月/末月的日均值组。
private func heartPhase9QuarterDays(_ daily: HeartPhase9Daily, index: Int,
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

private func heartPhase9Exclusions(outside: Int, today: Int,
                                   future: Int) -> String {
    var text = ""
    if outside > 0 { text += "\(outside) 天在窗口外，未计入季度。" }
    if today > 0 { text += "今天未过完，\(today) 条记录未计入。" }
    if future > 0 { text += "\(future) 条记录时间在未来，未计入。" }
    return text
}

// MARK: - 心率季度（季内三月拆分）

/// 心率日均 3 个完整季度 + 本季度至今逐季中位数与季内三月拆分，
/// 最近一个完整季度与上一个完整季度逐日合并中位数对照（各满 20 天）。
public struct HeartRateQuarterlySplitCalendar: Sendable {
    public struct Quarter: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentQuarter: Bool
        public let recordedDays: Int
        public let medianDaily: Double?
        public let monthMedianDaily: [Double?]
        public var id: Int { index }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：有记录 %d 天 · 日均中位数 %.0f 次/分",
                              label, recordedDays, medianDaily)
            let names = ["首月", "次月", "末月"]
            let parts = zip(names, monthMedianDaily).compactMap { name, value in
                value.map { String(format: "%@ %.0f", name, $0) }
            }
            if parts.count == 3 {
                text += "（" + parts.joined(separator: "、") + "）"
            }
            return text
        }
    }

    public let quarters: [Quarter]
    public let quartersWithData: Int
    public let recentMedianDaily: Double?
    public let priorMedianDaily: Double?
    public let outsideWindowDays: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        var text: String
        if let recentMedianDaily, let priorMedianDaily {
            let diff = recentMedianDaily - priorMedianDaily
            text = String(format: "最近一个完整季度日均中位数 %.0f 次/分，上一个完整季度 %.0f 次/分",
                          recentMedianDaily, priorMedianDaily)
            if abs(diff) < 2 {
                text += String(format: "，基本接近（差 %.0f 次/分）。", diff)
            } else if diff > 0 {
                text += String(format: "，高约 %.0f 次/分。", diff)
            } else {
                text += String(format: "，低约 %.0f 次/分。", -diff)
            }
        } else if quartersWithData > 0 {
            text = "最近一个完整季度与上一个完整季度各满 20 天记录才对照，目前还不够，先逐季看。"
        } else {
            text = "最近 4 个季度没有可读取的完整日日均心率记录，季度无从对照。没有记录不代表心率正常，只是没测或没同步。"
        }
        text += "本季度至今只含截至昨日的完整日、不与整季比；日均含活动时段，逐季与季内逐月差多与活动量、作息和佩戴有关，不证明身体变化、不代表心脏好坏。"
        text += heartPhase9Exclusions(outside: outsideWindowDays,
                                      today: todayExcluded,
                                      future: futureExcluded)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateQuarterlySplitCalendar {
        let daily = heartPhase9Daily(points, now: now, calendar: calendar)
        var quarters: [Quarter] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<4 {
            let quarter = heartPhase9QuarterDays(daily, index: index,
                                                 calendar: calendar)
            if index == 1 { prior = quarter.values }
            else if index == 2 { recent = quarter.values }
            quarters.append(Quarter(
                index: index, label: quarter.label,
                isCurrentQuarter: index == 3,
                recordedDays: quarter.values.count,
                medianDaily: heartPhase9Median(quarter.values),
                monthMedianDaily: quarter.months.map(heartPhase9Median)))
        }
        let enough = recent.count >= 20 && prior.count >= 20
        return HeartRateQuarterlySplitCalendar(
            quarters: quarters,
            quartersWithData: quarters.filter { $0.recordedDays > 0 }.count,
            recentMedianDaily: enough ? heartPhase9Median(recent) : nil,
            priorMedianDaily: enough ? heartPhase9Median(prior) : nil,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded)
    }
}

// MARK: - 血氧季度（季内三月拆分）

/// 血氧日均 3 个完整季度 + 本季度至今逐季中位数、最低日均与
/// 季内三月拆分，最近季与上季对照（各满 20 天）。
public struct OxygenQuarterlySplitCalendar: Sendable {
    public struct Quarter: Equatable, Sendable, Identifiable {
        public let index: Int
        public let label: String
        public let isCurrentQuarter: Bool
        public let recordedDays: Int
        public let medianDaily: Double?
        public let minDaily: Double?
        public let monthMedianDaily: [Double?]
        public var id: Int { index }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：有记录 %d 天 · 日均中位数 %.1f%%",
                              label, recordedDays, medianDaily)
            if let minDaily {
                text += String(format: " · 最低日均 %.1f%%", minDaily)
            }
            let names = ["首月", "次月", "末月"]
            let parts = zip(names, monthMedianDaily).compactMap { name, value in
                value.map { String(format: "%@ %.1f%%", name, $0) }
            }
            if parts.count == 3 {
                text += "（" + parts.joined(separator: "、") + "）"
            }
            return text
        }
    }

    public let quarters: [Quarter]
    public let quartersWithData: Int
    public let recentMedianDaily: Double?
    public let priorMedianDaily: Double?
    public let outsideWindowDays: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        var text: String
        if let recentMedianDaily, let priorMedianDaily {
            let diff = recentMedianDaily - priorMedianDaily
            text = String(format: "最近一个完整季度日均中位数 %.1f%%，上一个完整季度 %.1f%%",
                          recentMedianDaily, priorMedianDaily)
            if abs(diff) < 0.5 {
                text += String(format: "，基本接近（差 %.1f 个百分点）。", diff)
            } else if diff > 0 {
                text += String(format: "，高约 %.1f 个百分点。", diff)
            } else {
                text += String(format: "，低约 %.1f 个百分点。", -diff)
            }
        } else if quartersWithData > 0 {
            text = "最近一个完整季度与上一个完整季度各满 20 天记录才对照，目前还不够，先逐季看。"
        } else {
            text = "最近 4 个季度没有可读取的完整日血氧日均记录，季度无从对照。没有记录不代表血氧正常，只是没测或没同步。"
        }
        text += "本季度至今只含截至昨日的完整日、不与整季比；日均含白天采样，最低日均不是夜间最低值，逐季与季内逐月差不证明身体变化，只和自己的历史比，不套外部阈值判断。"
        text += heartPhase9Exclusions(outside: outsideWindowDays,
                                      today: todayExcluded,
                                      future: futureExcluded)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenQuarterlySplitCalendar {
        let daily = heartPhase9Daily(points, now: now, calendar: calendar)
        var quarters: [Quarter] = []
        var recent: [Double] = []
        var prior: [Double] = []
        for index in 0..<4 {
            let quarter = heartPhase9QuarterDays(daily, index: index,
                                                 calendar: calendar)
            if index == 1 { prior = quarter.values }
            else if index == 2 { recent = quarter.values }
            quarters.append(Quarter(
                index: index, label: quarter.label,
                isCurrentQuarter: index == 3,
                recordedDays: quarter.values.count,
                medianDaily: heartPhase9Median(quarter.values),
                minDaily: quarter.values.min(),
                monthMedianDaily: quarter.months.map(heartPhase9Median)))
        }
        let enough = recent.count >= 20 && prior.count >= 20
        return OxygenQuarterlySplitCalendar(
            quarters: quarters,
            quartersWithData: quarters.filter { $0.recordedDays > 0 }.count,
            recentMedianDaily: enough ? heartPhase9Median(recent) : nil,
            priorMedianDaily: enough ? heartPhase9Median(prior) : nil,
            outsideWindowDays: daily.outsideWindowDays,
            todayExcluded: daily.todayExcluded,
            futureExcluded: daily.futureExcluded)
    }
}
