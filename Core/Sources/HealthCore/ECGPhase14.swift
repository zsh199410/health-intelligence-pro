import Foundation

// Build 142 线B：心电十四期（分类月份、测量月份）。
// 口径：近 90 个完整日（今天不进窗口，与十一至十三期
// 一致），按记录日期的月份分一月至十二月十二组逐月列，
// 不同年份的同月合并。90 天读窗只覆盖其中几个月，窗外
// 月份自然缺失，与窗内月份暂无记录分开点名并明示读窗
// 限制；各月在窗口内的天数不同，条数与占比不直接比
// 多少，逐月同时给出窗口内该月天数。分类是苹果系统对
// 单次测量的标注，这里只计数、不解释含义、不作诊断；
// 月份之间差只描述记录构成与测量习惯。无记录明说，不
// 填零占比、不冒充正常。

/// 十二个月的共同计算：近 90 个完整日 + 一月至十二月分组。
private enum ECGMonthWindow {
    static let labels = ["一月", "二月", "三月", "四月",
                         "五月", "六月", "七月", "八月",
                         "九月", "十月", "十一月", "十二月"]

    /// 窗口 [start, today)：start 为 90 个完整日前的零点。
    static func bounds(now: Date, calendar: Calendar) -> (start: Date, today: Date) {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -90, to: today) ?? today
        return (start, today)
    }

    static func inWindow(_ records: [ECGSummary], now: Date,
                         calendar: Calendar) -> [ECGSummary] {
        let bounds = bounds(now: now, calendar: calendar)
        return records.filter {
            $0.recordedAt >= bounds.start && $0.recordedAt < bounds.today
        }
    }

    /// 一月 0 至十二月 11；不同年份的同月合并。
    static func monthIndex(of date: Date, calendar: Calendar) -> Int {
        calendar.component(.month, from: date) - 1
    }

    static func months(of records: [ECGSummary],
                       calendar: Calendar) -> [[ECGSummary]] {
        var result: [[ECGSummary]] = Array(repeating: [], count: 12)
        for record in records {
            result[monthIndex(of: record.recordedAt, calendar: calendar)]
                .append(record)
        }
        return result
    }

    /// 窗口内一月至十二月各有多少天；为零的月份在读窗之外。
    static func daysInWindow(now: Date, calendar: Calendar) -> [Int] {
        let bounds = bounds(now: now, calendar: calendar)
        var counts = Array(repeating: 0, count: 12)
        var day = bounds.start
        while day < bounds.today {
            counts[monthIndex(of: day, calendar: calendar)] += 1
            guard let next = calendar.date(byAdding: .day, value: 1, to: day)
            else { break }
            day = next
        }
        return counts
    }

    /// 窗内有天数但无记录的月份（逐月点名）。
    static func missingLabels(counts: [Int], daysInWindow: [Int]) -> [String] {
        labels.enumerated().compactMap { index, label in
            daysInWindow[index] > 0 && counts[index] == 0 ? label : nil
        }
    }

    /// 不在读窗内的月份（自然缺失，逐月点名）。
    static func outsideLabels(daysInWindow: [Int]) -> [String] {
        labels.enumerated().compactMap { index, label in
            daysInWindow[index] == 0 ? label : nil
        }
    }

    static func sharePercent(count: Int, total: Int) -> Int? {
        guard total > 0 else { return nil }
        return Int((Double(count) / Double(total) * 100).rounded())
    }

    /// 最高与最低占比相差的描述行。并列取序先把占比四舍
    /// 五入到千分位再比（避免浮点误差把并列拆开），相差
    /// 用未四舍五入的最高、最低占比相减，渲染一位小数。
    /// 可比月份不足两个时为 nil，不硬凑比较。
    static func spreadLine(metric: String,
                           entries: [(label: String, fraction: Double)],
                           tail: String) -> String? {
        guard entries.count >= 2 else { return nil }
        let rounded = entries.map {
            (label: $0.label, fraction: $0.fraction,
             key: ($0.fraction * 1000).rounded() / 1000)
        }
        guard let highestKey = rounded.map(\.key).max(),
              let lowestKey = rounded.map(\.key).min(),
              let highestRaw = entries.map(\.fraction).max(),
              let lowestRaw = entries.map(\.fraction).min()
        else { return nil }
        let diff = String(format: "%.1f", (highestRaw - lowestRaw) * 100)
        if highestKey == lowestKey {
            return "各月份\(metric)相同，相差 \(diff) 个百分点，\(tail)"
        }
        let highest = rounded.filter { $0.key == highestKey }
            .map(\.label).joined(separator: "、")
        let lowest = rounded.filter { $0.key == lowestKey }
            .map(\.label).joined(separator: "、")
        return "\(metric)最高的是\(highest)，最低的是\(lowest)，"
            + "相差 \(diff) 个百分点，\(tail)"
    }

    /// 窗口外、今天与未来记录的附注；三者都为零时为空串。
    static func excludedNote(outsideWindowCount: Int, todayExcluded: Int,
                             futureExcluded: Int) -> String {
        var text = ""
        if outsideWindowCount > 0 {
            text += "另有 \(outsideWindowCount) 条在近 90 个完整日窗口之外，未计入月份。"
        }
        if todayExcluded > 0 {
            text += "今天的 \(todayExcluded) 条还没过完完整日，未计入月份。"
        }
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    static func excludedCounts(records: [ECGSummary], now: Date,
                               calendar: Calendar)
        -> (outside: Int, today: Int, future: Int) {
        let bounds = bounds(now: now, calendar: calendar)
        return (
            outside: records.filter { $0.recordedAt < bounds.start }.count,
            today: records.filter {
                $0.recordedAt >= bounds.today && $0.recordedAt <= now
            }.count,
            future: records.filter { $0.recordedAt > now }.count)
    }
}

/// 分类月份：近 90 个完整日逐月条数、占全部比例、出现几类、
/// 最多的一类及其占该月比例。只看记录构成，不解释分类含义。
public struct ECGClassificationMonthCalendar: Sendable {
    public struct Month: Equatable, Sendable, Identifiable {
        public let label: String
        /// 窗口内该月日历天数；为零表示该月在读窗之外。
        public let daysInWindow: Int
        public let count: Int
        public let classificationCount: Int
        public let topClassification: String?
        public let topCount: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        /// 最多的一类占该月条数比例（未四舍五入）；该月无记录为 nil。
        public var topShareFraction: Double? {
            guard count > 0 else { return nil }
            return Double(topCount) / Double(count)
        }

        /// 最多的一类占该月条数百分比（四舍五入）；该月无记录为 nil。
        public var topSharePercent: Int? {
            ECGMonthWindow.sharePercent(count: topCount, total: count)
        }

        public var lineText: String {
            if daysInWindow == 0 {
                return "\(label)：不在近 90 个完整日窗口内"
            }
            guard count > 0, let topClassification, let topSharePercent,
                  let sharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条 · 占全部 \(sharePercent)%"
                + " · \(classificationCount) 类"
                + " · 最多的是\(topClassification) \(topCount) 条"
                + "，约占该月 \(topSharePercent)%"
        }
    }

    /// 一月至十二月固定序。
    public let months: [Month]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let note = ECGMonthWindow.excludedNote(
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded, futureExcluded: futureExcluded)
        let outside = ECGMonthWindow.outsideLabels(
            daysInWindow: months.map(\.daysInWindow))
        let outsideText = outside.isEmpty ? ""
            : "\(outside.joined(separator: "、"))不在近 90 个完整日窗口内，"
            + "是读窗只覆盖窗口内月份，不是那些月份没有记录。"
        guard totalCount > 0 else {
            return "近 90 个完整日没有心电记录，分类月份无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。"
                + outsideText + note
        }
        let counts = months.map(\.count)
        var parts = ["近 90 个完整日共 \(totalCount) 条"]
        let missing = ECGMonthWindow.missingLabels(
            counts: counts, daysInWindow: months.map(\.daysInWindow))
        if !missing.isEmpty {
            parts.append("\(missing.joined(separator: "、"))暂无记录")
        }
        var text = parts.joined(separator: " · ")
            + "。按月份分组，不同年份的同月合并；"
            + "各月在窗口内的天数不同，条数和占比不直接比多少，"
            + "记录少的月份最多的一类易被单次测量左右。"
        if let spread = ECGMonthWindow.spreadLine(
            metric: "最多的一类占该月比例",
            entries: months.compactMap { month in
                month.topShareFraction.map {
                    (label: month.label, fraction: $0)
                }
            },
            tail: "只描述记录构成。") {
            text += spread
        }
        text += "分类是苹果系统对单次测量的标注，这里只计数、"
            + "不解释含义、不作诊断；月份之间差只提示记录构成"
            + "与测量习惯，不证明身体变化；"
            + "某类某月没出现不代表心脏正常。"
        return text + outsideText + note
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationMonthCalendar {
        let inWindow = ECGMonthWindow.inWindow(
            records, now: now, calendar: calendar)
        let grouped = ECGMonthWindow.months(
            of: inWindow, calendar: calendar)
        let windowDays = ECGMonthWindow.daysInWindow(
            now: now, calendar: calendar)
        let months = grouped.enumerated().map { index, monthRecords in
            var counts: [String: Int] = [:]
            for record in monthRecords {
                counts[record.classification, default: 0] += 1
            }
            // 最多的一类：条数降序，并列按名称升序，保证结果稳定。
            let top = counts.sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }.first
            return Month(
                label: ECGMonthWindow.labels[index],
                daysInWindow: windowDays[index],
                count: monthRecords.count,
                classificationCount: counts.count,
                topClassification: top?.key,
                topCount: top?.value ?? 0,
                sharePercent: ECGMonthWindow.sharePercent(
                    count: monthRecords.count, total: inWindow.count))
        }
        let excluded = ECGMonthWindow.excludedCounts(
            records: records, now: now, calendar: calendar)
        return ECGClassificationMonthCalendar(
            months: months,
            totalCount: inWindow.count,
            outsideWindowCount: excluded.outside,
            todayExcluded: excluded.today,
            futureExcluded: excluded.future)
    }
}

/// 测量月份：近 90 个完整日逐月条数、占全部比例与有测天数。
/// 只描述测量习惯，不评价该不该测。
public struct ECGMeasurementMonthCalendar: Sendable {
    public struct Month: Equatable, Sendable, Identifiable {
        public let label: String
        /// 窗口内该月日历天数；为零表示该月在读窗之外。
        public let daysInWindow: Int
        public let count: Int
        public let measuredDays: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        /// 有测天数占窗口内该月天数比例（未四舍五入）；
        /// 该月在读窗之外为 nil，窗内没测为零。
        public var measuredShareFraction: Double? {
            guard daysInWindow > 0 else { return nil }
            return Double(measuredDays) / Double(daysInWindow)
        }

        public var lineText: String {
            if daysInWindow == 0 {
                return "\(label)：不在近 90 个完整日窗口内"
            }
            guard count > 0, let sharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条（\(measuredDays) 天）"
                + " · 占全部 \(sharePercent)%"
                + " · 窗口内 \(daysInWindow) 天里有测 \(measuredDays) 天"
        }
    }

    /// 一月至十二月固定序。
    public let months: [Month]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let note = ECGMonthWindow.excludedNote(
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded, futureExcluded: futureExcluded)
        let outside = ECGMonthWindow.outsideLabels(
            daysInWindow: months.map(\.daysInWindow))
        let outsideText = outside.isEmpty ? ""
            : "\(outside.joined(separator: "、"))不在近 90 个完整日窗口内，"
            + "是读窗只覆盖窗口内月份，不是那些月份没有记录。"
        guard totalCount > 0 else {
            return "近 90 个完整日没有心电记录，测量月份无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。"
                + outsideText + note
        }
        let counts = months.map(\.count)
        var parts = ["近 90 个完整日共 \(totalCount) 条"]
        let missing = ECGMonthWindow.missingLabels(
            counts: counts, daysInWindow: months.map(\.daysInWindow))
        if !missing.isEmpty {
            parts.append("\(missing.joined(separator: "、"))暂无记录")
        }
        var text = parts.joined(separator: " · ")
            + "。按月份分组，不同年份的同月合并；"
            + "各月在窗口内的天数不同，条数和占比不直接比多少，"
            + "看有测天数占窗口内该月天数。"
        if let spread = ECGMonthWindow.spreadLine(
            metric: "有测天数占窗口内该月天数比例",
            entries: months.compactMap { month in
                month.measuredShareFraction.map {
                    (label: month.label, fraction: $0)
                }
            },
            tail: "只描述测量习惯。") {
            text += spread
        }
        text += "月份之间只描述测量习惯，不证明身体变化，"
            + "也不评价该不该测；某月没测只说明没测，不代表心脏正常。"
            + "有不适请及时就医，不要等月份。"
        return text + outsideText + note
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementMonthCalendar {
        let inWindow = ECGMonthWindow.inWindow(
            records, now: now, calendar: calendar)
        let grouped = ECGMonthWindow.months(
            of: inWindow, calendar: calendar)
        let windowDays = ECGMonthWindow.daysInWindow(
            now: now, calendar: calendar)
        let months = grouped.enumerated().map { index, monthRecords in
            Month(
                label: ECGMonthWindow.labels[index],
                daysInWindow: windowDays[index],
                count: monthRecords.count,
                measuredDays: Set(monthRecords.map {
                    calendar.startOfDay(for: $0.recordedAt)
                }).count,
                sharePercent: ECGMonthWindow.sharePercent(
                    count: monthRecords.count, total: inWindow.count))
        }
        let excluded = ECGMonthWindow.excludedCounts(
            records: records, now: now, calendar: calendar)
        return ECGMeasurementMonthCalendar(
            months: months,
            totalCount: inWindow.count,
            outsideWindowCount: excluded.outside,
            todayExcluded: excluded.today,
            futureExcluded: excluded.future)
    }
}
