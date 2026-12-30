import Foundation

/// Build 128 线B：记录页十一期纯逻辑。
/// 症状时段 / 日志时段。
/// 口径：近 90 个完整日（今天不进窗口，与全景/压力/心电十一期一致），
/// 晨 6–12 时、午 12–18 时、晚 18–24 时、夜 0–6 时四段。
/// 日志时间戳是用户记下的记录时刻（零点也按夜间计，与日汇总
/// 零点锚点不同），不一定是症状开始的时刻；时段只描述记录
/// 分布与记录习惯。没记不等于没有症状，症状部分只数记录、
/// 不表示严重程度、不作诊断；日志时段只看记录习惯，
/// 久没记录不代表相关问题消失。无记录明说，不填零占比；
/// 缺段逐段点名，窗口外/今天/未来单列。
public enum RecordsDeepeningPhase11 {

    public struct Segment: Equatable, Sendable, Identifiable {
        public let label: String
        public let rangeLabel: String
        public let count: Int
        /// 有记录的天数（同日同时段多条只算一天）。
        public let recordedDays: Int
        public let weekdayCount: Int
        public let weekendCount: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard count > 0, let sharePercent else {
                return "\(label)（\(rangeLabel)）：没有记录"
            }
            return "\(label)（\(rangeLabel)）：\(count) 条（\(recordedDays) 天）"
                + " · 占全部 \(sharePercent)%"
                + " · 工作日 \(weekdayCount) 条 · 周末 \(weekendCount) 条"
        }
    }

    public struct DaypartCalendar: Equatable, Sendable {
        /// 晨、午、晚、夜固定序。
        public let segments: [Segment]
        public let totalCount: Int
        public let outsideWindowCount: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    private static let labels = ["晨间", "午间", "晚间", "夜间"]
    private static let ranges = ["6–12时", "12–18时", "18–24时", "0–6时"]

    /// 症状时段：只数类别为「症状」的日志。
    public static func symptomDaypartCalendar(entries: [JournalEntry], now: Date,
                                              calendar: Calendar = .current) -> DaypartCalendar {
        daypart(entries: entries.filter { $0.category == .symptom }, now: now,
                calendar: calendar, noun: "症状记录",
                emptyText: "近 90 个完整日没有症状记录，症状时段无从统计。"
                    + "没记不等于没有症状，只是没记下来。",
                footer: "日志时间是记下的时刻，不一定是症状开始的时刻；"
                    + "时段只看记录分布，不表示严重程度、不作诊断，"
                    + "某个时段没记不代表那个时段没有症状。"
                    + "症状持续或加重请及时就医，不要等时段。")
    }

    /// 日志时段：全部类别日志。
    public static func journalDaypartCalendar(entries: [JournalEntry], now: Date,
                                              calendar: Calendar = .current) -> DaypartCalendar {
        daypart(entries: entries, now: now, calendar: calendar, noun: "日志",
                emptyText: "近 90 个完整日没有日志，日志时段无从统计。"
                    + "久没记录不代表相关问题消失，只是没记下来。",
                footer: "时段只看记录习惯，不证明身体变化；"
                    + "某个时段没记只说明没在那个时段记，"
                    + "久没记录不代表相关问题消失。")
    }

    private static func daypart(entries: [JournalEntry], now: Date, calendar: Calendar,
                                noun: String, emptyText: String,
                                footer: String) -> DaypartCalendar {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -90, to: today) ?? today
        let inWindow = entries.filter { $0.timestamp >= start && $0.timestamp < today }
        let outsideWindowCount = entries.filter { $0.timestamp < start }.count
        let todayExcluded = entries.filter {
            $0.timestamp >= today && $0.timestamp <= now
        }.count
        let futureExcluded = entries.filter { $0.timestamp > now }.count

        var grouped: [[JournalEntry]] = [[], [], [], []]
        for entry in inWindow {
            grouped[segmentIndex(of: entry.timestamp, calendar: calendar)].append(entry)
        }
        let segments = grouped.enumerated().map { index, segmentEntries in
            // weekday: 1=周日 … 7=周六；周末为 1 与 7。
            let weekend = segmentEntries.filter {
                let day = calendar.component(.weekday, from: $0.timestamp)
                return day == 1 || day == 7
            }.count
            return Segment(
                label: labels[index],
                rangeLabel: ranges[index],
                count: segmentEntries.count,
                recordedDays: Set(segmentEntries.map {
                    calendar.startOfDay(for: $0.timestamp)
                }).count,
                weekdayCount: segmentEntries.count - weekend,
                weekendCount: weekend,
                sharePercent: sharePercent(count: segmentEntries.count,
                                           total: inWindow.count))
        }

        var note = ""
        if outsideWindowCount > 0 {
            note += "另有 \(outsideWindowCount) 条在近 90 个完整日窗口之外，未计入时段。"
        }
        if todayExcluded > 0 {
            note += "今天的 \(todayExcluded) 条还没过完完整日，未计入时段。"
        }
        if futureExcluded > 0 {
            note += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }

        let summary: String
        if inWindow.isEmpty {
            summary = emptyText + note
        } else {
            let counts = segments.map(\.count)
            var parts = ["近 90 个完整日共 \(inWindow.count) 条\(noun)"]
            if let busiest = busiestIndex(counts: counts),
               let share = segments[busiest].sharePercent {
                parts.append("记录最集中在\(segments[busiest].label)"
                    + "（\(counts[busiest]) 条，占 \(share)%）")
            }
            let missing = labels.enumerated().compactMap { index, label in
                counts[index] == 0 ? label : nil
            }
            if !missing.isEmpty {
                parts.append("\(missing.joined(separator: "、"))暂无记录")
            }
            summary = parts.joined(separator: " · ") + "。" + footer + note
        }

        return DaypartCalendar(segments: segments, totalCount: inWindow.count,
                               outsideWindowCount: outsideWindowCount,
                               todayExcluded: todayExcluded,
                               futureExcluded: futureExcluded,
                               summaryLine: summary)
    }

    /// 晨 0（6–12 时）、午 1（12–18 时）、晚 2（18–24 时）、夜 3（0–6 时）。
    private static func segmentIndex(of date: Date, calendar: Calendar) -> Int {
        switch calendar.component(.hour, from: date) {
        case 6..<12: return 0
        case 12..<18: return 1
        case 18..<24: return 2
        default: return 3
        }
    }

    /// 记录最集中的时段下标；并列取晨→午→晚→夜顺序中靠前者，保证稳定。
    private static func busiestIndex(counts: [Int]) -> Int? {
        guard let max = counts.max(), max > 0 else { return nil }
        return counts.firstIndex(of: max)
    }

    private static func sharePercent(count: Int, total: Int) -> Int? {
        guard total > 0 else { return nil }
        return Int((Double(count) / Double(total) * 100).rounded())
    }
}
