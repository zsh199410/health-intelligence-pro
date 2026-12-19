import Foundation

// Build 92 线A：心脏四期（呼吸周历、腕温趋势）。
// 口径：输入均为按自然日汇总的日值（trend 日均），不是日内逐时采样；
// 呼吸日均含白天活动时段采样，不等于睡眠呼吸，逐夜样本只有最近一夜，
// 明示不冒充逐夜趋势；睡眠腕温是手腕皮肤表面温度，不是核心体温，
// 不能当发热判断，受被窝、室温与佩戴松紧影响；无记录不填零、
// 不冒充正常；只和自己的历史比，不套外部阈值判好坏，不作诊断。

private func heartPhase4Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 按自然日分组、每天取中位数；未来点与非正值剔除。
private func heartPhase4Daily(_ points: [TrendPoint], now: Date,
                              calendar: Calendar) -> [(day: Date, value: Double)] {
    var byDay: [Date: [Double]] = [:]
    for point in points where point.value.isFinite && point.value > 0
        && point.recordedAt <= now {
        byDay[calendar.startOfDay(for: point.recordedAt), default: []].append(point.value)
    }
    return byDay.compactMap { day, values in
        heartPhase4Median(values).map { (day: day, value: $0) }
    }.sorted { $0.day < $1.day }
}

/// 最近若干个自然周的周起始日，由旧到新，最后一周是本周。
private func heartPhase4WeekStarts(now: Date, calendar: Calendar,
                                   weekCount: Int) -> [Date] {
    let count = max(1, weekCount)
    let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start
        ?? calendar.startOfDay(for: now)
    var starts: [Date] = []
    for offset in stride(from: count - 1, through: 0, by: -1) {
        if let start = calendar.date(byAdding: .day, value: -7 * offset,
                                     to: currentWeekStart) {
            starts.append(start)
        }
    }
    return starts
}

private func heartPhase4WeekLabel(weekStart: Date, isCurrentWeek: Bool,
                                  calendar: Calendar) -> String {
    let month = calendar.component(.month, from: weekStart)
    let day = calendar.component(.day, from: weekStart)
    return isCurrentWeek ? "本周至今（\(month)月\(day)日起）"
                         : "\(month)月\(day)日起一周"
}

// MARK: - 呼吸周历与最近一夜对照

/// 呼吸频率日均最近若干个自然周的逐周中位数与最高日均，
/// 并与最近一夜睡眠窗内最新样本对照。
/// 日均含白天活动时段采样，不等于睡眠呼吸；逐夜样本目前
/// 只有最近一夜，不冒充逐夜趋势。不设阈值判正常与否。
public struct RespiratoryWeeklyCalendar: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public let weekStart: Date
        public let recordedDays: Int
        /// 该周日均呼吸频率中位数（次/分）；无记录为 nil，不填零。
        public let medianDaily: Double?
        /// 该周最高日均（次/分）；无记录为 nil。
        public let maxDaily: Double?
        public let isCurrentWeek: Bool
        public var id: Date { weekStart }

        public func lineText(calendar: Calendar) -> String {
            let label = heartPhase4WeekLabel(weekStart: weekStart,
                                             isCurrentWeek: isCurrentWeek,
                                             calendar: calendar)
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：日均中位数 %.1f 次/分 · 有记录 %d 天",
                              label, medianDaily, recordedDays)
            if let maxDaily {
                text += String(format: " · 最高日均 %.1f 次/分", maxDaily)
            }
            return text
        }
    }

    /// 由旧到新排列，最后一周是本周。
    public let weeks: [Week]
    public let weeksWithData: Int
    public let recordedDays: Int
    /// 窗口内全部日均的中位数（次/分）；无记录为 nil。
    public let overallMedianDaily: Double?
    /// 最近一夜睡眠窗内最新样本（次/分）；无睡眠窗或窗内无样本为 nil。
    public let latestNight: Double?

    /// 最近一夜样本与窗口日均中位数之差（次/分）；任一缺失为 nil。
    public var latestNightDelta: Double? {
        guard let latestNight, let overallMedianDaily else { return nil }
        return latestNight - overallMedianDaily
    }

    public var summaryLine: String {
        guard recordedDays > 0, let overallMedianDaily else {
            var text = "最近 \(weeks.count) 周没有可读取的呼吸频率日均记录。没有记录不代表正常，只是没测或没同步。"
            if let latestNight {
                text += String(format: "最近一夜睡眠中最新样本 %.1f 次/分，单次样本受佩戴与姿势影响，不据此判断呼吸是否异常。",
                               latestNight)
            }
            return text
        }
        var text = String(format: "最近 %d 周共 %d 天有记录，日均中位数 %.1f 次/分，逐周看走向，本周未过完不与整周直接比。",
                          weeks.count, recordedDays, overallMedianDaily)
        if let latestNight, let delta = latestNightDelta {
            text += String(format: "最近一夜睡眠中最新样本 %.1f 次/分", latestNight)
            if abs(delta) < 0.05 {
                text += "，与日均中位数基本持平。"
            } else if delta > 0 {
                text += String(format: "，比日均中位数高 %.1f 次/分。", delta)
            } else {
                text += String(format: "，比日均中位数低 %.1f 次/分。", -delta)
            }
        } else {
            text += "最近一夜没有睡眠窗内样本。"
        }
        text += "日均含白天活动时段采样，不等于睡眠呼吸；逐夜样本目前只有最近一夜，"
            + "不冒充逐夜趋势，呼吸频率受活动、说话与佩戴影响，不据此判断呼吸是否异常。"
        return text
    }

    public static func summarize(points: [TrendPoint],
                                 latestNightRespiratory: Double?,
                                 now: Date = Date(),
                                 calendar: Calendar = .current,
                                 weekCount: Int = 8) -> RespiratoryWeeklyCalendar {
        let starts = heartPhase4WeekStarts(now: now, calendar: calendar,
                                           weekCount: weekCount)
        let windowStart = starts.first ?? calendar.startOfDay(for: now)
        let daily = heartPhase4Daily(points, now: now, calendar: calendar)
            .filter { $0.day >= windowStart }
        var weeks: [Week] = []
        for (index, start) in starts.enumerated() {
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let inWeek = daily.filter { $0.day >= start && $0.day < end }
            weeks.append(Week(weekStart: start,
                              recordedDays: inWeek.count,
                              medianDaily: heartPhase4Median(inWeek.map(\.value)),
                              maxDaily: inWeek.map(\.value).max(),
                              isCurrentWeek: index == starts.count - 1))
        }
        return RespiratoryWeeklyCalendar(
            weeks: weeks,
            weeksWithData: weeks.filter { $0.recordedDays > 0 }.count,
            recordedDays: daily.count,
            overallMedianDaily: heartPhase4Median(daily.map(\.value)),
            latestNight: latestNightRespiratory.flatMap { value -> Double? in
                guard value.isFinite && value > 0 else { return nil }
                return value
            })
    }
}

// MARK: - 睡眠腕温趋势

/// 睡眠腕温日均近 28 个完整日趋势：近 14 个完整日与再前 14 个
/// 完整日中位数对照（各至少 5 天才比）、个人常见范围 P25–P75
/// （至少 7 天才给）、最近一个完整日数值与距今天数。
/// 今天未过完不进窗。腕温是手腕皮肤表面温度，不是核心体温，
/// 不能当发热判断；只和自己比，不套外部阈值。
public struct WristTemperatureTrend: Sendable {
    public let recordedDays: Int
    /// 最近一个完整日的日均腕温（°C）；无记录为 nil，不填零。
    public let latestValue: Double?
    /// 最近记录距今天数（1 = 昨天）；无记录为 nil。
    public let latestAgeDays: Int?
    /// 近 14 个完整日中位数（°C）；无记录为 nil。
    public let recentMedian: Double?
    public let recentDays: Int
    /// 再前 14 个完整日中位数（°C）；无记录为 nil。
    public let priorMedian: Double?
    public let priorDays: Int
    /// 个人常见范围 P25–P75（°C）；不足 7 天为 nil。
    public let typicalLow: Double?
    public let typicalHigh: Double?

    /// 近段与前段中位数之差（°C）；任一段不足 5 天为 nil，不硬比。
    public var medianDelta: Double? {
        guard recentDays >= 5, priorDays >= 5,
              let recentMedian, let priorMedian else { return nil }
        return recentMedian - priorMedian
    }

    public var summaryLine: String {
        guard recordedDays > 0, let latestValue, let latestAgeDays else {
            return "近 28 个完整日没有可读取的睡眠腕温记录。没有记录不代表体温正常，"
                + "只是没戴表睡、没同步或设备不支持；腕温是手腕皮肤表面温度，不是核心体温。"
        }
        var text = String(format: "近 28 个完整日共 %d 天有记录，最近一个完整日日均 %.1f°C（%d 天前）。",
                          recordedDays, latestValue, latestAgeDays)
        if let delta = medianDelta, let recentMedian, let priorMedian {
            text += String(format: "近 14 天中位数 %.1f°C，再前 14 天 %.1f°C",
                           recentMedian, priorMedian)
            if abs(delta) < 0.05 {
                text += "，基本持平。"
            } else if delta > 0 {
                text += String(format: "，高 %.1f°C。", delta)
            } else {
                text += String(format: "，低 %.1f°C。", -delta)
            }
        } else {
            text += "近段或前段记录不足 5 天，暂不比较两段走向。"
        }
        if let typicalLow, let typicalHigh {
            text += String(format: "个人常见范围 %.1f–%.1f°C（中间一半的日子）。",
                           typicalLow, typicalHigh)
        }
        text += "腕温是手腕皮肤表面温度，不是核心体温，不能当发热判断，"
            + "受被窝、室温与佩戴松紧影响；只和自己的历史比。"
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current) -> WristTemperatureTrend {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -28, to: today) ?? today
        let recentStart = calendar.date(byAdding: .day, value: -14, to: today) ?? today
        // 完整日口径：今天未过完不进窗，未来点由 daily 剔除。
        let daily = heartPhase4Daily(points, now: now, calendar: calendar)
            .filter { $0.day >= windowStart && $0.day < today }
        let recent = daily.filter { $0.day >= recentStart }
        let prior = daily.filter { $0.day < recentStart }
        let values = daily.map(\.value).sorted()
        func percentile(_ fraction: Double) -> Double? {
            guard values.count >= 7 else { return nil }
            let rank = fraction * Double(values.count - 1)
            let lower = Int(rank.rounded(.down))
            let upper = min(lower + 1, values.count - 1)
            return values[lower] + (values[upper] - values[lower]) * (rank - Double(lower))
        }
        return WristTemperatureTrend(
            recordedDays: daily.count,
            latestValue: daily.last?.value,
            latestAgeDays: daily.last.map {
                calendar.dateComponents([.day], from: $0.day, to: today).day ?? 0
            },
            recentMedian: heartPhase4Median(recent.map(\.value)),
            recentDays: recent.count,
            priorMedian: heartPhase4Median(prior.map(\.value)),
            priorDays: prior.count,
            typicalLow: percentile(0.25), typicalHigh: percentile(0.75))
    }
}
