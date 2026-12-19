import Foundation

// Build 112 线B：心电八期（分类月历、测量月历）。
// 口径：分类是苹果系统对单次测量的标注，这里只计数、不解释含义、不作诊断；
// 月历只描述记录构成与测量习惯。本页只读近 90 天，因此只列前两个完整
// 自然月与本月至今；最早那个完整月的月初几天可能超出 90 天窗，条数可能
// 被低估，页面与汇总均明示。无记录明说，不填零、不冒充正常。

/// 三个月窗口的共同计算：前两个完整自然月 + 本月至今。
private enum ECGMonthlyWindow {
    static func monthStarts(now: Date, calendar: Calendar) -> [Date] {
        let current = calendar.dateInterval(of: .month, for: now)?.start
            ?? calendar.startOfDay(for: now)
        return [-2, -1, 0].compactMap {
            calendar.date(byAdding: .month, value: $0, to: current)
        }
    }

    static func records(in monthStart: Date, from records: [ECGSummary],
                        now: Date, calendar: Calendar) -> [ECGSummary] {
        let end = calendar.date(byAdding: .month, value: 1, to: monthStart)
            ?? monthStart
        return records.filter {
            $0.recordedAt >= monthStart && $0.recordedAt < end
                && $0.recordedAt <= now
        }
    }

    static func label(monthStart: Date, isCurrent: Bool,
                      calendar: Calendar) -> String {
        let year = calendar.component(.year, from: monthStart)
        let month = calendar.component(.month, from: monthStart)
        return isCurrent ? "本月至今（\(year)年\(month)月）"
                         : "\(year)年\(month)月"
    }
}

/// 分类月历：前两个完整自然月 + 本月至今，逐月条数、出现几类、
/// 最多的一类及其占比；两个完整月之间对照类数与最多一类占比。
/// 与月对比的区别：月对比只比本月至今与上月的占比构成，
/// 这里逐月排开看构成走向，本月不与整月比。
public struct ECGClassificationMonthlyCalendar: Sendable {
    public struct Month: Equatable, Sendable, Identifiable {
        public let monthStart: Date
        public let count: Int
        public let classificationCount: Int
        public let topClassification: String?
        public let topCount: Int
        public let isCurrentMonth: Bool
        public var id: Date { monthStart }

        /// 最多的一类占该月条数百分比（四舍五入）；无记录为 nil。
        public var topSharePercent: Int? {
            guard count > 0 else { return nil }
            return Int((Double(topCount) / Double(count) * 100).rounded())
        }

        public func lineText(calendar: Calendar) -> String {
            let label = ECGMonthlyWindow.label(
                monthStart: monthStart, isCurrent: isCurrentMonth,
                calendar: calendar)
            guard count > 0, let topClassification, let topSharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条 · \(classificationCount) 类"
                + " · 最多的是\(topClassification) \(topCount) 条"
                + "，约占 \(topSharePercent)%"
        }
    }

    /// 两个完整月在前、本月至今在最后。
    public let months: [Month]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalCount > 0 else {
            return "前两个完整自然月和本月至今都没有心电记录，"
                + "分类月历无从统计。没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["三个月共 \(totalCount) 条"]
        let full = months.filter { !$0.isCurrentMonth }
        if full.count == 2 {
            let earlier = full[0]
            let recent = full[1]
            if earlier.count > 0 && recent.count > 0,
               let earlierShare = earlier.topSharePercent,
               let recentShare = recent.topSharePercent {
                let classDiff = recent.classificationCount
                    - earlier.classificationCount
                let classText = classDiff == 0
                    ? "出现的类数一样多（\(recent.classificationCount) 类）"
                    : classDiff > 0
                        ? "出现的类数比此前那个月多 \(classDiff) 类"
                        : "出现的类数比此前那个月少 \(-classDiff) 类"
                let shareDiff = recentShare - earlierShare
                let shareText = shareDiff == 0
                    ? "最多的一类占比一样（约 \(recentShare)%）"
                    : shareDiff > 0
                        ? "最多的一类占比约 \(recentShare)%，比此前那个月的约 \(earlierShare)% 高约 \(shareDiff) 个百分点"
                        : "最多的一类占比约 \(recentShare)%，比此前那个月的约 \(earlierShare)% 低约 \(-shareDiff) 个百分点"
                parts.append("上个完整月\(classText)，\(shareText)")
            } else {
                parts.append("两个完整月里有一个月没有记录，先不比较构成")
            }
        }
        if let current = months.last {
            parts.append("本月至今 \(current.count) 条")
        }
        var text = parts.joined(separator: " · ")
            + "。本月还没过完，单独列出不与整月比；本页只读近 90 天，"
            + "最早那个完整月的月初几天可能不在数据里，条数可能被低估。"
            + "分类是苹果系统对单次测量的标注，这里只计数、不解释含义、"
            + "不作诊断；某类某月没出现不代表心脏正常。"
        if outsideWindowCount > 0 {
            text += "另有 \(outsideWindowCount) 条在三个月窗口之外，未计入月历。"
        }
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationMonthlyCalendar {
        let starts = ECGMonthlyWindow.monthStarts(now: now, calendar: calendar)
        let months = starts.enumerated().map { index, start -> Month in
            let inMonth = ECGMonthlyWindow.records(
                in: start, from: records, now: now, calendar: calendar)
            var counts: [String: Int] = [:]
            for record in inMonth {
                counts[record.classification, default: 0] += 1
            }
            // 最多的一类：条数降序，并列按名称升序，保证结果稳定。
            let top = counts.sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }.first
            return Month(
                monthStart: start,
                count: inMonth.count,
                classificationCount: counts.count,
                topClassification: top?.key,
                topCount: top?.value ?? 0,
                isCurrentMonth: index == starts.count - 1)
        }
        let windowStart = starts.first ?? now
        return ECGClassificationMonthlyCalendar(
            months: months,
            totalCount: months.reduce(0) { $0 + $1.count },
            outsideWindowCount: records.filter {
                $0.recordedAt < windowStart && $0.recordedAt <= now
            }.count,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}

/// 测量月历：前两个完整自然月 + 本月至今，逐月条数、有测天数、
/// 工作日/周末与上半月/下半月拆分；两个完整月对照条数与有测天数。
/// 只描述测量习惯，不评价该不该测；本月不与整月比。
public struct ECGMeasurementMonthlyCalendar: Sendable {
    public struct Month: Equatable, Sendable, Identifiable {
        public let monthStart: Date
        public let count: Int
        public let measuredDays: Int
        public let weekdayCount: Int
        public let weekendCount: Int
        public let firstHalfCount: Int
        public let secondHalfCount: Int
        public let isCurrentMonth: Bool
        public var id: Date { monthStart }

        public func lineText(calendar: Calendar) -> String {
            let label = ECGMonthlyWindow.label(
                monthStart: monthStart, isCurrent: isCurrentMonth,
                calendar: calendar)
            guard count > 0 else { return "\(label)：没有记录" }
            return "\(label)：\(count) 条（\(measuredDays) 天）"
                + " · 工作日 \(weekdayCount) 条 · 周末 \(weekendCount) 条"
                + " · 上半月 \(firstHalfCount) 条 · 下半月 \(secondHalfCount) 条"
        }
    }

    /// 两个完整月在前、本月至今在最后。
    public let months: [Month]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalCount > 0 else {
            return "前两个完整自然月和本月至今都没有心电记录，"
                + "测量月历无从统计。没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["三个月共 \(totalCount) 条"]
        let full = months.filter { !$0.isCurrentMonth }
        if full.count == 2 {
            let earlier = full[0]
            let recent = full[1]
            if earlier.count > 0 && recent.count > 0 {
                let countDiff = recent.count - earlier.count
                let dayDiff = recent.measuredDays - earlier.measuredDays
                func diffText(_ diff: Int, unit: String) -> String {
                    if diff == 0 { return "一样多" }
                    return diff > 0 ? "多 \(diff) \(unit)" : "少 \(-diff) \(unit)"
                }
                parts.append("上个完整月条数比此前那个月"
                    + diffText(countDiff, unit: "条")
                    + "，有测天数" + diffText(dayDiff, unit: "天"))
            } else {
                parts.append("两个完整月里有一个月没有记录，先不比较条数")
            }
        }
        if let current = months.last {
            parts.append("本月至今 \(current.count) 条（\(current.measuredDays) 天）")
        }
        var text = parts.joined(separator: " · ")
            + "。逐月条数只描述测量习惯，不证明身体变化，也不评价该不该测；"
            + "本月还没过完，单独列出不与整月比；本页只读近 90 天，"
            + "最早那个完整月的月初几天可能不在数据里，条数可能被低估。"
            + "没测的月只说明没测，不代表心脏正常。有不适请及时就医。"
        if outsideWindowCount > 0 {
            text += "另有 \(outsideWindowCount) 条在三个月窗口之外，未计入月历。"
        }
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementMonthlyCalendar {
        let starts = ECGMonthlyWindow.monthStarts(now: now, calendar: calendar)
        let months = starts.enumerated().map { index, start -> Month in
            let inMonth = ECGMonthlyWindow.records(
                in: start, from: records, now: now, calendar: calendar)
            // weekday: 1=周日 … 7=周六；周末为 1 与 7。
            let weekend = inMonth.filter {
                let day = calendar.component(.weekday, from: $0.recordedAt)
                return day == 1 || day == 7
            }.count
            let firstHalf = inMonth.filter {
                calendar.component(.day, from: $0.recordedAt) <= 15
            }.count
            return Month(
                monthStart: start,
                count: inMonth.count,
                measuredDays: Set(inMonth.map {
                    calendar.startOfDay(for: $0.recordedAt)
                }).count,
                weekdayCount: inMonth.count - weekend,
                weekendCount: weekend,
                firstHalfCount: firstHalf,
                secondHalfCount: inMonth.count - firstHalf,
                isCurrentMonth: index == starts.count - 1)
        }
        let windowStart = starts.first ?? now
        return ECGMeasurementMonthlyCalendar(
            months: months,
            totalCount: months.reduce(0) { $0 + $1.count },
            outsideWindowCount: records.filter {
                $0.recordedAt < windowStart && $0.recordedAt <= now
            }.count,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}
