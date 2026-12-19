import Foundation

// Build 81 线A：心电页深化（测量节奏周历、分类构成月对比）。
// 口径：苹果系统分类只计数、只比构成，不作医学解释、不生成诊断；
// 节奏只描述测量行为，不评价测得够不够；无记录不填零、不冒充正常。

/// 心电测量节奏周历：最近若干个自然周逐周数条数与有测天数。
/// 本周尚未过完，单独标注「本周至今」，不与整周直接比多少。
public struct ECGWeeklyCalendar: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        /// 该周第一天的零点（按传入日历的周起始）。
        public let weekStart: Date
        public let count: Int
        /// 该周内有测量的不同自然日数。
        public let measuredDays: Int
        public let isCurrentWeek: Bool
        public var id: Date { weekStart }

        public func lineText(calendar: Calendar) -> String {
            let month = calendar.component(.month, from: weekStart)
            let day = calendar.component(.day, from: weekStart)
            let label = isCurrentWeek ? "本周至今（\(month)月\(day)日起）"
                                      : "\(month)月\(day)日起一周"
            if count == 0 {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条 · 有测 \(measuredDays) 天"
        }
    }

    /// 由旧到新排列，最后一周是本周。
    public let weeks: [Week]
    public let totalCount: Int
    /// 含本周在内、往回数连续有记录的周数；本周没测则为 0。
    public let currentStreakWeeks: Int
    /// 窗口内最长连续无记录周数（不含本周，本周还没过完不算空档）。
    public let longestEmptyStreakWeeks: Int
    /// 已过完的整周的周均条数；没有整周时为 nil。
    public let averagePerFullWeek: Double?

    public var summaryLine: String {
        guard totalCount > 0 else {
            return "最近 \(weeks.count) 周没有可读取的心电记录。没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["最近 \(weeks.count) 周共 \(totalCount) 条"]
        if let averagePerFullWeek {
            parts.append(String(format: "整周平均每周 %.1f 条", averagePerFullWeek))
        }
        if currentStreakWeeks > 1 {
            parts.append("已连续 \(currentStreakWeeks) 周都有测量")
        } else if currentStreakWeeks == 1 {
            parts.append("本周已有测量")
        } else {
            parts.append("本周至今还没测")
        }
        if longestEmptyStreakWeeks > 1 {
            parts.append("期间最长连续 \(longestEmptyStreakWeeks) 周没测")
        }
        return parts.joined(separator: " · ")
            + "。节奏只描述测量行为，不评价测得够不够。"
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current,
                                 weekCount: Int = 8) -> ECGWeeklyCalendar {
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
        let windowStart = starts.first ?? currentWeekStart
        let inWindow = records.filter { $0.recordedAt >= windowStart && $0.recordedAt <= now }
        var weeks: [Week] = []
        for (index, start) in starts.enumerated() {
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let inWeek = inWindow.filter { $0.recordedAt >= start && $0.recordedAt < end }
            let days = Set(inWeek.map { calendar.startOfDay(for: $0.recordedAt) })
            weeks.append(Week(weekStart: start,
                              count: inWeek.count,
                              measuredDays: days.count,
                              isCurrentWeek: index == starts.count - 1))
        }
        var streak = 0
        for week in weeks.reversed() {
            if week.count > 0 { streak += 1 } else { break }
        }
        var longestEmpty = 0
        var runningEmpty = 0
        for week in weeks.dropLast() {
            if week.count == 0 {
                runningEmpty += 1
                longestEmpty = max(longestEmpty, runningEmpty)
            } else {
                runningEmpty = 0
            }
        }
        let fullWeeks = weeks.dropLast()
        let average = fullWeeks.isEmpty ? nil
            : Double(fullWeeks.reduce(0) { $0 + $1.count }) / Double(fullWeeks.count)
        return ECGWeeklyCalendar(weeks: weeks,
                                 totalCount: inWindow.count,
                                 currentStreakWeeks: streak,
                                 longestEmptyStreakWeeks: longestEmpty,
                                 averagePerFullWeek: average)
    }
}

/// 心电分类构成月对比：本月至今对照上月整月。
/// 本月还没过完，条数不能直接比多少；占比可对照，但条数少时波动大。
public struct ECGMonthlyComparison: Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public let classification: String
        public let thisMonthCount: Int
        public let lastMonthCount: Int
        /// 该月无记录时为 nil，不填零占比。
        public let thisMonthShare: Double?
        public let lastMonthShare: Double?
        public var id: String { classification }

        public var shareDeltaPoints: Double? {
            guard let thisMonthShare, let lastMonthShare else { return nil }
            return (thisMonthShare - lastMonthShare) * 100
        }

        public var lineText: String {
            var text = "本月 \(thisMonthCount) 条 · 上月 \(lastMonthCount) 条"
            if let delta = shareDeltaPoints {
                let rounded = Int(delta.rounded())
                if rounded == 0 {
                    text += " · 占比基本持平"
                } else if rounded > 0 {
                    text += " · 占比升 \(rounded) 个百分点"
                } else {
                    text += " · 占比降 \(-rounded) 个百分点"
                }
            }
            return text
        }
    }

    public let thisMonthTotal: Int
    public let lastMonthTotal: Int
    /// 本月已过的天数（含今天）。
    public let elapsedDaysThisMonth: Int
    public let rows: [Row]

    public var isComparable: Bool { thisMonthTotal > 0 && lastMonthTotal > 0 }

    public var summaryLine: String {
        if thisMonthTotal == 0 && lastMonthTotal == 0 {
            return "本月和上月都没有可读取的心电记录，构成无从比较。没有记录不代表心脏正常，只是没测或没同步。"
        }
        if lastMonthTotal == 0 {
            return "本月至今 \(thisMonthTotal) 条，上月没有记录，构成变化无从比较。"
        }
        if thisMonthTotal == 0 {
            return "本月至今还没有记录，上月有 \(lastMonthTotal) 条。没测不等于变好或变差。"
        }
        return "本月已过 \(elapsedDaysThisMonth) 天共 \(thisMonthTotal) 条，上月整月 \(lastMonthTotal) 条。本月还没过完，条数别直接比多少；分类是苹果系统对单次测量的标注，这里只比构成，不作诊断。"
    }

    public static func compare(records: [ECGSummary],
                               now: Date = Date(),
                               calendar: Calendar = .current) -> ECGMonthlyComparison {
        let thisMonthStart = calendar.dateInterval(of: .month, for: now)?.start
            ?? calendar.startOfDay(for: now)
        let lastMonthStart = calendar.date(byAdding: .month, value: -1,
                                           to: thisMonthStart) ?? thisMonthStart
        var thisMonth: [String: Int] = [:]
        var lastMonth: [String: Int] = [:]
        for record in records where record.recordedAt <= now {
            if record.recordedAt >= thisMonthStart {
                thisMonth[record.classification, default: 0] += 1
            } else if record.recordedAt >= lastMonthStart {
                lastMonth[record.classification, default: 0] += 1
            }
        }
        let thisTotal = thisMonth.values.reduce(0, +)
        let lastTotal = lastMonth.values.reduce(0, +)
        let names = Set(thisMonth.keys).union(lastMonth.keys)
        let rows = names.map { name in
            Row(classification: name,
                thisMonthCount: thisMonth[name] ?? 0,
                lastMonthCount: lastMonth[name] ?? 0,
                thisMonthShare: thisTotal > 0
                    ? Double(thisMonth[name] ?? 0) / Double(thisTotal) : nil,
                lastMonthShare: lastTotal > 0
                    ? Double(lastMonth[name] ?? 0) / Double(lastTotal) : nil)
        }.sorted {
            if $0.thisMonthCount != $1.thisMonthCount {
                return $0.thisMonthCount > $1.thisMonthCount
            }
            if $0.lastMonthCount != $1.lastMonthCount {
                return $0.lastMonthCount > $1.lastMonthCount
            }
            return $0.classification < $1.classification
        }
        return ECGMonthlyComparison(
            thisMonthTotal: thisTotal,
            lastMonthTotal: lastTotal,
            elapsedDaysThisMonth: calendar.component(.day, from: now),
            rows: rows)
    }
}
