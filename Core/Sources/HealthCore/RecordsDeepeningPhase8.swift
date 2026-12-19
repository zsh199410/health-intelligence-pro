import Foundation

/// Build 113 线B：记录页八期纯逻辑。
/// 症状月历 / 日志月历。
/// 口径：6 个完整自然月 + 本月至今（单列、不与整月比）；
/// 只数用户自己记下的日志；没记不等于没有症状，
/// 症状部分只描述记录天数，不表示严重程度、不作诊断；
/// 日志月历只看记录习惯，久没记录不代表相关问题消失；
/// 未来时间戳不进统计并明示。
public enum RecordsDeepeningPhase8 {

    public struct MonthRow: Equatable, Sendable {
        public let monthStart: Date
        public let label: String
        public let isCurrentMonth: Bool
        public let entryCount: Int
        /// 有记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 上半月（1–15 日）有记录的天数。
        public let firstHalfDays: Int
        /// 下半月（16 日至月末）有记录的天数。
        public let secondHalfDays: Int
        public let lineText: String
    }

    public struct MonthlyCalendar: Equatable, Sendable {
        /// 6 个完整自然月 + 本月至今（旧到新）。
        public let months: [MonthRow]
        public let futureExcluded: Int
        /// 7 个月窗口之外的有效记录条数。
        public let outsideWindow: Int
        public let summaryLine: String
    }

    /// 症状月历：只数类别为「症状」的日志。
    public static func symptomMonthlyCalendar(entries: [JournalEntry], now: Date,
                                              calendar: Calendar = .current) -> MonthlyCalendar {
        monthly(entries: entries.filter { $0.category == .symptom }, now: now,
                calendar: calendar, noun: "症状记录",
                emptyMonth: "没有症状记录",
                footer: "本月还没过完，不能与整月直接比；没记不等于没有症状，这里只数记录、不表示严重程度，症状持续或加重请及时就医")
    }

    /// 日志月历：全部类别日志。
    public static func journalMonthlyCalendar(entries: [JournalEntry], now: Date,
                                              calendar: Calendar = .current) -> MonthlyCalendar {
        monthly(entries: entries, now: now, calendar: calendar, noun: "日志",
                emptyMonth: "没有日志",
                footer: "本月还没过完，不能与整月直接比；月历只看记录习惯，久没记录不代表相关问题消失")
    }

    private static func monthly(entries: [JournalEntry], now: Date, calendar: Calendar,
                                noun: String, emptyMonth: String,
                                footer: String) -> MonthlyCalendar {
        let valid = entries.filter { $0.timestamp <= now }
        let futureExcluded = entries.count - valid.count
        let currentStart = calendar.dateInterval(of: .month, for: now)?.start
            ?? calendar.startOfDay(for: now)
        let starts: [Date] = (0...6).compactMap {
            calendar.date(byAdding: .month, value: $0 - 6, to: currentStart)
        }
        let windowStart = starts.first ?? currentStart
        let outsideWindow = valid.filter { $0.timestamp < windowStart }.count

        let months: [MonthRow] = starts.enumerated().map { index, start in
            let end = calendar.date(byAdding: .month, value: 1, to: start) ?? start
            let isCurrent = index == starts.count - 1
            let inMonth = valid.filter { $0.timestamp >= start && $0.timestamp < end }
            let days = Set(inMonth.map { calendar.startOfDay(for: $0.timestamp) })
            let firstHalf = days.filter { calendar.component(.day, from: $0) <= 15 }.count
            let secondHalf = days.count - firstHalf
            let year = calendar.component(.year, from: start)
            let month = calendar.component(.month, from: start)
            let base = "\(year)年\(month)月"
            let label = isCurrent ? "本月至今（\(base)）" : base
            let line = inMonth.isEmpty
                ? "\(label)：\(emptyMonth)"
                : "\(label)：\(inMonth.count) 条、记了 \(days.count) 天（上半月 \(firstHalf) 天、下半月 \(secondHalf) 天）"
            return MonthRow(monthStart: start, label: label, isCurrentMonth: isCurrent,
                            entryCount: inMonth.count, recordedDays: days.count,
                            firstHalfDays: firstHalf, secondHalfDays: secondHalf,
                            lineText: line)
        }

        // 最近 3 个完整月 vs 此前 3 个完整月：记录天数占该段总天数比例，
        // 两边记录天数各满 5 天才比。
        let complete = Array(months.dropLast())
        let recent = Array(complete.suffix(3))
        let prior = Array(complete.prefix(3))
        let recentDays = recent.reduce(0) { $0 + $1.recordedDays }
        let priorDays = prior.reduce(0) { $0 + $1.recordedDays }
        func totalDays(_ rows: [MonthRow]) -> Int {
            rows.reduce(0) { sum, row in
                sum + (calendar.range(of: .day, in: .month, for: row.monthStart)?.count ?? 30)
            }
        }
        var summary = "\(noun)按月看："
        if recentDays >= 5 && priorDays >= 5 {
            let recentShare = Double(recentDays) / Double(totalDays(recent)) * 100
            let priorShare = Double(priorDays) / Double(totalDays(prior)) * 100
            let diffPoints = recentShare - priorShare
            if abs(diffPoints) < 5 {
                summary += "最近 3 个完整月与此前 3 个月比，记录天数占比基本接近。"
            } else {
                let direction = diffPoints > 0 ? "高" : "低"
                summary += "最近 3 个完整月与此前 3 个月比，记录天数占比\(direction)约 \(Int(abs(diffPoints).rounded())) 个百分点。"
            }
        } else {
            summary += "完整月里记录天数还少，先不比较。"
        }
        summary += footer
        if outsideWindow > 0 {
            summary += "；\(outsideWindow) 条更早的记录不在这 7 个月内"
        }
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        return MonthlyCalendar(months: months, futureExcluded: futureExcluded,
                               outsideWindow: outsideWindow, summaryLine: summary)
    }
}
