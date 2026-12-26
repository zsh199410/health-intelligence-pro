import Foundation

/// Build 108 线B：记录页七期纯逻辑。
/// 症状周历 / 日志周历。
/// 口径：只数用户自己记下的日志；没记不等于没有症状，
/// 症状部分只描述记录天数，不表示严重程度、不作诊断；
/// 日志周历只看记录习惯，久没记录不代表相关问题消失；
/// 本周未过完不与整周直接比；未来时间戳不进统计并明示。
public enum RecordsDeepeningPhase7 {

    public struct WeekRow: Equatable, Sendable {
        public let weekStart: Date
        public let label: String
        public let isCurrentWeek: Bool
        public let entryCount: Int
        /// 有记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        public let lineText: String
    }

    public struct WeeklyCalendar: Equatable, Sendable {
        /// 8 个完整自然周 + 本周至今（旧到新）。
        public let weeks: [WeekRow]
        public let futureExcluded: Int
        /// 9 周窗口之外的有效记录条数。
        public let outsideWindow: Int
        public let summaryLine: String
    }

    /// 症状周历：只数类别为「症状」的日志。
    public static func symptomWeeklyCalendar(entries: [JournalEntry], now: Date,
                                             calendar: Calendar = .current) -> WeeklyCalendar {
        weekly(entries: entries.filter { $0.category == .symptom }, now: now,
               calendar: calendar, noun: "症状记录",
               emptyWeek: "没有症状记录",
               footer: "本周未过完，不能与整周直接比；没记不等于没有症状，这里只数记录、不表示严重程度，症状持续或加重请及时就医")
    }

    /// 日志周历：全部类别日志。
    public static func journalWeeklyCalendar(entries: [JournalEntry], now: Date,
                                             calendar: Calendar = .current) -> WeeklyCalendar {
        weekly(entries: entries, now: now, calendar: calendar, noun: "日志",
               emptyWeek: "没有日志",
               footer: "本周未过完，不能与整周直接比；周历只看记录习惯，久没记录不代表相关问题消失")
    }

    private static func weekly(entries: [JournalEntry], now: Date, calendar: Calendar,
                               noun: String, emptyWeek: String,
                               footer: String) -> WeeklyCalendar {
        let valid = entries.filter { $0.timestamp <= now }
        let futureExcluded = entries.count - valid.count
        let today = calendar.startOfDay(for: now)
        // 周一起始：weekday 周日=1…周六=7，距周一偏移 (weekday+5)%7。
        let weekday = calendar.component(.weekday, from: today)
        let offset = (weekday + 5) % 7
        let thisWeekStart = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
        let windowStart = calendar.date(byAdding: .day, value: -56, to: thisWeekStart) ?? thisWeekStart
        let outsideWindow = valid.filter { $0.timestamp < windowStart }.count

        let weeks: [WeekRow] = (0...8).reversed().map { weeksAgo in
            let start = calendar.date(byAdding: .day, value: -7 * weeksAgo,
                                      to: thisWeekStart) ?? thisWeekStart
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let isCurrent = weeksAgo == 0
            let inWeek = valid.filter { $0.timestamp >= start && $0.timestamp < end }
            let days = Set(inWeek.map { calendar.startOfDay(for: $0.timestamp) }).count
            let month = calendar.component(.month, from: start)
            let day = calendar.component(.day, from: start)
            let label = isCurrent ? "本周（\(month)月\(day)日起）" : "\(month)月\(day)日那周"
            let line = inWeek.isEmpty
                ? "\(label)：\(emptyWeek)"
                : "\(label)：\(inWeek.count) 条、记了 \(days) 天"
            return WeekRow(weekStart: start, label: label, isCurrentWeek: isCurrent,
                           entryCount: inWeek.count, recordedDays: days, lineText: line)
        }

        // 最近 4 个完整周 vs 此前 4 个完整周：记录天数占 28 天比例，
        // 两边记录天数各满 3 天才比（与六期季节对照同门槛）。
        let complete = Array(weeks.dropLast())
        let recentDays = complete.suffix(4).reduce(0) { $0 + $1.recordedDays }
        let priorDays = complete.prefix(4).reduce(0) { $0 + $1.recordedDays }
        var summary = "\(noun)按周看："
        if recentDays >= 3 && priorDays >= 3 {
            let diffPoints = Double(recentDays - priorDays) / 28.0 * 100
            if abs(diffPoints) < 5 {
                summary += "最近 4 个完整周与此前 4 周比，记录天数占比基本接近。"
            } else {
                let direction = diffPoints > 0 ? "高" : "低"
                summary += "最近 4 个完整周与此前 4 周比，记录天数占比\(direction)约 \(Int(abs(diffPoints).rounded())) 个百分点。"
            }
        } else {
            summary += "完整周里记录天数还少，先不比较。"
        }
        summary += footer
        if outsideWindow > 0 {
            summary += "；\(outsideWindow) 条更早的记录不在这 9 周内"
        }
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        return WeeklyCalendar(weeks: weeks, futureExcluded: futureExcluded,
                              outsideWindow: outsideWindow, summaryLine: summary)
    }
}
