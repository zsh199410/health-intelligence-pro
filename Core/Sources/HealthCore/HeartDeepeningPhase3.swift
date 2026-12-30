import Foundation

// Build 87 线A：心脏三期（心率区间停留周历、血氧周历与最近一夜对照）。
// 口径：输入均为按自然日汇总的日值（trend 日均），不是日内逐时采样；
// 「停留」按天数计、明示不是运动区间时长；血氧日均含白天采样，
// 不等于逐夜血氧，逐夜样本只有最近一夜，明示不冒充逐夜趋势；
// 无记录不填零、不冒充正常；只和自己的历史比，不套外部阈值判好坏，
// 不作诊断。

private func heartPhase3Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 按自然日分组、每天取中位数；未来点与非正值剔除。
private func heartPhase3Daily(_ points: [TrendPoint], now: Date,
                              calendar: Calendar) -> [(day: Date, value: Double)] {
    var byDay: [Date: [Double]] = [:]
    for point in points where point.value.isFinite && point.value > 0
        && point.recordedAt <= now {
        byDay[calendar.startOfDay(for: point.recordedAt), default: []].append(point.value)
    }
    return byDay.compactMap { day, values in
        heartPhase3Median(values).map { (day: day, value: $0) }
    }.sorted { $0.day < $1.day }
}

/// 最近若干个自然周的周起始日，由旧到新，最后一周是本周。
private func heartPhase3WeekStarts(now: Date, calendar: Calendar,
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

private func heartPhase3WeekLabel(weekStart: Date, isCurrentWeek: Bool,
                                  calendar: Calendar) -> String {
    let month = calendar.component(.month, from: weekStart)
    let day = calendar.component(.day, from: weekStart)
    return isCurrentWeek ? "本周至今（\(month)月\(day)日起）"
                         : "\(month)月\(day)日起一周"
}

// MARK: - 心率区间停留周历

/// 日均心率最近若干个自然周的逐周落区天数：每周日均落在
/// 低于 60 / 60–79 / 80–99 / 100 及以上各区间的天数与主导区。
/// 这是「日均值落在哪一区」的天数分布，看不出一天内在各区间的时长，
/// 也不是运动心率区间。本周未过完单独标注，不与整周直接比。
public struct HeartRateZoneWeeklyCalendar: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public let weekStart: Date
        public let recordedDays: Int
        /// 四个区间（低于 60、60–79、80–99、100 及以上）的落区天数。
        public let zoneDayCounts: [Int]
        /// 落区天数最多的区间下标；并列时取较低区间；无记录为 nil。
        public let dominantZoneIndex: Int?
        /// 该周日均心率中位数；无记录为 nil，不填零。
        public let medianDailyRate: Double?
        public let isCurrentWeek: Bool
        public var id: Date { weekStart }

        public static let zoneLabels = ["低于 60", "60–79", "80–99", "100 及以上"]

        public func lineText(calendar: Calendar) -> String {
            let label = heartPhase3WeekLabel(weekStart: weekStart,
                                             isCurrentWeek: isCurrentWeek,
                                             calendar: calendar)
            guard recordedDays > 0, let dominantZoneIndex else {
                return "\(label)：没有记录"
            }
            let distribution = zip(Self.zoneLabels, zoneDayCounts)
                .filter { $0.1 > 0 }
                .map { "\($0.0) \($0.1) 天" }
                .joined(separator: "、")
            var text = "\(label)：有记录 \(recordedDays) 天，\(distribution)，"
                + "多落在\(Self.zoneLabels[dominantZoneIndex])"
            if let medianDailyRate {
                text += String(format: "，日均中位数 %.0f 次/分",
                               medianDailyRate.rounded())
            }
            return text
        }
    }

    /// 由旧到新排列，最后一周是本周。
    public let weeks: [Week]
    public let weeksWithData: Int
    /// 最早与最近整周（各至少 3 天）主导区下标；不足为 nil。
    public let earliestFullWeekDominant: Int?
    public let latestFullWeekDominant: Int?

    public var summaryLine: String {
        guard weeksWithData > 0 else {
            return "最近 \(weeks.count) 周没有可读取的日均心率，区间停留周历无从统计。没有记录不代表心率正常，只是没数据。"
        }
        var text = "最近 \(weeks.count) 周有 \(weeksWithData) 周有记录，按每天的平均值落区计天数，"
            + "不是一天内在各区间的停留时长，也不是运动心率区间；本周未过完不与整周直接比。"
        if let earliestFullWeekDominant, let latestFullWeekDominant {
            if earliestFullWeekDominant == latestFullWeekDominant {
                text += "最近整周与窗口内最早整周多落在同一区间（\(Week.zoneLabels[latestFullWeekDominant])）。"
            } else {
                text += "窗口内最早整周多落在\(Week.zoneLabels[earliestFullWeekDominant])，"
                    + "最近整周多落在\(Week.zoneLabels[latestFullWeekDominant])；"
                    + "日均落区受活动量、佩戴与身体状态影响，只描述分布变化，不下结论。"
            }
        } else {
            text += "有足够记录的整周不足两周，暂不比较周间落区变化。"
        }
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current,
                                 weekCount: Int = 8) -> HeartRateZoneWeeklyCalendar {
        let starts = heartPhase3WeekStarts(now: now, calendar: calendar,
                                           weekCount: weekCount)
        let windowStart = starts.first ?? calendar.startOfDay(for: now)
        let daily = heartPhase3Daily(points, now: now, calendar: calendar)
            .filter { $0.day >= windowStart }
        let bounds: [(lower: Double, upper: Double)] = [
            (0, 60), (60, 80), (80, 100), (100, .infinity)
        ]
        func zoneIndex(_ value: Double) -> Int {
            bounds.firstIndex { value >= $0.lower && value < $0.upper }
                ?? bounds.count - 1
        }
        var weeks: [Week] = []
        for (index, start) in starts.enumerated() {
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let inWeek = daily.filter { $0.day >= start && $0.day < end }
            var counts = [Int](repeating: 0, count: bounds.count)
            for entry in inWeek { counts[zoneIndex(entry.value)] += 1 }
            var dominant: Int?
            if !inWeek.isEmpty {
                // 并列取较低区间：严格大于才替换。
                var best = 0
                for candidate in counts.indices where counts[candidate] > counts[best] {
                    best = candidate
                }
                dominant = best
            }
            weeks.append(Week(weekStart: start,
                              recordedDays: inWeek.count,
                              zoneDayCounts: counts,
                              dominantZoneIndex: dominant,
                              medianDailyRate: heartPhase3Median(inWeek.map(\.value)),
                              isCurrentWeek: index == starts.count - 1))
        }
        let fullWeeks = weeks.dropLast().filter { $0.recordedDays >= 3 }
        let comparable = fullWeeks.count >= 2
        return HeartRateZoneWeeklyCalendar(
            weeks: weeks,
            weeksWithData: weeks.filter { $0.recordedDays > 0 }.count,
            earliestFullWeekDominant: comparable
                ? fullWeeks.first?.dominantZoneIndex : nil,
            latestFullWeekDominant: comparable
                ? fullWeeks.last?.dominantZoneIndex : nil)
    }
}

// MARK: - 血氧周历与最近一夜对照

/// 血氧日均最近若干个自然周的逐周中位数与最低日均，
/// 并与最近一夜睡眠窗内最新样本对照。
/// 日均是全天采样平均（含白天），不等于夜间水平；逐夜样本
/// 目前只有最近一夜，不冒充逐夜趋势。不设阈值判正常与否。
public struct OxygenWeeklyCalendar: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public let weekStart: Date
        public let recordedDays: Int
        /// 该周日均血氧中位数（百分比）；无记录为 nil，不填零。
        public let medianDaily: Double?
        /// 该周最低日均（百分比）；无记录为 nil。
        public let minDaily: Double?
        public let isCurrentWeek: Bool
        public var id: Date { weekStart }

        public func lineText(calendar: Calendar) -> String {
            let label = heartPhase3WeekLabel(weekStart: weekStart,
                                             isCurrentWeek: isCurrentWeek,
                                             calendar: calendar)
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：日均中位数 %.0f%% · 有记录 %d 天",
                              label, medianDaily.rounded(), recordedDays)
            if let minDaily {
                text += String(format: " · 最低日均 %.0f%%", minDaily.rounded())
            }
            return text
        }
    }

    /// 由旧到新排列，最后一周是本周。
    public let weeks: [Week]
    public let weeksWithData: Int
    public let recordedDays: Int
    /// 窗口内全部日均的中位数（百分比）；无记录为 nil。
    public let overallMedianDaily: Double?
    /// 最近一夜睡眠窗内最新样本（百分比）；无睡眠窗或窗内无样本为 nil。
    public let latestNight: Double?

    /// 最近一夜样本与窗口日均中位数之差（百分点）；任一缺失为 nil。
    public var latestNightDeltaPoints: Double? {
        guard let latestNight, let overallMedianDaily else { return nil }
        return latestNight - overallMedianDaily
    }

    public var summaryLine: String {
        guard recordedDays > 0, let overallMedianDaily else {
            var text = "最近 \(weeks.count) 周没有可读取的血氧日均记录。没有记录不代表正常，只是没测或没同步。"
            if let latestNight {
                text += String(format: "最近一夜睡眠中最新样本 %.0f%%，单次样本受佩戴与姿势影响，不据此判断是否缺氧。",
                               latestNight.rounded())
            }
            return text
        }
        var text = String(format: "最近 %d 周共 %d 天有记录，日均中位数 %.0f%%，逐周看走向，本周未过完不与整周直接比。",
                          weeks.count, recordedDays, overallMedianDaily.rounded())
        if let latestNight, let delta = latestNightDeltaPoints {
            let rounded = Int(delta.rounded())
            text += String(format: "最近一夜睡眠中最新样本 %.0f%%", latestNight.rounded())
            if rounded == 0 {
                text += "，与日均中位数基本持平。"
            } else if rounded > 0 {
                text += "，比日均中位数高 \(rounded) 个百分点。"
            } else {
                text += "，比日均中位数低 \(-rounded) 个百分点。"
            }
        } else {
            text += "最近一夜没有睡眠窗内样本。"
        }
        text += "日均是全天采样平均（含白天），不等于夜间水平；逐夜样本目前只有最近一夜，"
            + "不冒充逐夜趋势，单次样本受佩戴与姿势影响，不据此判断是否缺氧。"
        return text
    }

    public static func summarize(points: [TrendPoint],
                                 latestNightOxygen: Double?,
                                 now: Date = Date(),
                                 calendar: Calendar = .current,
                                 weekCount: Int = 8) -> OxygenWeeklyCalendar {
        let starts = heartPhase3WeekStarts(now: now, calendar: calendar,
                                           weekCount: weekCount)
        let windowStart = starts.first ?? calendar.startOfDay(for: now)
        // 血氧在目录里可能是 0–1 小数或百分比，统一成百分比再展示。
        func normalized(_ value: Double) -> Double {
            value <= 1.5 ? value * 100 : value
        }
        let daily = heartPhase3Daily(points, now: now, calendar: calendar)
            .filter { $0.day >= windowStart }
            .map { (day: $0.day, value: normalized($0.value)) }
        var weeks: [Week] = []
        for (index, start) in starts.enumerated() {
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let inWeek = daily.filter { $0.day >= start && $0.day < end }
            weeks.append(Week(weekStart: start,
                              recordedDays: inWeek.count,
                              medianDaily: heartPhase3Median(inWeek.map(\.value)),
                              minDaily: inWeek.map(\.value).min(),
                              isCurrentWeek: index == starts.count - 1))
        }
        return OxygenWeeklyCalendar(
            weeks: weeks,
            weeksWithData: weeks.filter { $0.recordedDays > 0 }.count,
            recordedDays: daily.count,
            overallMedianDaily: heartPhase3Median(daily.map(\.value)),
            latestNight: latestNightOxygen.flatMap { value -> Double? in
                guard value.isFinite && value > 0 else { return nil }
                return normalized(value)
            })
    }
}
