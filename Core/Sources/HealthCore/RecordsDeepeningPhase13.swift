import Foundation

/// Build 138 线B：记录页十三期纯逻辑。
/// 症状星期几 / 日志星期几。
/// 口径：近 90 个完整日（今天不进窗口，与十一期时段、
/// 十二期工作日周末一致），按记录日期分周一至周日七天
/// 逐天列；只按星期几分，法定节假日与调休不识别，假期
/// 落在哪天仍按那个星期几算，文案明示。与十二期的区别：
/// 不再把周一至周五、周六周日各并成一边，而是七天逐天
/// 列，各星期在窗口内的天数不同，条数与占全部比例不直接
/// 比多少，逐天同时给出该星期天数与有记天数。日志时间戳
/// 是用户记下的记录时刻，不一定是症状开始的时刻；星期几
/// 只描述记录分布与记录习惯。没记不等于没有症状，症状部分
/// 只数记录、不表示严重程度、不作诊断；日志部分只看记录
/// 习惯，久没记录不代表相关问题消失。
/// 无记录明说，不填零占比；缺天逐天点名，窗口外/今天/未来单列。
public enum RecordsDeepeningPhase13 {

    public struct Day: Equatable, Sendable, Identifiable {
        public let label: String
        /// 窗口内该星期日历天数（各星期天数不同）。
        public let daysInWindow: Int
        public let count: Int
        /// 有记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 占窗口内全部条数百分比（四舍五入）；窗口内无记录为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard count > 0, let sharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条（\(recordedDays) 天）"
                + " · 占全部 \(sharePercent)%"
                + " · 该星期 \(daysInWindow) 天里有记 \(recordedDays) 天"
        }
    }

    public struct WeekdayCalendar: Equatable, Sendable {
        /// 周一至周日固定序。
        public let days: [Day]
        public let totalCount: Int
        public let outsideWindowCount: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    private static let labels = ["周一", "周二", "周三", "周四",
                                 "周五", "周六", "周日"]

    /// 症状星期几：只数类别为「症状」的日志。
    public static func symptomWeekdayCalendar(
        entries: [JournalEntry], now: Date,
        calendar: Calendar = .current) -> WeekdayCalendar {
        weekday(
            entries: entries.filter { $0.category == .symptom }, now: now,
            calendar: calendar, noun: "症状记录",
            emptyText: "近 90 个完整日没有症状记录，症状星期几无从统计。"
                + "没记不等于没有症状，只是没记下来。",
            footer: "日志时间是记下的时刻，不一定是症状开始的时刻；"
                + "星期几只看记录分布，不表示严重程度、不作诊断，"
                + "某天没记不代表那个星期几没有症状。"
                + "症状持续或加重请及时就医，不要等星期几。")
    }

    /// 日志星期几：全部类别日志。
    public static func journalWeekdayCalendar(
        entries: [JournalEntry], now: Date,
        calendar: Calendar = .current) -> WeekdayCalendar {
        weekday(
            entries: entries, now: now, calendar: calendar, noun: "日志",
            emptyText: "近 90 个完整日没有日志，日志星期几无从统计。"
                + "久没记录不代表相关问题消失，只是没记下来。",
            footer: "星期几只看记录习惯，不证明身体变化；"
                + "某天没记只说明没在那个星期几记，"
                + "久没记录不代表相关问题消失。")
    }

    private static func weekday(
        entries: [JournalEntry], now: Date, calendar: Calendar,
        noun: String, emptyText: String,
        footer: String) -> WeekdayCalendar {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -90, to: today) ?? today
        let inWindow = entries.filter { $0.timestamp >= start && $0.timestamp < today }
        let outsideWindowCount = entries.filter { $0.timestamp < start }.count
        let todayExcluded = entries.filter {
            $0.timestamp >= today && $0.timestamp <= now
        }.count
        let futureExcluded = entries.filter { $0.timestamp > now }.count

        var grouped: [[JournalEntry]] = Array(repeating: [], count: 7)
        for entry in inWindow {
            grouped[dayIndex(of: entry.timestamp, calendar: calendar)].append(entry)
        }
        let windowDays = daysInWindow(start: start, today: today, calendar: calendar)
        let days = grouped.enumerated().map { index, dayEntries in
            Day(
                label: labels[index],
                daysInWindow: windowDays[index],
                count: dayEntries.count,
                recordedDays: Set(dayEntries.map {
                    calendar.startOfDay(for: $0.timestamp)
                }).count,
                sharePercent: sharePercent(count: dayEntries.count,
                                           total: inWindow.count))
        }

        var note = ""
        if outsideWindowCount > 0 {
            note += "另有 \(outsideWindowCount) 条在近 90 个完整日窗口之外，未计入星期几。"
        }
        if todayExcluded > 0 {
            note += "今天的 \(todayExcluded) 条还没过完完整日，未计入星期几。"
        }
        if futureExcluded > 0 {
            note += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }

        let summary: String
        if inWindow.isEmpty {
            summary = emptyText + note
        } else {
            let windowText = windowDays.map(String.init)
                .joined(separator: "、")
            var parts = ["近 90 个完整日共 \(inWindow.count) 条\(noun)"
                + "（窗口内周一至周日各 \(windowText) 天）"]
            let missing = labels.enumerated().compactMap { index, label in
                days[index].count == 0 ? label : nil
            }
            if !missing.isEmpty {
                parts.append("\(missing.joined(separator: "、"))暂无记录")
            }
            summary = parts.joined(separator: " · ")
                + "。只按星期几分，法定节假日与调休不识别；"
                + "各星期天数不同，条数不直接比多少，看有记天数占该星期天数。"
                + footer + note
        }

        return WeekdayCalendar(
            days: days, totalCount: inWindow.count,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            summaryLine: summary)
    }

    /// 周一 0 至周日 6；weekday 组件显式判定
    /// （周日为 1、周一为 2），不依赖 locale 的周首定义。
    private static func dayIndex(of date: Date, calendar: Calendar) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return (weekday + 5) % 7
    }

    /// 窗口内周一至周日各有多少天（各星期天数不同）。
    private static func daysInWindow(start: Date, today: Date,
                                     calendar: Calendar) -> [Int] {
        var counts = Array(repeating: 0, count: 7)
        var day = start
        while day < today {
            counts[dayIndex(of: day, calendar: calendar)] += 1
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
