import Foundation

/// Build 143 线B：记录页十四期纯逻辑。
/// 症状月份 / 日志月份。
/// 口径：近 365 个完整日（今天不进窗口），按记录日期的
/// 月份分一月至十二月十二组逐月列，不同年份的同月合并
/// （窗口跨年，十二月由去年末与今年初两段拼成）。与十三期
/// 星期几的区别：不再按星期几分，而是逐月列；各月在窗口
/// 内的天数不同，条数与占全部比例不直接比多少，逐月同时
/// 给出该月窗口天数与有记天数。日志时间戳是用户记下的
/// 记录时刻，真实时刻零点按所在日期归月，不一定是症状
/// 开始的时刻；月份只描述记录分布与记录习惯。没记不等于
/// 没有症状，症状部分只数记录、不表示严重程度、不作诊断；
/// 日志部分只看记录习惯，久没记录不代表相关问题消失。
/// 无记录明说，不填零占比；缺月逐月点名，窗口外/今天/未来单列。
public enum RecordsDeepeningPhase14 {

    public struct Month: Equatable, Sendable, Identifiable {
        public let label: String
        /// 窗口内该月日历天数（各月天数不同）。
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
                + " · 该月窗口内 \(daysInWindow) 天里有记 \(recordedDays) 天"
        }
    }

    public struct MonthCalendar: Equatable, Sendable {
        /// 一月至十二月固定序。
        public let months: [Month]
        public let totalCount: Int
        public let outsideWindowCount: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    private static let labels = ["一月", "二月", "三月", "四月",
                                 "五月", "六月", "七月", "八月",
                                 "九月", "十月", "十一月", "十二月"]

    /// 症状月份：只数类别为「症状」的日志。
    public static func symptomMonthCalendar(
        entries: [JournalEntry], now: Date,
        calendar: Calendar = .current) -> MonthCalendar {
        month(
            entries: entries.filter { $0.category == .symptom }, now: now,
            calendar: calendar, noun: "症状记录",
            emptyText: "近 365 个完整日没有症状记录，症状月份无从统计。"
                + "没记不等于没有症状，只是没记下来。",
            footer: "日志时间是记下的时刻，不一定是症状开始的时刻；"
                + "月份只看记录分布，不表示严重程度、不作诊断，"
                + "某月没记不代表那个月没有症状。"
                + "症状持续或加重请及时就医，不要等月份。")
    }

    /// 日志月份：全部类别日志。
    public static func journalMonthCalendar(
        entries: [JournalEntry], now: Date,
        calendar: Calendar = .current) -> MonthCalendar {
        month(
            entries: entries, now: now, calendar: calendar, noun: "日志",
            emptyText: "近 365 个完整日没有日志，日志月份无从统计。"
                + "久没记录不代表相关问题消失，只是没记下来。",
            footer: "月份只看记录习惯，不证明身体变化；"
                + "某月没记只说明没在那个月记，"
                + "久没记录不代表相关问题消失。")
    }

    private static func month(
        entries: [JournalEntry], now: Date, calendar: Calendar,
        noun: String, emptyText: String,
        footer: String) -> MonthCalendar {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -365, to: today) ?? today
        let inWindow = entries.filter { $0.timestamp >= start && $0.timestamp < today }
        let outsideWindowCount = entries.filter { $0.timestamp < start }.count
        let todayExcluded = entries.filter {
            $0.timestamp >= today && $0.timestamp <= now
        }.count
        let futureExcluded = entries.filter { $0.timestamp > now }.count

        var grouped: [[JournalEntry]] = Array(repeating: [], count: 12)
        for entry in inWindow {
            grouped[monthIndex(of: entry.timestamp, calendar: calendar)].append(entry)
        }
        let windowDays = daysInWindow(start: start, today: today, calendar: calendar)
        let months = grouped.enumerated().map { index, monthEntries in
            Month(
                label: labels[index],
                daysInWindow: windowDays[index],
                count: monthEntries.count,
                recordedDays: Set(monthEntries.map {
                    calendar.startOfDay(for: $0.timestamp)
                }).count,
                sharePercent: sharePercent(count: monthEntries.count,
                                           total: inWindow.count))
        }

        var note = ""
        if outsideWindowCount > 0 {
            note += "另有 \(outsideWindowCount) 条在近 365 个完整日窗口之外，未计入月份。"
        }
        if todayExcluded > 0 {
            note += "今天的 \(todayExcluded) 条还没过完完整日，未计入月份。"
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
            var parts = ["近 365 个完整日共 \(inWindow.count) 条\(noun)"
                + "（窗口内一月至十二月各 \(windowText) 天）"]
            let missing = labels.enumerated().compactMap { index, label in
                months[index].count == 0 ? label : nil
            }
            if !missing.isEmpty {
                parts.append("\(missing.joined(separator: "、"))暂无记录")
            }
            if let spread = spreadLine(months: months, total: inWindow.count) {
                parts.append(spread)
            }
            summary = parts.joined(separator: " · ")
                + "。不同年份的同月合并；"
                + "各月天数不同，条数和占比不直接比多少，看有记天数占该月窗口天数。"
                + footer + note
        }

        return MonthCalendar(
            months: months, totalCount: inWindow.count,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            summaryLine: summary)
    }

    /// 一月 0 至十二月 11；不同年份的同月合并。
    private static func monthIndex(of date: Date, calendar: Calendar) -> Int {
        calendar.component(.month, from: date) - 1
    }

    /// 窗口内一月至十二月各有多少天（各月天数不同）。
    private static func daysInWindow(start: Date, today: Date,
                                     calendar: Calendar) -> [Int] {
        var counts = Array(repeating: 0, count: 12)
        var day = start
        while day < today {
            counts[monthIndex(of: day, calendar: calendar)] += 1
            guard let next = calendar.date(byAdding: .day, value: 1, to: day)
            else { break }
            day = next
        }
        return counts
    }

    /// 有记录月份之间占比最高与最低的相差描述。并列取序先把
    /// 占比四舍五入到千分位再比（避免浮点误差把并列拆开），
    /// 相差用未四舍五入的最高、最低占比相减，渲染一位小数
    /// 个百分点，只描述不判哪个月更好。有记录月份不足两个
    /// 时为 nil，不硬凑比较。
    private static func spreadLine(months: [Month], total: Int) -> String? {
        let recorded = months.filter { $0.count > 0 }
        guard recorded.count >= 2, total > 0 else { return nil }
        let fractions = recorded.map {
            (label: $0.label, fraction: Double($0.count) / Double(total))
        }
        let rounded = fractions.map {
            (label: $0.label, fraction: $0.fraction,
             key: ($0.fraction * 1000).rounded() / 1000)
        }
        guard let highestKey = rounded.map(\.key).max(),
              let lowestKey = rounded.map(\.key).min(),
              let highestRaw = fractions.map(\.fraction).max(),
              let lowestRaw = fractions.map(\.fraction).min()
        else { return nil }
        let diff = String(format: "%.1f", (highestRaw - lowestRaw) * 100)
        if highestKey == lowestKey {
            return "各有记录月份占全部比例相同，相差 \(diff) 个百分点，只描述记录分布"
        }
        let highest = rounded.filter { $0.key == highestKey }
            .map(\.label).joined(separator: "、")
        let lowest = rounded.filter { $0.key == lowestKey }
            .map(\.label).joined(separator: "、")
        return "占全部比例最高的是\(highest)，最低的是\(lowest)，"
            + "相差 \(diff) 个百分点，只描述记录分布"
    }

    private static func sharePercent(count: Int, total: Int) -> Int? {
        guard total > 0 else { return nil }
        return Int((Double(count) / Double(total) * 100).rounded())
    }
}
