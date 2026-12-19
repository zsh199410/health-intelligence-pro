import Foundation

// Build 97 线B：心电五期（测量周历、分类年龄分布）。
// 口径：分类是苹果系统对单次测量的标注，这里只计数、不解释含义、不作诊断；
// 周历与年龄只描述记录分布与新旧，不评价测得够不够；
// 无记录明说，不填零、不冒充正常。页面只读近 90 天，更早记录不在这批数据里。

/// 测量周历：8 个完整自然周逐周条数/有测天数/工作日与周末条数，
/// 本周至今单列不与整周比；近 4 vs 此前 4 完整周有测天数对照。
public struct ECGMeasurementWeeklyCalendar: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public let weekStart: Date
        public let count: Int
        public let measuredDays: Int
        public let weekdayCount: Int
        public let weekendCount: Int
        public let isCurrentWeek: Bool
        public var id: Date { weekStart }

        public func lineText(calendar: Calendar) -> String {
            let month = calendar.component(.month, from: weekStart)
            let day = calendar.component(.day, from: weekStart)
            let label = isCurrentWeek ? "本周至今（\(month)月\(day)日起）"
                                      : "\(month)月\(day)日起一周"
            guard count > 0 else { return "\(label)：没有记录" }
            return "\(label)：\(count) 条 · 有测 \(measuredDays) 天"
                + " · 工作日 \(weekdayCount) 条、周末 \(weekendCount) 条"
        }
    }

    /// 8 个完整周在前、本周至今在最后。
    public let weeks: [Week]
    public let totalCount: Int
    /// 窗口内相邻两次测量最长间隔（整天）；不足 2 条为 nil。
    public let longestGapDays: Int?
    public let futureExcluded: Int

    public var summaryLine: String {
        let full = weeks.filter { !$0.isCurrentWeek }
        guard totalCount > 0 else {
            return "最近 \(full.count) 个完整周和本周至今都没有心电记录，周历无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["共 \(totalCount) 条"]
        if full.count == 8 {
            let recent = full.suffix(4).reduce(0) { $0 + $1.measuredDays }
            let earlier = full.prefix(4).reduce(0) { $0 + $1.measuredDays }
            if recent == 0 && earlier == 0 {
                parts.append("8 个完整周都没有测量，先不比较")
            } else {
                parts.append("近 4 个完整周有测 \(recent) 天，此前 4 周 \(earlier) 天")
            }
        }
        if let longestGapDays {
            parts.append("相邻两次最长间隔 \(longestGapDays) 天")
        }
        var text = parts.joined(separator: " · ")
            + "。本周还没过完，单独列出不与整周比；周历只描述测量分布，不评价测得够不够，"
            + "有不适请及时就医，不要等测量节奏。"
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementWeeklyCalendar {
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
            let weekend = inWeek.filter {
                calendar.isDateInWeekend($0.recordedAt)
            }.count
            return Week(
                weekStart: start,
                count: inWeek.count,
                measuredDays: Set(inWeek.map {
                    calendar.startOfDay(for: $0.recordedAt)
                }).count,
                weekdayCount: inWeek.count - weekend,
                weekendCount: weekend,
                isCurrentWeek: index == starts.count - 1)
        }
        var longestGap: Int?
        let sorted = inWindow.map(\.recordedAt).sorted()
        if sorted.count >= 2 {
            longestGap = zip(sorted, sorted.dropFirst()).map {
                calendar.dateComponents([.day],
                                        from: calendar.startOfDay(for: $0),
                                        to: calendar.startOfDay(for: $1)).day ?? 0
            }.max()
        }
        return ECGMeasurementWeeklyCalendar(
            weeks: weeks,
            totalCount: inWindow.count,
            longestGapDays: longestGap,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}

/// 分类年龄分布：每个系统分类的条数、最近一条距今天数，
/// 以及记录按年龄分档（近 7 天 / 7–29 天前 / 30–89 天前 / 90 天及以上）的分布。
/// 年龄只说明记录新不新，不代表身体好坏。
public struct ECGClassificationAgeDistribution: Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public let classification: String
        public let count: Int
        /// 该分类最近一条距今天数（整天，今天为 0）。
        public let latestAgeDays: Int
        public let recentCount: Int      // 近 7 天（0–6 天前）
        public let monthCount: Int       // 7–29 天前
        public let quarterCount: Int     // 30–89 天前
        public let olderCount: Int       // 90 天及以上
        public var id: String { classification }

        public var lineText: String {
            let age = latestAgeDays == 0 ? "最近一条是今天"
                : "最近一条 \(latestAgeDays) 天前"
            return "\(count) 条 · \(age)"
                + " · 近7天 \(recentCount)、7–29天前 \(monthCount)"
                + "、30–89天前 \(quarterCount)、90天及以上 \(olderCount)"
        }
    }

    /// 按最近一条年龄升序（越新越靠前），并列按条数降序、名称升序。
    public let rows: [Row]
    public let totalCount: Int
    /// 各分类最近一条年龄的中位数；无记录为 nil。
    public let medianLatestAgeDays: Double?
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalCount > 0, let newest = rows.first else {
            return "还没有心电记录，分类年龄无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["共 \(totalCount) 条、\(rows.count) 类"]
        parts.append(newest.latestAgeDays == 0
            ? "最近一条是\(newest.classification)（今天）"
            : "最近一条是\(newest.classification)（\(newest.latestAgeDays) 天前）")
        if rows.count > 1, let oldest = rows.last, oldest.latestAgeDays > 0 {
            parts.append("最久没再出现的是\(oldest.classification)"
                + "（最近一条 \(oldest.latestAgeDays) 天前）")
        }
        var text = parts.joined(separator: " · ")
            + "。分类是苹果系统对单次测量的标注，这里只计数、不解释含义、不作诊断；"
            + "年龄只说明记录新不新，某类久没出现不代表它不会再出现，也不代表心脏正常。"
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationAgeDistribution {
        let today = calendar.startOfDay(for: now)
        let valid = records.filter { $0.recordedAt <= now }
        func ageDays(_ date: Date) -> Int {
            max(0, calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: date),
                to: today).day ?? 0)
        }
        var byClass: [String: [Int]] = [:]
        for record in valid {
            byClass[record.classification, default: []]
                .append(ageDays(record.recordedAt))
        }
        let rows = byClass.map { name, ages in
            Row(classification: name,
                count: ages.count,
                latestAgeDays: ages.min() ?? 0,
                recentCount: ages.filter { $0 < 7 }.count,
                monthCount: ages.filter { $0 >= 7 && $0 < 30 }.count,
                quarterCount: ages.filter { $0 >= 30 && $0 < 90 }.count,
                olderCount: ages.filter { $0 >= 90 }.count)
        }.sorted {
            if $0.latestAgeDays != $1.latestAgeDays {
                return $0.latestAgeDays < $1.latestAgeDays
            }
            if $0.count != $1.count { return $0.count > $1.count }
            return $0.classification < $1.classification
        }
        var median: Double?
        if !rows.isEmpty {
            let ages = rows.map(\.latestAgeDays).sorted()
            let mid = ages.count / 2
            median = ages.count % 2 == 1
                ? Double(ages[mid])
                : Double(ages[mid - 1] + ages[mid]) / 2
        }
        return ECGClassificationAgeDistribution(
            rows: rows,
            totalCount: valid.count,
            medianLatestAgeDays: median,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}
