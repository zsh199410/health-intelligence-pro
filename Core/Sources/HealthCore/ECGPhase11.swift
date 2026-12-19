import Foundation

// Build 127 线B：心电十一期（分类时段、测量时段）。
// 口径：近 90 个完整日（今天不进窗口，与全景/压力/睡眠十一期一致），
// 晨 6–12 时、午 12–18 时、晚 18–24 时、夜 0–6 时四段。
// 与四期「测量时段规律」（含今天、只数条数与典型时刻）的区别：
// 这里只算完整日，分类看逐时段构成，测量看逐时段有测天数与
// 工作日/周末拆分。分类是苹果系统对单次测量的标注，这里只计数、
// 不解释含义、不作诊断；时段只描述记录构成与测量习惯。无记录明说，
// 不填零占比、不冒充正常；缺段逐段点名。

/// 四段窗口的共同计算：近 90 个完整日 + 晨/午/晚/夜分段。
private enum ECGDaypartWindow {
    static let labels = ["晨间", "午间", "晚间", "夜间"]
    static let ranges = ["6–12时", "12–18时", "18–24时", "0–6时"]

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

    /// 晨 0（6–12 时）、午 1（12–18 时）、晚 2（18–24 时）、夜 3（0–6 时）。
    static func segmentIndex(of date: Date, calendar: Calendar) -> Int {
        switch calendar.component(.hour, from: date) {
        case 6..<12: return 0
        case 12..<18: return 1
        case 18..<24: return 2
        default: return 3
        }
    }

    static func segments(of records: [ECGSummary],
                         calendar: Calendar) -> [[ECGSummary]] {
        var result: [[ECGSummary]] = [[], [], [], []]
        for record in records {
            result[segmentIndex(of: record.recordedAt, calendar: calendar)]
                .append(record)
        }
        return result
    }

    /// 记录最集中的时段下标；并列取晨→午→晚→夜顺序中靠前者，保证稳定。
    static func busiestIndex(counts: [Int]) -> Int? {
        guard let max = counts.max(), max > 0 else { return nil }
        return counts.firstIndex(of: max)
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
            text += "另有 \(outsideWindowCount) 条在近 90 个完整日窗口之外，未计入时段。"
        }
        if todayExcluded > 0 {
            text += "今天的 \(todayExcluded) 条还没过完完整日，未计入时段。"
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

/// 分类时段：近 90 个完整日逐时段条数、占全部比例、出现几类、
/// 最多的一类及其占该时段比例。只看记录构成，不解释分类含义。
public struct ECGClassificationDaypartCalendar: Sendable {
    public struct Segment: Equatable, Sendable, Identifiable {
        public let label: String
        public let rangeLabel: String
        public let count: Int
        public let classificationCount: Int
        public let topClassification: String?
        public let topCount: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        /// 最多的一类占该时段条数百分比（四舍五入）；该时段无记录为 nil。
        public var topSharePercent: Int? {
            ECGDaypartWindow.sharePercent(count: topCount, total: count)
        }

        public var lineText: String {
            guard count > 0, let topClassification, let topSharePercent,
                  let sharePercent else {
                return "\(label)（\(rangeLabel)）：没有记录"
            }
            return "\(label)（\(rangeLabel)）：\(count) 条 · 占全部 \(sharePercent)%"
                + " · \(classificationCount) 类"
                + " · 最多的是\(topClassification) \(topCount) 条"
                + "，约占该时段 \(topSharePercent)%"
        }
    }

    /// 晨、午、晚、夜固定序。
    public let segments: [Segment]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let note = ECGDaypartWindow.excludedNote(
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded, futureExcluded: futureExcluded)
        guard totalCount > 0 else {
            return "近 90 个完整日没有心电记录，分类时段无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。" + note
        }
        let counts = segments.map(\.count)
        var parts = ["近 90 个完整日共 \(totalCount) 条"]
        if let busiest = ECGDaypartWindow.busiestIndex(counts: counts),
           let share = segments[busiest].sharePercent {
            parts.append("记录最集中在\(segments[busiest].label)"
                + "（\(counts[busiest]) 条，占 \(share)%）")
        }
        let missing = ECGDaypartWindow.missingLabels(counts: counts)
        if !missing.isEmpty {
            parts.append("\(missing.joined(separator: "、"))暂无记录")
        }
        return parts.joined(separator: " · ")
            + "。分类是苹果系统对单次测量的标注，这里只计数、"
            + "不解释含义、不作诊断；时段差只提示记录构成与测量习惯，"
            + "不证明身体变化，对照时看相近时段；"
            + "某类某个时段没出现不代表心脏正常。" + note
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationDaypartCalendar {
        let inWindow = ECGDaypartWindow.inWindow(
            records, now: now, calendar: calendar)
        let grouped = ECGDaypartWindow.segments(
            of: inWindow, calendar: calendar)
        let segments = grouped.enumerated().map { index, segmentRecords in
            var counts: [String: Int] = [:]
            for record in segmentRecords {
                counts[record.classification, default: 0] += 1
            }
            // 最多的一类：条数降序，并列按名称升序，保证结果稳定。
            let top = counts.sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }.first
            return Segment(
                label: ECGDaypartWindow.labels[index],
                rangeLabel: ECGDaypartWindow.ranges[index],
                count: segmentRecords.count,
                classificationCount: counts.count,
                topClassification: top?.key,
                topCount: top?.value ?? 0,
                sharePercent: ECGDaypartWindow.sharePercent(
                    count: segmentRecords.count, total: inWindow.count))
        }
        let excluded = ECGDaypartWindow.excludedCounts(
            records: records, now: now, calendar: calendar)
        return ECGClassificationDaypartCalendar(
            segments: segments,
            totalCount: inWindow.count,
            outsideWindowCount: excluded.outside,
            todayExcluded: excluded.today,
            futureExcluded: excluded.future)
    }
}

/// 测量时段：近 90 个完整日逐时段条数、占全部比例、有测天数与
/// 工作日/周末拆分。只描述测量习惯，不评价该不该测。
public struct ECGMeasurementDaypartCalendar: Sendable {
    public struct Segment: Equatable, Sendable, Identifiable {
        public let label: String
        public let rangeLabel: String
        public let count: Int
        public let measuredDays: Int
        public let weekdayCount: Int
        public let weekendCount: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard count > 0, let sharePercent else {
                return "\(label)（\(rangeLabel)）：没有记录"
            }
            return "\(label)（\(rangeLabel)）：\(count) 条（\(measuredDays) 天）"
                + " · 占全部 \(sharePercent)%"
                + " · 工作日 \(weekdayCount) 条 · 周末 \(weekendCount) 条"
        }
    }

    /// 晨、午、晚、夜固定序。
    public let segments: [Segment]
    public let totalCount: Int
    public let outsideWindowCount: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let note = ECGDaypartWindow.excludedNote(
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded, futureExcluded: futureExcluded)
        guard totalCount > 0 else {
            return "近 90 个完整日没有心电记录，测量时段无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。" + note
        }
        let counts = segments.map(\.count)
        var parts = ["近 90 个完整日共 \(totalCount) 条"]
        if let busiest = ECGDaypartWindow.busiestIndex(counts: counts),
           let share = segments[busiest].sharePercent {
            parts.append("测量最集中在\(segments[busiest].label)"
                + "（\(counts[busiest]) 条，占 \(share)%）")
        }
        let missing = ECGDaypartWindow.missingLabels(counts: counts)
        if !missing.isEmpty {
            parts.append("\(missing.joined(separator: "、"))暂无记录")
        }
        return parts.joined(separator: " · ")
            + "。时段只描述测量习惯，不证明身体变化，也不评价该不该测；"
            + "某个时段没测只说明没测，不代表心脏正常。"
            + "有不适请及时就医，不要等时段。" + note
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementDaypartCalendar {
        let inWindow = ECGDaypartWindow.inWindow(
            records, now: now, calendar: calendar)
        let grouped = ECGDaypartWindow.segments(
            of: inWindow, calendar: calendar)
        let segments = grouped.enumerated().map { index, segmentRecords in
            // weekday: 1=周日 … 7=周六；周末为 1 与 7。
            let weekend = segmentRecords.filter {
                let day = calendar.component(.weekday, from: $0.recordedAt)
                return day == 1 || day == 7
            }.count
            return Segment(
                label: ECGDaypartWindow.labels[index],
                rangeLabel: ECGDaypartWindow.ranges[index],
                count: segmentRecords.count,
                measuredDays: Set(segmentRecords.map {
                    calendar.startOfDay(for: $0.recordedAt)
                }).count,
                weekdayCount: segmentRecords.count - weekend,
                weekendCount: weekend,
                sharePercent: ECGDaypartWindow.sharePercent(
                    count: segmentRecords.count, total: inWindow.count))
        }
        let excluded = ECGDaypartWindow.excludedCounts(
            records: records, now: now, calendar: calendar)
        return ECGMeasurementDaypartCalendar(
            segments: segments,
            totalCount: inWindow.count,
            outsideWindowCount: excluded.outside,
            todayExcluded: excluded.today,
            futureExcluded: excluded.future)
    }
}
