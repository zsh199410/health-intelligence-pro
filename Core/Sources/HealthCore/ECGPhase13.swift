import Foundation

// Build 137 线B：心电十三期（分类星期几、测量星期几）。
// 口径：近 90 个完整日（今天不进窗口，与十一期时段、
// 十二期工作日周末一致），按记录日期分周一至周日七天
// 逐天列；只按星期几分，法定节假日与调休不识别，假期
// 落在哪天仍按那个星期几算，文案明示。与十二期的区别：
// 不再把周一至周五、周六周日各并成一边，而是七天逐天
// 列，各星期在窗口内的天数不同，条数不直接比多少，
// 逐天同时给出窗口内该星期天数。分类是苹果系统对单次
// 测量的标注，这里只计数、不解释含义、不作诊断；星期
// 之间差只描述记录构成与测量习惯。无记录明说，不填零
// 占比、不冒充正常；缺天逐天点名。

/// 七天窗口的共同计算：近 90 个完整日 + 周一至周日分天。
private enum ECGWeekdayWindow {
    static let labels = ["周一", "周二", "周三", "周四",
                         "周五", "周六", "周日"]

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

    /// 周一 0 至周日 6；weekday 组件显式判定
    /// （周日为 1、周一为 2），不依赖 locale 的周首定义。
    static func dayIndex(of date: Date, calendar: Calendar) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return (weekday + 5) % 7
    }

    static func days(of records: [ECGSummary],
                     calendar: Calendar) -> [[ECGSummary]] {
        var result: [[ECGSummary]] = Array(repeating: [], count: 7)
        for record in records {
            result[dayIndex(of: record.recordedAt, calendar: calendar)]
                .append(record)
        }
        return result
    }

    /// 窗口内周一至周日各有多少天（各星期天数不同）。
    static func daysInWindow(now: Date, calendar: Calendar) -> [Int] {
        let bounds = bounds(now: now, calendar: calendar)
        var counts = Array(repeating: 0, count: 7)
        var day = bounds.start
        while day < bounds.today {
            counts[dayIndex(of: day, calendar: calendar)] += 1
            guard let next = calendar.date(byAdding: .day, value: 1, to: day)
            else { break }
            day = next
        }
        return counts
    }

    static func missingLabels(counts: [Int]) -> [String] {
        labels.enumerated().compactMap { index, label in
            counts[index] == 0 ? label : nil
        }
    }

    static func sharePercent(count: Int, total: Int) -> Int? {
        guard total > 0 else { return nil }
        return Int((Double(count) / Double(total) * 100).rounded())
    }

    /// 窗口外、今天与未来记录的附注；三者都为零时为空串。
    static func excludedNote(outsideWindowCount: Int, todayExcluded: Int,
                             futureExcluded: Int) -> String {
        var text = ""
        if outsideWindowCount > 0 {
            text += "另有 \(outsideWindowCount) 条在近 90 个完整日窗口之外，未计入星期几。"
        }
        if todayExcluded > 0 {
            text += "今天的 \(todayExcluded) 条还没过完完整日，未计入星期几。"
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

/// 分类星期几：近 90 个完整日逐天条数、占全部比例、出现几类、
/// 最多的一类及其占该天比例。只看记录构成，不解释分类含义。
public struct ECGClassificationWeekdayCalendar: Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        public let label: String
        /// 窗口内该星期日历天数（各星期天数不同）。
        public let daysInWindow: Int
        public let count: Int
        public let classificationCount: Int
        public let topClassification: String?
        public let topCount: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        /// 最多的一类占该天条数百分比（四舍五入）；该天无记录为 nil。
        public var topSharePercent: Int? {
            ECGWeekdayWindow.sharePercent(count: topCount, total: count)
        }

        public var lineText: String {
            guard count > 0, let topClassification, let topSharePercent,
                  let sharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条 · 占全部 \(sharePercent)%"
                + " · \(classificationCount) 类"
                + " · 最多的是\(topClassification) \(topCount) 条"
                + "，约占该天 \(topSharePercent)%"
        }
    }

    /// 周一至周日固定序。
    public let days: [Day]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let note = ECGWeekdayWindow.excludedNote(
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded, futureExcluded: futureExcluded)
        guard totalCount > 0 else {
            return "近 90 个完整日没有心电记录，分类星期几无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。" + note
        }
        let counts = days.map(\.count)
        var parts = ["近 90 个完整日共 \(totalCount) 条"]
        let missing = ECGWeekdayWindow.missingLabels(counts: counts)
        if !missing.isEmpty {
            parts.append("\(missing.joined(separator: "、"))暂无记录")
        }
        return parts.joined(separator: " · ")
            + "。只按星期几分，法定节假日与调休不识别；"
            + "各星期在窗口内的天数不同，条数不直接比多少，"
            + "记录少的星期最多的一类易被单次测量左右。"
            + "分类是苹果系统对单次测量的标注，这里只计数、"
            + "不解释含义、不作诊断；星期之间差只提示记录构成"
            + "与测量习惯，不证明身体变化；"
            + "某类某天没出现不代表心脏正常。" + note
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationWeekdayCalendar {
        let inWindow = ECGWeekdayWindow.inWindow(
            records, now: now, calendar: calendar)
        let grouped = ECGWeekdayWindow.days(
            of: inWindow, calendar: calendar)
        let windowDays = ECGWeekdayWindow.daysInWindow(
            now: now, calendar: calendar)
        let days = grouped.enumerated().map { index, dayRecords in
            var counts: [String: Int] = [:]
            for record in dayRecords {
                counts[record.classification, default: 0] += 1
            }
            // 最多的一类：条数降序，并列按名称升序，保证结果稳定。
            let top = counts.sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }.first
            return Day(
                label: ECGWeekdayWindow.labels[index],
                daysInWindow: windowDays[index],
                count: dayRecords.count,
                classificationCount: counts.count,
                topClassification: top?.key,
                topCount: top?.value ?? 0,
                sharePercent: ECGWeekdayWindow.sharePercent(
                    count: dayRecords.count, total: inWindow.count))
        }
        let excluded = ECGWeekdayWindow.excludedCounts(
            records: records, now: now, calendar: calendar)
        return ECGClassificationWeekdayCalendar(
            days: days,
            totalCount: inWindow.count,
            outsideWindowCount: excluded.outside,
            todayExcluded: excluded.today,
            futureExcluded: excluded.future)
    }
}

/// 测量星期几：近 90 个完整日逐天条数、占全部比例与有测天数。
/// 只描述测量习惯，不评价该不该测。
public struct ECGMeasurementWeekdayCalendar: Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        public let label: String
        /// 窗口内该星期日历天数（各星期天数不同）。
        public let daysInWindow: Int
        public let count: Int
        public let measuredDays: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard count > 0, let sharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条（\(measuredDays) 天）"
                + " · 占全部 \(sharePercent)%"
                + " · 窗口内 \(daysInWindow) 个\(label)里有测 \(measuredDays) 天"
        }
    }

    /// 周一至周日固定序。
    public let days: [Day]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let note = ECGWeekdayWindow.excludedNote(
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded, futureExcluded: futureExcluded)
        guard totalCount > 0 else {
            return "近 90 个完整日没有心电记录，测量星期几无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。" + note
        }
        let counts = days.map(\.count)
        var parts = ["近 90 个完整日共 \(totalCount) 条"]
        let missing = ECGWeekdayWindow.missingLabels(counts: counts)
        if !missing.isEmpty {
            parts.append("\(missing.joined(separator: "、"))暂无记录")
        }
        return parts.joined(separator: " · ")
            + "。只按星期几分，法定节假日与调休不识别；"
            + "各星期在窗口内的天数不同，条数不直接比多少，"
            + "看有测天数占窗口内该星期天数。"
            + "星期之间只描述测量习惯，不证明身体变化，"
            + "也不评价该不该测；某天没测只说明没测，不代表心脏正常。"
            + "有不适请及时就医，不要等星期几。" + note
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementWeekdayCalendar {
        let inWindow = ECGWeekdayWindow.inWindow(
            records, now: now, calendar: calendar)
        let grouped = ECGWeekdayWindow.days(
            of: inWindow, calendar: calendar)
        let windowDays = ECGWeekdayWindow.daysInWindow(
            now: now, calendar: calendar)
        let days = grouped.enumerated().map { index, dayRecords in
            Day(
                label: ECGWeekdayWindow.labels[index],
                daysInWindow: windowDays[index],
                count: dayRecords.count,
                measuredDays: Set(dayRecords.map {
                    calendar.startOfDay(for: $0.recordedAt)
                }).count,
                sharePercent: ECGWeekdayWindow.sharePercent(
                    count: dayRecords.count, total: inWindow.count))
        }
        let excluded = ECGWeekdayWindow.excludedCounts(
            records: records, now: now, calendar: calendar)
        return ECGMeasurementWeekdayCalendar(
            days: days,
            totalCount: inWindow.count,
            outsideWindowCount: excluded.outside,
            todayExcluded: excluded.today,
            futureExcluded: excluded.future)
    }
}
