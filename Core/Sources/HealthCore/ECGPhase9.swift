import Foundation

// Build 117 线B：心电九期（分类季度、测量季度）。
// 口径：分类是苹果系统对单次测量的标注，这里只计数、不解释含义、不作诊断；
// 季度只描述记录构成与测量习惯。本页只读近 90 天，上一完整季度只有季末
// 一小段可能落在数据里，条数会被明显低估，因此只列上一完整季度与本季至今、
// 两季之间不作多少比较，汇总与页脚均明示。无记录明说，不填零、不冒充正常。

/// 两季窗口的共同计算：上一完整自然季度 + 本季至今。
private enum ECGQuarterlyWindow {
    static func quarterStarts(now: Date, calendar: Calendar) -> [Date] {
        let current = calendar.dateInterval(of: .quarter, for: now)?.start
            ?? calendar.startOfDay(for: now)
        return [-1, 0].compactMap {
            calendar.date(byAdding: .month, value: $0 * 3, to: current)
        }
    }

    static func records(in quarterStart: Date, from records: [ECGSummary],
                        now: Date, calendar: Calendar) -> [ECGSummary] {
        let end = calendar.date(byAdding: .month, value: 3, to: quarterStart)
            ?? quarterStart
        return records.filter {
            $0.recordedAt >= quarterStart && $0.recordedAt < end
                && $0.recordedAt <= now
        }
    }

    /// 季内首月/次月/末月条数。
    static func monthCounts(in quarterStart: Date,
                            from records: [ECGSummary],
                            calendar: Calendar) -> [Int] {
        (0..<3).map { offset in
            guard let start = calendar.date(byAdding: .month, value: offset,
                                            to: quarterStart),
                  let end = calendar.date(byAdding: .month, value: 1,
                                          to: start) else { return 0 }
            return records.filter {
                $0.recordedAt >= start && $0.recordedAt < end
            }.count
        }
    }

    static func label(quarterStart: Date, isCurrent: Bool,
                      calendar: Calendar) -> String {
        let year = calendar.component(.year, from: quarterStart)
        let month = calendar.component(.month, from: quarterStart)
        let quarter = (month - 1) / 3 + 1
        return isCurrent ? "本季至今（\(year)年第\(quarter)季度）"
                         : "\(year)年第\(quarter)季度"
    }
}

/// 分类季度：上一完整季度 + 本季至今，逐季条数、出现几类、
/// 最多的一类及其占比、季内三月条数。上一季受 90 天窗截断，
/// 两季不比多少；与月历的区别是看整季构成与季内逐月分布。
public struct ECGClassificationQuarterlyCalendar: Sendable {
    public struct Quarter: Equatable, Sendable, Identifiable {
        public let quarterStart: Date
        public let count: Int
        public let classificationCount: Int
        public let topClassification: String?
        public let topCount: Int
        public let monthCounts: [Int]
        public let isCurrentQuarter: Bool
        public var id: Date { quarterStart }

        /// 最多的一类占该季条数百分比（四舍五入）；无记录为 nil。
        public var topSharePercent: Int? {
            guard count > 0 else { return nil }
            return Int((Double(topCount) / Double(count) * 100).rounded())
        }

        public func lineText(calendar: Calendar) -> String {
            let label = ECGQuarterlyWindow.label(
                quarterStart: quarterStart, isCurrent: isCurrentQuarter,
                calendar: calendar)
            guard count > 0, let topClassification, let topSharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条 · \(classificationCount) 类"
                + " · 最多的是\(topClassification) \(topCount) 条"
                + "，约占 \(topSharePercent)%"
                + " · 季内三月 \(monthCounts.map(String.init).joined(separator: "/")) 条"
        }
    }

    /// 上一完整季度在前、本季至今在最后。
    public let quarters: [Quarter]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalCount > 0 else {
            return "上一完整季度和本季至今都没有心电记录，"
                + "分类季度无从统计。没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["两季共 \(totalCount) 条"]
        if let previous = quarters.first {
            parts.append("上一完整季度 \(previous.count) 条")
        }
        if let current = quarters.last {
            parts.append("本季至今 \(current.count) 条")
        }
        var text = parts.joined(separator: " · ")
            + "。本页只读近 90 天，上一完整季度只有季末一小段可能在数据里，"
            + "条数会被明显低估，两季之间不比多少；本季还没过完，"
            + "单独列出不与整季比。分类是苹果系统对单次测量的标注，"
            + "这里只计数、不解释含义、不作诊断；某类一季没出现不代表心脏正常。"
        if outsideWindowCount > 0 {
            text += "另有 \(outsideWindowCount) 条在两季窗口之外，未计入季度。"
        }
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationQuarterlyCalendar {
        let starts = ECGQuarterlyWindow.quarterStarts(
            now: now, calendar: calendar)
        let quarters = starts.enumerated().map { index, start -> Quarter in
            let inQuarter = ECGQuarterlyWindow.records(
                in: start, from: records, now: now, calendar: calendar)
            var counts: [String: Int] = [:]
            for record in inQuarter {
                counts[record.classification, default: 0] += 1
            }
            // 最多的一类：条数降序，并列按名称升序，保证结果稳定。
            let top = counts.sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }.first
            return Quarter(
                quarterStart: start,
                count: inQuarter.count,
                classificationCount: counts.count,
                topClassification: top?.key,
                topCount: top?.value ?? 0,
                monthCounts: ECGQuarterlyWindow.monthCounts(
                    in: start, from: inQuarter, calendar: calendar),
                isCurrentQuarter: index == starts.count - 1)
        }
        let windowStart = starts.first ?? now
        return ECGClassificationQuarterlyCalendar(
            quarters: quarters,
            totalCount: quarters.reduce(0) { $0 + $1.count },
            outsideWindowCount: records.filter {
                $0.recordedAt < windowStart && $0.recordedAt <= now
            }.count,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}

/// 测量季度：上一完整季度 + 本季至今，逐季条数、有测天数、
/// 工作日/周末与季内三月拆分。上一季受 90 天窗截断，两季不比多少；
/// 只描述测量习惯，不评价该不该测。
public struct ECGMeasurementQuarterlyCalendar: Sendable {
    public struct Quarter: Equatable, Sendable, Identifiable {
        public let quarterStart: Date
        public let count: Int
        public let measuredDays: Int
        public let weekdayCount: Int
        public let weekendCount: Int
        public let monthCounts: [Int]
        public let isCurrentQuarter: Bool
        public var id: Date { quarterStart }

        public func lineText(calendar: Calendar) -> String {
            let label = ECGQuarterlyWindow.label(
                quarterStart: quarterStart, isCurrent: isCurrentQuarter,
                calendar: calendar)
            guard count > 0 else { return "\(label)：没有记录" }
            return "\(label)：\(count) 条（\(measuredDays) 天）"
                + " · 工作日 \(weekdayCount) 条 · 周末 \(weekendCount) 条"
                + " · 季内三月 \(monthCounts.map(String.init).joined(separator: "/")) 条"
        }
    }

    /// 上一完整季度在前、本季至今在最后。
    public let quarters: [Quarter]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalCount > 0 else {
            return "上一完整季度和本季至今都没有心电记录，"
                + "测量季度无从统计。没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["两季共 \(totalCount) 条"]
        if let previous = quarters.first {
            parts.append("上一完整季度 \(previous.count) 条"
                + "（\(previous.measuredDays) 天）")
        }
        if let current = quarters.last {
            parts.append("本季至今 \(current.count) 条"
                + "（\(current.measuredDays) 天）")
        }
        var text = parts.joined(separator: " · ")
            + "。逐季条数只描述测量习惯，不证明身体变化，也不评价该不该测；"
            + "本页只读近 90 天，上一完整季度只有季末一小段可能在数据里，"
            + "条数会被明显低估，两季之间不比多少；本季还没过完，"
            + "单独列出不与整季比。没测的季只说明没测，不代表心脏正常。"
            + "有不适请及时就医。"
        if outsideWindowCount > 0 {
            text += "另有 \(outsideWindowCount) 条在两季窗口之外，未计入季度。"
        }
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementQuarterlyCalendar {
        let starts = ECGQuarterlyWindow.quarterStarts(
            now: now, calendar: calendar)
        let quarters = starts.enumerated().map { index, start -> Quarter in
            let inQuarter = ECGQuarterlyWindow.records(
                in: start, from: records, now: now, calendar: calendar)
            // weekday: 1=周日 … 7=周六；周末为 1 与 7。
            let weekend = inQuarter.filter {
                let day = calendar.component(.weekday, from: $0.recordedAt)
                return day == 1 || day == 7
            }.count
            return Quarter(
                quarterStart: start,
                count: inQuarter.count,
                measuredDays: Set(inQuarter.map {
                    calendar.startOfDay(for: $0.recordedAt)
                }).count,
                weekdayCount: inQuarter.count - weekend,
                weekendCount: weekend,
                monthCounts: ECGQuarterlyWindow.monthCounts(
                    in: start, from: inQuarter, calendar: calendar),
                isCurrentQuarter: index == starts.count - 1)
        }
        let windowStart = starts.first ?? now
        return ECGMeasurementQuarterlyCalendar(
            quarters: quarters,
            totalCount: quarters.reduce(0) { $0 + $1.count },
            outsideWindowCount: records.filter {
                $0.recordedAt < windowStart && $0.recordedAt <= now
            }.count,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}
