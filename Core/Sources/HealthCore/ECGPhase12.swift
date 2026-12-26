import Foundation

// Build 132 线B：心电十二期（分类工作日周末、测量工作日周末）。
// 口径：近 90 个完整日（今天不进窗口，与十一期时段一致），
// 按记录日期分工作日（周一至周五）/周末（周六、周日）两边；
// 只按星期几分，法定节假日与调休不识别，假期落在周一至周五
// 仍算工作日，文案明示。两边在窗口内的天数不同（工作日多于
// 周末），条数与占全部比例不直接比多少，逐边同时给出该边天数。
// 分类是苹果系统对单次测量的标注，这里只计数、不解释含义、
// 不作诊断；工作日/周末只描述记录构成与测量习惯。无记录明说，
// 不填零占比、不冒充正常；缺边逐边点名。

/// 两边窗口的共同计算：近 90 个完整日 + 工作日/周末分边。
private enum ECGWeekdayWeekendWindow {
    static let labels = ["工作日", "周末"]
    static let ranges = ["周一至周五", "周六、周日"]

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

    /// 工作日 0（周一至周五）、周末 1（周六、周日）；
    /// weekday 组件显式判定，不依赖 locale 的周末定义。
    static func sideIndex(of date: Date, calendar: Calendar) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return (weekday == 1 || weekday == 7) ? 1 : 0
    }

    static func sides(of records: [ECGSummary],
                      calendar: Calendar) -> [[ECGSummary]] {
        var result: [[ECGSummary]] = [[], []]
        for record in records {
            result[sideIndex(of: record.recordedAt, calendar: calendar)]
                .append(record)
        }
        return result
    }

    /// 窗口内工作日、周末各有多少天（两边天数不同）。
    static func daysInWindow(now: Date, calendar: Calendar) -> [Int] {
        let bounds = bounds(now: now, calendar: calendar)
        var counts = [0, 0]
        var day = bounds.start
        while day < bounds.today {
            counts[sideIndex(of: day, calendar: calendar)] += 1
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
            text += "另有 \(outsideWindowCount) 条在近 90 个完整日窗口之外，未计入工作日周末。"
        }
        if todayExcluded > 0 {
            text += "今天的 \(todayExcluded) 条还没过完完整日，未计入工作日周末。"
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

/// 分类工作日周末：近 90 个完整日逐边条数、占全部比例、出现几类、
/// 最多的一类及其占该边比例。只看记录构成，不解释分类含义。
public struct ECGClassificationWeekdayWeekendCalendar: Sendable {
    public struct Side: Equatable, Sendable, Identifiable {
        public let label: String
        public let rangeLabel: String
        /// 窗口内该边日历天数（两边天数不同）。
        public let daysInWindow: Int
        public let count: Int
        public let classificationCount: Int
        public let topClassification: String?
        public let topCount: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        /// 最多的一类占该边条数百分比（四舍五入）；该边无记录为 nil。
        public var topSharePercent: Int? {
            ECGWeekdayWeekendWindow.sharePercent(count: topCount, total: count)
        }

        public var lineText: String {
            guard count > 0, let topClassification, let topSharePercent,
                  let sharePercent else {
                return "\(label)（\(rangeLabel)）：没有记录"
            }
            return "\(label)（\(rangeLabel)）：\(count) 条 · 占全部 \(sharePercent)%"
                + " · \(classificationCount) 类"
                + " · 最多的是\(topClassification) \(topCount) 条"
                + "，约占该边 \(topSharePercent)%"
        }
    }

    /// 工作日、周末固定序。
    public let sides: [Side]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let note = ECGWeekdayWeekendWindow.excludedNote(
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded, futureExcluded: futureExcluded)
        guard totalCount > 0 else {
            return "近 90 个完整日没有心电记录，分类工作日周末无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。" + note
        }
        let counts = sides.map(\.count)
        var parts = ["近 90 个完整日共 \(totalCount) 条"
            + "（工作日 \(sides[0].daysInWindow) 天、周末 \(sides[1].daysInWindow) 天）"]
        let missing = ECGWeekdayWeekendWindow.missingLabels(counts: counts)
        if !missing.isEmpty {
            parts.append("\(missing.joined(separator: "、"))暂无记录")
        }
        return parts.joined(separator: " · ")
            + "。只按星期几分，法定节假日与调休不识别；"
            + "两边天数不同，条数不直接比多少。"
            + "分类是苹果系统对单次测量的标注，这里只计数、"
            + "不解释含义、不作诊断；工作日与周末差只提示记录构成"
            + "与测量习惯，不证明身体变化；"
            + "某类某一边没出现不代表心脏正常。" + note
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationWeekdayWeekendCalendar {
        let inWindow = ECGWeekdayWeekendWindow.inWindow(
            records, now: now, calendar: calendar)
        let grouped = ECGWeekdayWeekendWindow.sides(
            of: inWindow, calendar: calendar)
        let windowDays = ECGWeekdayWeekendWindow.daysInWindow(
            now: now, calendar: calendar)
        let sides = grouped.enumerated().map { index, sideRecords in
            var counts: [String: Int] = [:]
            for record in sideRecords {
                counts[record.classification, default: 0] += 1
            }
            // 最多的一类：条数降序，并列按名称升序，保证结果稳定。
            let top = counts.sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }.first
            return Side(
                label: ECGWeekdayWeekendWindow.labels[index],
                rangeLabel: ECGWeekdayWeekendWindow.ranges[index],
                daysInWindow: windowDays[index],
                count: sideRecords.count,
                classificationCount: counts.count,
                topClassification: top?.key,
                topCount: top?.value ?? 0,
                sharePercent: ECGWeekdayWeekendWindow.sharePercent(
                    count: sideRecords.count, total: inWindow.count))
        }
        let excluded = ECGWeekdayWeekendWindow.excludedCounts(
            records: records, now: now, calendar: calendar)
        return ECGClassificationWeekdayWeekendCalendar(
            sides: sides,
            totalCount: inWindow.count,
            outsideWindowCount: excluded.outside,
            todayExcluded: excluded.today,
            futureExcluded: excluded.future)
    }
}

/// 测量工作日周末：近 90 个完整日逐边条数、占全部比例与有测天数。
/// 只描述测量习惯，不评价该不该测。
public struct ECGMeasurementWeekdayWeekendCalendar: Sendable {
    public struct Side: Equatable, Sendable, Identifiable {
        public let label: String
        public let rangeLabel: String
        /// 窗口内该边日历天数（两边天数不同）。
        public let daysInWindow: Int
        public let count: Int
        public let measuredDays: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard count > 0, let sharePercent else {
                return "\(label)（\(rangeLabel)）：没有记录"
            }
            return "\(label)（\(rangeLabel)）：\(count) 条（\(measuredDays) 天）"
                + " · 占全部 \(sharePercent)%"
                + " · 该边 \(daysInWindow) 天里有测 \(measuredDays) 天"
        }
    }

    /// 工作日、周末固定序。
    public let sides: [Side]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let note = ECGWeekdayWeekendWindow.excludedNote(
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded, futureExcluded: futureExcluded)
        guard totalCount > 0 else {
            return "近 90 个完整日没有心电记录，测量工作日周末无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。" + note
        }
        let counts = sides.map(\.count)
        var parts = ["近 90 个完整日共 \(totalCount) 条"
            + "（工作日 \(sides[0].daysInWindow) 天、周末 \(sides[1].daysInWindow) 天）"]
        let missing = ECGWeekdayWeekendWindow.missingLabels(counts: counts)
        if !missing.isEmpty {
            parts.append("\(missing.joined(separator: "、"))暂无记录")
        }
        return parts.joined(separator: " · ")
            + "。只按星期几分，法定节假日与调休不识别；"
            + "两边天数不同，条数不直接比多少，看有测天数占该边天数。"
            + "工作日与周末只描述测量习惯，不证明身体变化，"
            + "也不评价该不该测；某一边没测只说明没测，不代表心脏正常。"
            + "有不适请及时就医，不要等工作日或周末。" + note
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementWeekdayWeekendCalendar {
        let inWindow = ECGWeekdayWeekendWindow.inWindow(
            records, now: now, calendar: calendar)
        let grouped = ECGWeekdayWeekendWindow.sides(
            of: inWindow, calendar: calendar)
        let windowDays = ECGWeekdayWeekendWindow.daysInWindow(
            now: now, calendar: calendar)
        let sides = grouped.enumerated().map { index, sideRecords in
            Side(
                label: ECGWeekdayWeekendWindow.labels[index],
                rangeLabel: ECGWeekdayWeekendWindow.ranges[index],
                daysInWindow: windowDays[index],
                count: sideRecords.count,
                measuredDays: Set(sideRecords.map {
                    calendar.startOfDay(for: $0.recordedAt)
                }).count,
                sharePercent: ECGWeekdayWeekendWindow.sharePercent(
                    count: sideRecords.count, total: inWindow.count))
        }
        let excluded = ECGWeekdayWeekendWindow.excludedCounts(
            records: records, now: now, calendar: calendar)
        return ECGMeasurementWeekdayWeekendCalendar(
            sides: sides,
            totalCount: inWindow.count,
            outsideWindowCount: excluded.outside,
            todayExcluded: excluded.today,
            futureExcluded: excluded.future)
    }
}
