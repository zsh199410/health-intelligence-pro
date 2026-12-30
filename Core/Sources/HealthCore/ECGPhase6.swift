import Foundation

// Build 102 线B：心电六期（分类周历、测量年龄分布）。
// 口径：分类是苹果系统对单次测量的标注，这里只计数、不解释含义、不作诊断；
// 周历只看逐周构成，年龄只说明记录新不新，不评价测得够不够；
// 无记录明说，不填零、不冒充正常。页面只读近 90 天，更早记录不在这批数据里，
// 因此 90 天及以上档通常只有临界的少数记录。

/// 分类周历：8 个完整自然周逐周条数、出现分类数与占比最高的一类，
/// 本周至今单列不与整周比；近 4 vs 此前 4 完整周条数与出现分类数对照。
/// 与五期测量周历的区别：这里看构成，不看有测天数与工作日/周末。
public struct ECGClassificationWeeklyCalendar: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public let weekStart: Date
        public let count: Int
        public let distinctClassifications: Int
        /// 该周条数最多的一类；并列按名称升序。无记录为 nil。
        public let topClassification: String?
        public let topCount: Int
        public let isCurrentWeek: Bool
        public var id: Date { weekStart }

        /// 占比最高一类占该周条数的百分比（四舍五入）；无记录为 nil。
        public var topSharePercent: Int? {
            guard count > 0 else { return nil }
            return Int((Double(topCount) / Double(count) * 100).rounded())
        }

        public func lineText(calendar: Calendar) -> String {
            let month = calendar.component(.month, from: weekStart)
            let day = calendar.component(.day, from: weekStart)
            let label = isCurrentWeek ? "本周至今（\(month)月\(day)日起）"
                                      : "\(month)月\(day)日起一周"
            guard count > 0, let topClassification, let topSharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条 · 出现 \(distinctClassifications) 类"
                + " · 最多是\(topClassification) \(topCount) 条（约 \(topSharePercent)%）"
        }
    }

    /// 8 个完整周在前、本周至今在最后。
    public let weeks: [Week]
    public let totalCount: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let full = weeks.filter { !$0.isCurrentWeek }
        guard totalCount > 0 else {
            return "最近 \(full.count) 个完整周和本周至今都没有心电记录，分类周历无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["共 \(totalCount) 条"]
        if full.count == 8 {
            let recent = full.suffix(4)
            let earlier = full.prefix(4)
            let recentCount = recent.reduce(0) { $0 + $1.count }
            let earlierCount = earlier.reduce(0) { $0 + $1.count }
            if recentCount == 0 && earlierCount == 0 {
                parts.append("8 个完整周都没有测量，先不比较构成")
            } else {
                parts.append("近 4 个完整周共 \(recentCount) 条，此前 4 周 \(earlierCount) 条")
            }
        }
        var text = parts.joined(separator: " · ")
            + "。本周还没过完，单独列出不与整周比；分类是苹果系统对单次测量的标注，"
            + "这里只数逐周构成、不解释含义、不作诊断，条数少时占比波动大，"
            + "某类一周没出现不代表心脏正常。"
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationWeeklyCalendar {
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
            var counts: [String: Int] = [:]
            for record in inWeek {
                counts[record.classification, default: 0] += 1
            }
            let top = counts.sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }.first
            return Week(
                weekStart: start,
                count: inWeek.count,
                distinctClassifications: counts.count,
                topClassification: top?.key,
                topCount: top?.value ?? 0,
                isCurrentWeek: index == starts.count - 1)
        }
        return ECGClassificationWeeklyCalendar(
            weeks: weeks,
            totalCount: inWindow.count,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}

/// 测量年龄分布：全部记录按距今天数分四档（近 7 天 / 7–29 天前 /
/// 30–89 天前 / 90 天及以上），附年龄中位数与近 30 天占比。
/// 与五期分类年龄分布的区别：这里不分分类，只看测量记录整体新不新。
public struct ECGMeasurementAgeDistribution: Sendable {
    public struct Bucket: Equatable, Sendable, Identifiable {
        public let label: String
        public let count: Int
        /// 占全部记录百分比（四舍五入）；无记录时为 0。
        public let sharePercent: Int
        public var id: String { label }

        public var lineText: String {
            "\(count) 条 · 约 \(sharePercent)%"
        }
    }

    public let buckets: [Bucket]
    public let totalCount: Int
    /// 全部记录年龄中位数（整天）；无记录为 nil。
    public let medianAgeDays: Double?
    /// 最近一条距今天数（整天，今天为 0）；无记录为 nil。
    public let latestAgeDays: Int?
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalCount > 0, let latestAgeDays else {
            return "还没有心电记录，测量年龄无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。"
        }
        let recent30 = buckets.prefix(2).reduce(0) { $0 + $1.count }
        let recentShare = Int((Double(recent30) / Double(totalCount) * 100).rounded())
        var parts = ["共 \(totalCount) 条"]
        parts.append(latestAgeDays == 0
            ? "最近一条是今天"
            : "最近一条 \(latestAgeDays) 天前")
        parts.append("近 30 天 \(recent30) 条（约 \(recentShare)%）")
        if let medianAgeDays {
            let medianText = medianAgeDays == medianAgeDays.rounded()
                ? "\(Int(medianAgeDays))"
                : String(format: "%.1f", medianAgeDays)
            parts.append("记录年龄中位数 \(medianText) 天")
        }
        var text = parts.joined(separator: " · ")
            + "。年龄只说明记录新不新，不代表身体好坏；本页只读近 90 天，"
            + "90 天及以上档通常只有临界的少数记录，更早的测量不在这批数据里，"
            + "没有记录不代表心脏正常。"
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementAgeDistribution {
        let today = calendar.startOfDay(for: now)
        let valid = records.filter { $0.recordedAt <= now }
        let ages = valid.map {
            max(0, calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: $0.recordedAt),
                to: today).day ?? 0)
        }
        let labels = ["近 7 天", "7–29 天前", "30–89 天前", "90 天及以上"]
        let counts = [
            ages.filter { $0 < 7 }.count,
            ages.filter { $0 >= 7 && $0 < 30 }.count,
            ages.filter { $0 >= 30 && $0 < 90 }.count,
            ages.filter { $0 >= 90 }.count
        ]
        let buckets = zip(labels, counts).map { label, count in
            Bucket(label: label,
                   count: count,
                   sharePercent: valid.isEmpty ? 0
                       : Int((Double(count) / Double(valid.count) * 100).rounded()))
        }
        var median: Double?
        if !ages.isEmpty {
            let sorted = ages.sorted()
            let mid = sorted.count / 2
            median = sorted.count % 2 == 1
                ? Double(sorted[mid])
                : Double(sorted[mid - 1] + sorted[mid]) / 2
        }
        return ECGMeasurementAgeDistribution(
            buckets: buckets,
            totalCount: valid.count,
            medianAgeDays: median,
            latestAgeDays: ages.min(),
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}
