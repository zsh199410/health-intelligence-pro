import Foundation

// Build 122 线B：心电十期（分类年度、测量年度）。
// 口径：分类是苹果系统对单次测量的标注，这里只计数、不解释含义、不作诊断；
// 年度只描述记录构成与测量习惯。本页只读近 90 天，上一个完整自然年基本
// 落在读取窗外，条数会被明显低估甚至为零，因此只列上一年与本年至今、
// 两年之间不作多少比较，汇总与页脚均明示。无记录明说，不填零、不冒充正常。

/// 两年窗口的共同计算：上一个完整自然年 + 本年至今。
private enum ECGAnnualWindow {
    static func yearStarts(now: Date, calendar: Calendar) -> [Date] {
        let current = calendar.dateInterval(of: .year, for: now)?.start
            ?? calendar.startOfDay(for: now)
        return [-1, 0].compactMap {
            calendar.date(byAdding: .year, value: $0, to: current)
        }
    }

    static func records(in yearStart: Date, from records: [ECGSummary],
                        now: Date, calendar: Calendar) -> [ECGSummary] {
        let end = calendar.date(byAdding: .year, value: 1, to: yearStart)
            ?? yearStart
        return records.filter {
            $0.recordedAt >= yearStart && $0.recordedAt < end
                && $0.recordedAt <= now
        }
    }

    /// 年内第 1–4 季度条数。
    static func quarterCounts(in yearStart: Date,
                              from records: [ECGSummary],
                              calendar: Calendar) -> [Int] {
        (0..<4).map { offset in
            guard let start = calendar.date(byAdding: .month,
                                            value: offset * 3,
                                            to: yearStart),
                  let end = calendar.date(byAdding: .month, value: 3,
                                          to: start) else { return 0 }
            return records.filter {
                $0.recordedAt >= start && $0.recordedAt < end
            }.count
        }
    }

    static func label(yearStart: Date, isCurrent: Bool,
                      calendar: Calendar) -> String {
        let year = calendar.component(.year, from: yearStart)
        return isCurrent ? "本年至今（\(year)年）" : "\(year)年"
    }
}

/// 分类年度：上一个完整自然年 + 本年至今，逐年条数、出现几类、
/// 最多的一类及其占比、年内四季条数。上一年基本落在 90 天窗外，
/// 两年不比多少；与季度历的区别是看整年构成与年内逐季分布。
public struct ECGClassificationAnnualCalendar: Sendable {
    public struct Year: Equatable, Sendable, Identifiable {
        public let yearStart: Date
        public let count: Int
        public let classificationCount: Int
        public let topClassification: String?
        public let topCount: Int
        public let quarterCounts: [Int]
        public let isCurrentYear: Bool
        public var id: Date { yearStart }

        /// 最多的一类占该年条数百分比（四舍五入）；无记录为 nil。
        public var topSharePercent: Int? {
            guard count > 0 else { return nil }
            return Int((Double(topCount) / Double(count) * 100).rounded())
        }

        public func lineText(calendar: Calendar) -> String {
            let label = ECGAnnualWindow.label(
                yearStart: yearStart, isCurrent: isCurrentYear,
                calendar: calendar)
            guard count > 0, let topClassification, let topSharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条 · \(classificationCount) 类"
                + " · 最多的是\(topClassification) \(topCount) 条"
                + "，约占 \(topSharePercent)%"
                + " · 年内四季 \(quarterCounts.map(String.init).joined(separator: "/")) 条"
        }
    }

    /// 上一个完整自然年在前、本年至今在最后。
    public let years: [Year]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalCount > 0 else {
            return "上一年和本年至今都没有心电记录，"
                + "分类年度无从统计。没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["两年共 \(totalCount) 条"]
        if let previous = years.first {
            parts.append("上一年 \(previous.count) 条")
        }
        if let current = years.last {
            parts.append("本年至今 \(current.count) 条")
        }
        var text = parts.joined(separator: " · ")
            + "。本页只读近 90 天，上一年基本落在读取窗外，"
            + "条数会被明显低估甚至为零，两年之间不比多少；本年还没过完，"
            + "单独列出不与整年比。分类是苹果系统对单次测量的标注，"
            + "这里只计数、不解释含义、不作诊断；某类一年没出现不代表心脏正常。"
        if outsideWindowCount > 0 {
            text += "另有 \(outsideWindowCount) 条在两年窗口之外，未计入年度。"
        }
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationAnnualCalendar {
        let starts = ECGAnnualWindow.yearStarts(now: now, calendar: calendar)
        let years = starts.enumerated().map { index, start -> Year in
            let inYear = ECGAnnualWindow.records(
                in: start, from: records, now: now, calendar: calendar)
            var counts: [String: Int] = [:]
            for record in inYear {
                counts[record.classification, default: 0] += 1
            }
            // 最多的一类：条数降序，并列按名称升序，保证结果稳定。
            let top = counts.sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }.first
            return Year(
                yearStart: start,
                count: inYear.count,
                classificationCount: counts.count,
                topClassification: top?.key,
                topCount: top?.value ?? 0,
                quarterCounts: ECGAnnualWindow.quarterCounts(
                    in: start, from: inYear, calendar: calendar),
                isCurrentYear: index == starts.count - 1)
        }
        let windowStart = starts.first ?? now
        return ECGClassificationAnnualCalendar(
            years: years,
            totalCount: years.reduce(0) { $0 + $1.count },
            outsideWindowCount: records.filter {
                $0.recordedAt < windowStart && $0.recordedAt <= now
            }.count,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}

/// 测量年度：上一个完整自然年 + 本年至今，逐年条数、有测天数、
/// 工作日/周末与年内四季拆分。上一年基本落在 90 天窗外，两年不比多少；
/// 只描述测量习惯，不评价该不该测。
public struct ECGMeasurementAnnualCalendar: Sendable {
    public struct Year: Equatable, Sendable, Identifiable {
        public let yearStart: Date
        public let count: Int
        public let measuredDays: Int
        public let weekdayCount: Int
        public let weekendCount: Int
        public let quarterCounts: [Int]
        public let isCurrentYear: Bool
        public var id: Date { yearStart }

        public func lineText(calendar: Calendar) -> String {
            let label = ECGAnnualWindow.label(
                yearStart: yearStart, isCurrent: isCurrentYear,
                calendar: calendar)
            guard count > 0 else { return "\(label)：没有记录" }
            return "\(label)：\(count) 条（\(measuredDays) 天）"
                + " · 工作日 \(weekdayCount) 条 · 周末 \(weekendCount) 条"
                + " · 年内四季 \(quarterCounts.map(String.init).joined(separator: "/")) 条"
        }
    }

    /// 上一个完整自然年在前、本年至今在最后。
    public let years: [Year]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalCount > 0 else {
            return "上一年和本年至今都没有心电记录，"
                + "测量年度无从统计。没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["两年共 \(totalCount) 条"]
        if let previous = years.first {
            parts.append("上一年 \(previous.count) 条"
                + "（\(previous.measuredDays) 天）")
        }
        if let current = years.last {
            parts.append("本年至今 \(current.count) 条"
                + "（\(current.measuredDays) 天）")
        }
        var text = parts.joined(separator: " · ")
            + "。逐年条数只描述测量习惯，不证明身体变化，也不评价该不该测；"
            + "本页只读近 90 天，上一年基本落在读取窗外，"
            + "条数会被明显低估甚至为零，两年之间不比多少；本年还没过完，"
            + "单独列出不与整年比。没测的年只说明没测，不代表心脏正常。"
            + "有不适请及时就医。"
        if outsideWindowCount > 0 {
            text += "另有 \(outsideWindowCount) 条在两年窗口之外，未计入年度。"
        }
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementAnnualCalendar {
        let starts = ECGAnnualWindow.yearStarts(now: now, calendar: calendar)
        let years = starts.enumerated().map { index, start -> Year in
            let inYear = ECGAnnualWindow.records(
                in: start, from: records, now: now, calendar: calendar)
            // weekday: 1=周日 … 7=周六；周末为 1 与 7。
            let weekend = inYear.filter {
                let day = calendar.component(.weekday, from: $0.recordedAt)
                return day == 1 || day == 7
            }.count
            return Year(
                yearStart: start,
                count: inYear.count,
                measuredDays: Set(inYear.map {
                    calendar.startOfDay(for: $0.recordedAt)
                }).count,
                weekdayCount: inYear.count - weekend,
                weekendCount: weekend,
                quarterCounts: ECGAnnualWindow.quarterCounts(
                    in: start, from: inYear, calendar: calendar),
                isCurrentYear: index == starts.count - 1)
        }
        let windowStart = starts.first ?? now
        return ECGMeasurementAnnualCalendar(
            years: years,
            totalCount: years.reduce(0) { $0 + $1.count },
            outsideWindowCount: records.filter {
                $0.recordedAt < windowStart && $0.recordedAt <= now
            }.count,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}
