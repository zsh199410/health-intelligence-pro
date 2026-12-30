import Foundation

// Build 107 线B：心电七期（分类年龄周历、测量周历拆分）。
// 口径：分类是苹果系统对单次测量的标注，这里只计数、不解释含义、不作诊断；
// 年龄与周次只说明记录新不新，工作日/周末拆分只描述测量习惯；
// 无记录明说，不填零、不冒充正常。页面只读近 90 天，更早记录不在这批数据里。

/// 分类年龄周历：每个系统分类最近一条落在第几周（本周为 0、上周为 1……），
/// 附近 4 个完整周与此前 4 周条数对照。按最近一条年龄升序排列。
/// 与五期分类年龄分布的区别：这里以周为粒度看每个分类最后出现在哪一周，
/// 并对照近 4 周与此前 4 周；与六期分类周历的区别：这里按分类排，不按周排。
public struct ECGClassificationAgeWeeklyCalendar: Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public let classification: String
        public let totalCount: Int
        /// 最近一条距今天数（整天，今天为 0）。
        public let latestAgeDays: Int
        /// 最近一条所在周距本周的周数（本周 0、上周 1，余类推）。
        public let latestWeekOffset: Int
        public let currentWeekCount: Int
        public let recentFourWeekCount: Int
        public let earlierFourWeekCount: Int
        public var id: String { classification }

        public var lineText: String {
            let when = latestAgeDays == 0 ? "最近一条是今天"
                : "最近一条 \(latestAgeDays) 天前"
            let week = latestWeekOffset == 0 ? "就在本周"
                : "在 \(latestWeekOffset) 周前那一周"
            return "\(totalCount) 条 · \(when)（\(week)）"
                + " · 本周 \(currentWeekCount) 条"
                + " · 近 4 个完整周 \(recentFourWeekCount) 条"
                + " · 此前 4 周 \(earlierFourWeekCount) 条"
        }
    }

    /// 按最近一条年龄升序（越新越靠前），并列按条数降序、名称升序。
    public let rows: [Row]
    public let totalCount: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalCount > 0 else {
            return "还没有心电记录，分类年龄周历无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。"
        }
        let fresh = rows.filter { $0.latestAgeDays < 7 }.count
        let stale = rows.filter { $0.latestAgeDays >= 28 }
        var parts = ["共 \(totalCount) 条、\(rows.count) 类"]
        parts.append("近 7 天内出现过的有 \(fresh) 类")
        if stale.isEmpty {
            parts.append("没有哪一类超过 4 周没出现")
        } else {
            parts.append("超过 4 周没出现的是"
                + stale.map(\.classification).joined(separator: "、"))
        }
        var text = parts.joined(separator: " · ")
            + "。周次只说明每个分类最后出现在哪一周，某类久没出现不代表心脏正常，"
            + "也不代表它不会再出现；分类是苹果系统对单次测量的标注，"
            + "这里只计数、不解释含义、不作诊断。本页只读近 90 天，"
            + "更早的测量不在这批数据里。"
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationAgeWeeklyCalendar {
        let valid = records.filter { $0.recordedAt <= now }
        let today = calendar.startOfDay(for: now)
        let currentStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start
            ?? today
        func weekOffset(of date: Date) -> Int {
            let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start
                ?? calendar.startOfDay(for: date)
            let days = calendar.dateComponents([.day], from: start,
                                               to: currentStart).day ?? 0
            return max(0, days / 7)
        }
        var grouped: [String: [ECGSummary]] = [:]
        for record in valid {
            grouped[record.classification, default: []].append(record)
        }
        let rows = grouped.map { name, items -> Row in
            let latest = items.map(\.recordedAt).max() ?? now
            let age = max(0, calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: latest),
                to: today).day ?? 0)
            let offsets = items.map { weekOffset(of: $0.recordedAt) }
            return Row(
                classification: name,
                totalCount: items.count,
                latestAgeDays: age,
                latestWeekOffset: weekOffset(of: latest),
                currentWeekCount: offsets.filter { $0 == 0 }.count,
                recentFourWeekCount: offsets.filter { $0 >= 1 && $0 <= 4 }.count,
                earlierFourWeekCount: offsets.filter { $0 >= 5 && $0 <= 8 }.count)
        }.sorted {
            if $0.latestAgeDays != $1.latestAgeDays {
                return $0.latestAgeDays < $1.latestAgeDays
            }
            if $0.totalCount != $1.totalCount {
                return $0.totalCount > $1.totalCount
            }
            return $0.classification < $1.classification
        }
        return ECGClassificationAgeWeeklyCalendar(
            rows: rows,
            totalCount: valid.count,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}

/// 测量周历拆分：8 个完整自然周 + 本周至今，逐周拆工作日（周一至周五）
/// 与周末的条数和有测天数；近 4 vs 此前 4 完整周工作日占比对照。
/// 与五期测量周历的区别：这里看工作日/周末构成占比如何变，
/// 不看总条数与最长间隔；本周不与整周比。
public struct ECGMeasurementWeeklySplit: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public let weekStart: Date
        public let weekdayCount: Int
        public let weekendCount: Int
        public let weekdayMeasuredDays: Int
        public let weekendMeasuredDays: Int
        public let isCurrentWeek: Bool
        public var id: Date { weekStart }

        public var count: Int { weekdayCount + weekendCount }

        /// 工作日条数占该周条数百分比（四舍五入）；无记录为 nil。
        public var weekdaySharePercent: Int? {
            guard count > 0 else { return nil }
            return Int((Double(weekdayCount) / Double(count) * 100).rounded())
        }

        public func lineText(calendar: Calendar) -> String {
            let month = calendar.component(.month, from: weekStart)
            let day = calendar.component(.day, from: weekStart)
            let label = isCurrentWeek ? "本周至今（\(month)月\(day)日起）"
                                      : "\(month)月\(day)日起一周"
            guard count > 0, let weekdaySharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：工作日 \(weekdayCount) 条（\(weekdayMeasuredDays) 天）"
                + " · 周末 \(weekendCount) 条（\(weekendMeasuredDays) 天）"
                + " · 工作日约占 \(weekdaySharePercent)%"
        }
    }

    /// 8 个完整周在前、本周至今在最后。
    public let weeks: [Week]
    public let totalCount: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let full = weeks.filter { !$0.isCurrentWeek }
        guard totalCount > 0 else {
            return "最近 \(full.count) 个完整周和本周至今都没有心电记录，"
                + "测量周历拆分无从统计。没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["共 \(totalCount) 条"]
        if full.count == 8 {
            let recent = full.suffix(4)
            let earlier = full.prefix(4)
            let recentWeekday = recent.reduce(0) { $0 + $1.weekdayCount }
            let recentTotal = recent.reduce(0) { $0 + $1.count }
            let earlierWeekday = earlier.reduce(0) { $0 + $1.weekdayCount }
            let earlierTotal = earlier.reduce(0) { $0 + $1.count }
            if recentTotal >= 4 && earlierTotal >= 4 {
                let recentShare = Double(recentWeekday) / Double(recentTotal) * 100
                let earlierShare = Double(earlierWeekday) / Double(earlierTotal) * 100
                let diff = recentShare - earlierShare
                let recentText = Int(recentShare.rounded())
                let earlierText = Int(earlierShare.rounded())
                if abs(diff) < 5 {
                    parts.append("近 4 个完整周工作日约占 \(recentText)%"
                        + "，此前 4 周约 \(earlierText)%，基本接近")
                } else if diff > 0 {
                    parts.append("近 4 个完整周工作日约占 \(recentText)%"
                        + "，比此前 4 周的约 \(earlierText)% 高约 \(Int(diff.rounded())) 个百分点")
                } else {
                    parts.append("近 4 个完整周工作日约占 \(recentText)%"
                        + "，比此前 4 周的约 \(earlierText)% 低约 \(Int((-diff).rounded())) 个百分点")
                }
            } else {
                parts.append("近 4 周或此前 4 周条数太少，先不比较工作日占比")
            }
        }
        var text = parts.joined(separator: " · ")
            + "。工作日与周末的拆分只描述测量习惯，不证明工作或休息是原因，"
            + "也不评价该不该测；本周还没过完，单独列出不与整周比，"
            + "没测的周只说明没测，不代表心脏正常。有不适请及时就医。"
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementWeeklySplit {
        let currentStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start
            ?? calendar.startOfDay(for: now)
        var starts: [Date] = []
        for offset in stride(from: 8, through: 0, by: -1) {
            if let start = calendar.date(byAdding: .day, value: -7 * offset,
                                         to: currentStart) {
                starts.append(start)
            }
        }
        let windowStart = starts.first ?? currentStart
        let inWindow = records.filter {
            $0.recordedAt >= windowStart && $0.recordedAt <= now
        }
        let weeks = starts.enumerated().map { index, start -> Week in
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let inWeek = inWindow.filter {
                $0.recordedAt >= start && $0.recordedAt < end
            }
            // weekday: 1=周日 … 7=周六；周末为 1 与 7。
            let weekday = inWeek.filter {
                let day = calendar.component(.weekday, from: $0.recordedAt)
                return day >= 2 && day <= 6
            }
            let weekend = inWeek.filter {
                let day = calendar.component(.weekday, from: $0.recordedAt)
                return day == 1 || day == 7
            }
            func measuredDays(_ items: [ECGSummary]) -> Int {
                Set(items.map { calendar.startOfDay(for: $0.recordedAt) }).count
            }
            return Week(
                weekStart: start,
                weekdayCount: weekday.count,
                weekendCount: weekend.count,
                weekdayMeasuredDays: measuredDays(weekday),
                weekendMeasuredDays: measuredDays(weekend),
                isCurrentWeek: index == starts.count - 1)
        }
        return ECGMeasurementWeeklySplit(
            weeks: weeks,
            totalCount: inWindow.count,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}
