import Foundation

// Build 97 线A：心脏五期（心率季节趋势、血氧完整周周历）。
// 口径：输入均为按自然日汇总的日值；心率日均含活动时段，
// 季节差多与活动量、气温、佩戴有关，不代表心脏好坏；
// 血氧日均含白天采样，最低日均不是夜间最低值；
// 无记录不填零、不冒充正常；只和自己的历史比，
// 不套外部阈值判好坏，不作诊断。

private func heartPhase5Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 按自然日分组取日中位数；未来点单独计数返回。
private func heartPhase5Daily(_ points: [TrendPoint], now: Date,
                              calendar: Calendar)
    -> (days: [(day: Date, value: Double)], futureExcluded: Int) {
    var byDay: [Date: [Double]] = [:]
    var future = 0
    for point in points where point.value.isFinite && point.value > 0 {
        if point.recordedAt > now { future += 1; continue }
        byDay[calendar.startOfDay(for: point.recordedAt), default: []]
            .append(point.value)
    }
    let days = byDay.compactMap { day, values in
        heartPhase5Median(values).map { (day: day, value: $0) }
    }.sorted { $0.day < $1.day }
    return (days, future)
}

/// 季节序号：春 3–5 / 夏 6–8 / 秋 9–11 / 冬 12–2（冬以起始 12 月年份命名）。
private func heartPhase5SeasonIndex(_ date: Date, calendar: Calendar) -> Int {
    let year = calendar.component(.year, from: date)
    let month = calendar.component(.month, from: date)
    let season: Int
    let seasonYear: Int
    switch month {
    case 3...5: season = 0; seasonYear = year
    case 6...8: season = 1; seasonYear = year
    case 9...11: season = 2; seasonYear = year
    case 12: season = 3; seasonYear = year
    default: season = 3; seasonYear = year - 1
    }
    return seasonYear * 4 + season
}

private func heartPhase5SeasonLabel(_ index: Int) -> String {
    let year = index / 4
    switch index % 4 {
    case 0: return "\(year)年春（3–5月）"
    case 1: return "\(year)年夏（6–8月）"
    case 2: return "\(year)年秋（9–11月）"
    default: return "\(year)年冬（12–2月）"
    }
}

// MARK: - 心率季节趋势

/// 最近五个自然季逐季日均心率中位数，本季与上一季、去年同季对照。
/// 日均含活动时段，季节差不代表心脏好坏；本季未过完不与整季直比条数。
public struct HeartRateSeasonalTrend: Sendable {
    public struct Season: Equatable, Sendable, Identifiable {
        public let index: Int
        public let recordedDays: Int
        public let medianDaily: Double?
        public let isCurrentSeason: Bool
        public var id: Int { index }
        public var label: String { heartPhase5SeasonLabel(index) }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            return String(format: "%@%@：日均中位数 %.0f 次/分 · 有记录 %d 天",
                          label, isCurrentSeason ? "（本季至今）" : "",
                          medianDaily, recordedDays)
        }
    }

    public let seasons: [Season]
    public let futureExcluded: Int

    public var summaryLine: String {
        let current = seasons.last
        guard let current, current.recordedDays > 0,
              let currentMedian = current.medianDaily else {
            var text = "本季还没有可读取的日均心率记录，季节趋势无从对照。没有记录不代表心率正常，只是没测或没同步。"
            if futureExcluded > 0 {
                text += "另有 \(futureExcluded) 条记录时间在未来，未计入。"
            }
            return text
        }
        var text = String(format: "本季至今日均中位数 %.0f 次/分（%d 天有记录）。",
                          currentMedian, current.recordedDays)
        text += comparison(current: current, other: seasons.dropLast().last,
                           name: "上一季")
        text += comparison(current: current, other: seasons.first,
                           name: "去年同季")
        text += "日均含活动时段，季节差多与活动量、气温和佩戴有关，只看自己的走向，不代表心脏好坏。本季未过完，记录天数不能与整季直接比。"
        if futureExcluded > 0 {
            text += "另有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    private func comparison(current: Season, other: Season?,
                            name: String) -> String {
        guard let other, let currentMedian = current.medianDaily,
              let otherMedian = other.medianDaily,
              current.recordedDays >= 7, other.recordedDays >= 7 else {
            return "与\(name)比：两边各满 7 天记录才对照，目前还不够。"
        }
        let diff = currentMedian - otherMedian
        if abs(diff) < 2 {
            return String(format: "与%@比基本接近（差 %.0f 次/分）。", name, diff)
        }
        return diff > 0
            ? String(format: "与%@比高约 %.0f 次/分。", name, diff)
            : String(format: "与%@比低约 %.0f 次/分。", name, -diff)
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateSeasonalTrend {
        let (days, future) = heartPhase5Daily(points, now: now,
                                              calendar: calendar)
        let currentIndex = heartPhase5SeasonIndex(now, calendar: calendar)
        let seasons = (0..<5).map { offset -> Season in
            let index = currentIndex - 4 + offset
            let values = days.filter {
                heartPhase5SeasonIndex($0.day, calendar: calendar) == index
            }.map(\.value)
            return Season(index: index, recordedDays: values.count,
                          medianDaily: heartPhase5Median(values),
                          isCurrentSeason: offset == 4)
        }
        return HeartRateSeasonalTrend(seasons: seasons,
                                      futureExcluded: future)
    }
}

// MARK: - 血氧完整周周历

/// 最近 8 个完整周 + 本周至今逐周血氧日均中位数与最低日均，
/// 近 4 与此前 4 个完整周对照。与三期周历区别：只看完整周对照
/// 与最低日均；最低日均含白天采样，不是夜间最低值。
public struct OxygenCompleteWeekCalendar: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public let weekStart: Date
        public let recordedDays: Int
        public let medianDaily: Double?
        public let minDaily: Double?
        public let isCurrentWeek: Bool
        public var id: Date { weekStart }

        public func lineText(calendar: Calendar) -> String {
            let month = calendar.component(.month, from: weekStart)
            let day = calendar.component(.day, from: weekStart)
            let label = isCurrentWeek ? "本周至今（\(month)月\(day)日起）"
                                      : "\(month)月\(day)日起一周"
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：日均中位数 %.1f%% · 有记录 %d 天",
                              label, medianDaily, recordedDays)
            if let minDaily {
                text += String(format: " · 最低日均 %.1f%%", minDaily)
            }
            return text
        }
    }

    /// 由旧到新，最后一周是本周（未过完）。
    public let weeks: [Week]
    public let futureExcluded: Int

    public var summaryLine: String {
        let complete = Array(weeks.dropLast())
        let recentValues = complete.suffix(4).compactMap(\.medianDaily)
        let earlierValues = complete.prefix(4).compactMap(\.medianDaily)
        let recentDays = complete.suffix(4).map(\.recordedDays).reduce(0, +)
        let earlierDays = complete.prefix(4).map(\.recordedDays).reduce(0, +)
        var text: String
        if recentDays >= 8, earlierDays >= 8,
           let recentMedian = heartPhase5Median(recentValues),
           let earlierMedian = heartPhase5Median(earlierValues) {
            let diff = recentMedian - earlierMedian
            if abs(diff) < 0.5 {
                text = String(format: "近 4 个完整周与此前 4 周比基本接近（周中位数 %.1f%% 对 %.1f%%）。",
                              recentMedian, earlierMedian)
            } else if diff > 0 {
                text = String(format: "近 4 个完整周周中位数 %.1f%%，比此前 4 周高约 %.1f 个百分点。",
                              recentMedian, diff)
            } else {
                text = String(format: "近 4 个完整周周中位数 %.1f%%，比此前 4 周低约 %.1f 个百分点。",
                              recentMedian, -diff)
            }
        } else if complete.allSatisfy({ $0.recordedDays == 0 }) {
            text = "最近 8 个完整周没有可读取的血氧日均记录。没有记录不代表血氧正常，只是没测或没同步。"
        } else {
            text = "完整周记录还不够（近 4 周与此前 4 周各满 8 天才对照），先逐周看，本周未过完不与整周直接比。"
        }
        text += "日均含白天采样，最低日均不是夜间最低值；只和自己的历史比，不套外部阈值判断。"
        if futureExcluded > 0 {
            text += "另有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenCompleteWeekCalendar {
        let (days, future) = heartPhase5Daily(points, now: now,
                                              calendar: calendar)
        let currentStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start
            ?? calendar.startOfDay(for: now)
        var weeks: [Week] = []
        for offset in stride(from: 8, through: 0, by: -1) {
            guard let start = calendar.date(byAdding: .day,
                                            value: -7 * offset,
                                            to: currentStart),
                  let end = calendar.date(byAdding: .day, value: 7,
                                          to: start) else { continue }
            let values = days.filter { $0.day >= start && $0.day < end }
                .map(\.value)
            weeks.append(Week(weekStart: start,
                              recordedDays: values.count,
                              medianDaily: heartPhase5Median(values),
                              minDaily: values.min(),
                              isCurrentWeek: offset == 0))
        }
        return OxygenCompleteWeekCalendar(weeks: weeks,
                                          futureExcluded: future)
    }
}
