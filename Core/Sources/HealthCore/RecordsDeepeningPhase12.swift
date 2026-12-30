import Foundation

/// Build 133 线B：记录页十二期纯逻辑。
/// 症状工作日周末 / 日志工作日周末。
/// 口径：近 90 个完整日（今天不进窗口，与十一期时段一致），
/// 按记录日期分工作日（周一至周五）/周末（周六、周日）两边；
/// 只按星期几分，法定节假日与调休不识别，假期落在周一至周五
/// 仍算工作日，文案明示。两边在窗口内的天数不同（工作日多于
/// 周末），条数与占全部比例不直接比多少，逐边同时给出该边天数
/// 与有记天数。日志时间戳是用户记下的记录时刻，不一定是症状
/// 开始的时刻；工作日/周末只描述记录分布与记录习惯。没记不
/// 等于没有症状，症状部分只数记录、不表示严重程度、不作诊断；
/// 日志部分只看记录习惯，久没记录不代表相关问题消失。
/// 无记录明说，不填零占比；缺边逐边点名，窗口外/今天/未来单列。
public enum RecordsDeepeningPhase12 {

    public struct Side: Equatable, Sendable, Identifiable {
        public let label: String
        public let rangeLabel: String
        /// 窗口内该边日历天数（两边天数不同）。
        public let daysInWindow: Int
        public let count: Int
        /// 有记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard count > 0, let sharePercent else {
                return "\(label)（\(rangeLabel)）：没有记录"
            }
            return "\(label)（\(rangeLabel)）：\(count) 条（\(recordedDays) 天）"
                + " · 占全部 \(sharePercent)%"
                + " · 该边 \(daysInWindow) 天里有记 \(recordedDays) 天"
        }
    }

    public struct WeekdayWeekendCalendar: Equatable, Sendable {
        /// 工作日、周末固定序。
        public let sides: [Side]
        public let totalCount: Int
        public let outsideWindowCount: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    private static let labels = ["工作日", "周末"]
    private static let ranges = ["周一至周五", "周六、周日"]

    /// 症状工作日周末：只数类别为「症状」的日志。
    public static func symptomWeekdayWeekendCalendar(
        entries: [JournalEntry], now: Date,
        calendar: Calendar = .current) -> WeekdayWeekendCalendar {
        weekdayWeekend(
            entries: entries.filter { $0.category == .symptom }, now: now,
            calendar: calendar, noun: "症状记录",
            emptyText: "近 90 个完整日没有症状记录，症状工作日周末无从统计。"
                + "没记不等于没有症状，只是没记下来。",
            footer: "日志时间是记下的时刻，不一定是症状开始的时刻；"
                + "工作日与周末只看记录分布，不表示严重程度、不作诊断，"
                + "某一边没记不代表那几天没有症状。"
                + "症状持续或加重请及时就医，不要等工作日或周末。")
    }

    /// 日志工作日周末：全部类别日志。
    public static func journalWeekdayWeekendCalendar(
        entries: [JournalEntry], now: Date,
        calendar: Calendar = .current) -> WeekdayWeekendCalendar {
        weekdayWeekend(
            entries: entries, now: now, calendar: calendar, noun: "日志",
            emptyText: "近 90 个完整日没有日志，日志工作日周末无从统计。"
                + "久没记录不代表相关问题消失，只是没记下来。",
            footer: "工作日与周末只看记录习惯，不证明身体变化；"
                + "某一边没记只说明没在那几天记，"
                + "久没记录不代表相关问题消失。")
    }

    private static func weekdayWeekend(
        entries: [JournalEntry], now: Date, calendar: Calendar,
        noun: String, emptyText: String,
        footer: String) -> WeekdayWeekendCalendar {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -90, to: today) ?? today
        let inWindow = entries.filter { $0.timestamp >= start && $0.timestamp < today }
        let outsideWindowCount = entries.filter { $0.timestamp < start }.count
        let todayExcluded = entries.filter {
            $0.timestamp >= today && $0.timestamp <= now
        }.count
        let futureExcluded = entries.filter { $0.timestamp > now }.count

        var grouped: [[JournalEntry]] = [[], []]
        for entry in inWindow {
            grouped[sideIndex(of: entry.timestamp, calendar: calendar)].append(entry)
        }
        let windowDays = daysInWindow(start: start, today: today, calendar: calendar)
        let sides = grouped.enumerated().map { index, sideEntries in
            Side(
                label: labels[index],
                rangeLabel: ranges[index],
                daysInWindow: windowDays[index],
                count: sideEntries.count,
                recordedDays: Set(sideEntries.map {
                    calendar.startOfDay(for: $0.timestamp)
                }).count,
                sharePercent: sharePercent(count: sideEntries.count,
                                           total: inWindow.count))
        }

        var note = ""
        if outsideWindowCount > 0 {
            note += "另有 \(outsideWindowCount) 条在近 90 个完整日窗口之外，未计入工作日周末。"
        }
        if todayExcluded > 0 {
            note += "今天的 \(todayExcluded) 条还没过完完整日，未计入工作日周末。"
        }
        if futureExcluded > 0 {
            note += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }

        let summary: String
        if inWindow.isEmpty {
            summary = emptyText + note
        } else {
            var parts = ["近 90 个完整日共 \(inWindow.count) 条\(noun)"
                + "（工作日 \(sides[0].daysInWindow) 天、周末 \(sides[1].daysInWindow) 天）"]
            let missing = labels.enumerated().compactMap { index, label in
                sides[index].count == 0 ? label : nil
            }
            if !missing.isEmpty {
                parts.append("\(missing.joined(separator: "、"))暂无记录")
            }
            summary = parts.joined(separator: " · ")
                + "。只按星期几分，法定节假日与调休不识别；"
                + "两边天数不同，条数不直接比多少，看有记天数占该边天数。"
                + footer + note
        }

        return WeekdayWeekendCalendar(
            sides: sides, totalCount: inWindow.count,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            summaryLine: summary)
    }

    /// 工作日 0（周一至周五）、周末 1（周六、周日）；
    /// weekday 组件显式判定，不依赖 locale 的周末定义。
    private static func sideIndex(of date: Date, calendar: Calendar) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return (weekday == 1 || weekday == 7) ? 1 : 0
    }

    /// 窗口内工作日、周末各有多少天（两边天数不同）。
    private static func daysInWindow(start: Date, today: Date,
                                     calendar: Calendar) -> [Int] {
        var counts = [0, 0]
        var day = start
        while day < today {
            counts[sideIndex(of: day, calendar: calendar)] += 1
            guard let next = calendar.date(byAdding: .day, value: 1, to: day)
            else { break }
            day = next
        }
        return counts
    }

    private static func sharePercent(count: Int, total: Int) -> Int? {
        guard total > 0 else { return nil }
        return Int((Double(count) / Double(total) * 100).rounded())
    }
}
