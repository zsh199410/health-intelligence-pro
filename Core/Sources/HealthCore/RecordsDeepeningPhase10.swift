import Foundation

/// Build 123 线B：记录页十期纯逻辑。
/// 症状年度 / 日志年度。
/// 口径：上一个完整自然年 + 本年至今（单列、不与整年比），
/// 逐年拆年内第 1–4 季度记录天数；
/// 只数用户自己记下的日志；没记不等于没有症状，
/// 症状部分只描述记录天数，不表示严重程度、不作诊断；
/// 日志年度只看记录习惯，久没记录不代表相关问题消失；
/// 未来时间戳不进统计并明示，两年窗口外单列。
public enum RecordsDeepeningPhase10 {

    public struct YearRow: Equatable, Sendable {
        public let yearStart: Date
        public let label: String
        public let isCurrentYear: Bool
        public let entryCount: Int
        /// 有记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 年内第 1–4 季度有记录的天数。
        public let quarterRecordedDays: [Int]
        public let lineText: String
    }

    public struct AnnualCalendar: Equatable, Sendable {
        /// 上一个完整自然年 + 本年至今（旧到新）。
        public let years: [YearRow]
        public let futureExcluded: Int
        /// 两年窗口之外的有效记录条数。
        public let outsideWindow: Int
        public let summaryLine: String
    }

    /// 症状年度：只数类别为「症状」的日志。
    public static func symptomAnnualCalendar(entries: [JournalEntry], now: Date,
                                             calendar: Calendar = .current) -> AnnualCalendar {
        annual(entries: entries.filter { $0.category == .symptom }, now: now,
               calendar: calendar, noun: "症状记录",
               emptyYear: "没有症状记录",
               footer: "本年还没过完，不能与整年直接比；没记不等于没有症状，这里只数记录、不表示严重程度，症状持续或加重请及时就医")
    }

    /// 日志年度：全部类别日志。
    public static func journalAnnualCalendar(entries: [JournalEntry], now: Date,
                                             calendar: Calendar = .current) -> AnnualCalendar {
        annual(entries: entries, now: now, calendar: calendar, noun: "日志",
               emptyYear: "没有日志",
               footer: "本年还没过完，不能与整年直接比；年度只看记录习惯，久没记录不代表相关问题消失")
    }

    private static func annual(entries: [JournalEntry], now: Date, calendar: Calendar,
                               noun: String, emptyYear: String,
                               footer: String) -> AnnualCalendar {
        let valid = entries.filter { $0.timestamp <= now }
        let futureExcluded = entries.count - valid.count
        let currentStart = calendar.dateInterval(of: .year, for: now)?.start
            ?? calendar.startOfDay(for: now)
        let starts: [Date] = [-1, 0].compactMap {
            calendar.date(byAdding: .year, value: $0, to: currentStart)
        }
        let windowStart = starts.first ?? currentStart
        let outsideWindow = valid.filter { $0.timestamp < windowStart }.count

        let years: [YearRow] = starts.enumerated().map { index, start in
            let end = calendar.date(byAdding: .year, value: 1, to: start) ?? start
            let isCurrent = index == starts.count - 1
            let inYear = valid.filter { $0.timestamp >= start && $0.timestamp < end }
            let days = Set(inYear.map { calendar.startOfDay(for: $0.timestamp) })
            var quarterDays = [0, 0, 0, 0]
            for day in days {
                let month = calendar.component(.month, from: day)
                quarterDays[(month - 1) / 3] += 1
            }
            let year = calendar.component(.year, from: start)
            let label = isCurrent ? "本年至今（\(year)年）" : "\(year)年"
            let line = inYear.isEmpty
                ? "\(label)：\(emptyYear)"
                : "\(label)：\(inYear.count) 条、记了 \(days.count) 天（年内四季 \(quarterDays.map(String.init).joined(separator: "/")) 天）"
            return YearRow(yearStart: start, label: label, isCurrentYear: isCurrent,
                           entryCount: inYear.count, recordedDays: days.count,
                           quarterRecordedDays: quarterDays, lineText: line)
        }

        var summary = "\(noun)按年度看："
        if years.allSatisfy({ $0.entryCount == 0 }) {
            summary += "上一年和本年至今都暂无记录，先不比较。"
        } else if let previous = years.first, let current = years.last {
            summary += "上一年 \(previous.entryCount) 条、记了 \(previous.recordedDays) 天；"
                + "本年至今 \(current.entryCount) 条、记了 \(current.recordedDays) 天。"
        }
        summary += footer
        if outsideWindow > 0 {
            summary += "；\(outsideWindow) 条更早的记录不在这两年内"
        }
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        return AnnualCalendar(years: years, futureExcluded: futureExcluded,
                              outsideWindow: outsideWindow, summaryLine: summary)
    }
}
