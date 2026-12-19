import Foundation

/// Build 118 线B：记录页九期纯逻辑。
/// 症状季度 / 日志季度。
/// 口径：3 个完整自然季度 + 本季度至今（单列、不与整季比），
/// 逐季拆季内首月/次月/末月记录天数；
/// 只数用户自己记下的日志；没记不等于没有症状，
/// 症状部分只描述记录天数，不表示严重程度、不作诊断；
/// 日志季度只看记录习惯，久没记录不代表相关问题消失；
/// 未来时间戳不进统计并明示。
public enum RecordsDeepeningPhase9 {

    public struct QuarterRow: Equatable, Sendable {
        public let quarterStart: Date
        public let label: String
        public let isCurrentQuarter: Bool
        public let entryCount: Int
        /// 有记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 季内首月/次月/末月有记录的天数。
        public let monthRecordedDays: [Int]
        public let lineText: String
    }

    public struct QuarterlyCalendar: Equatable, Sendable {
        /// 3 个完整自然季度 + 本季度至今（旧到新）。
        public let quarters: [QuarterRow]
        public let futureExcluded: Int
        /// 4 个季度窗口之外的有效记录条数。
        public let outsideWindow: Int
        public let summaryLine: String
    }

    /// 症状季度：只数类别为「症状」的日志。
    public static func symptomQuarterlyCalendar(entries: [JournalEntry], now: Date,
                                                calendar: Calendar = .current) -> QuarterlyCalendar {
        quarterly(entries: entries.filter { $0.category == .symptom }, now: now,
                  calendar: calendar, noun: "症状记录",
                  emptyQuarter: "没有症状记录",
                  footer: "本季度还没过完，不能与整季直接比；没记不等于没有症状，这里只数记录、不表示严重程度，症状持续或加重请及时就医")
    }

    /// 日志季度：全部类别日志。
    public static func journalQuarterlyCalendar(entries: [JournalEntry], now: Date,
                                                calendar: Calendar = .current) -> QuarterlyCalendar {
        quarterly(entries: entries, now: now, calendar: calendar, noun: "日志",
                  emptyQuarter: "没有日志",
                  footer: "本季度还没过完，不能与整季直接比；季度只看记录习惯，久没记录不代表相关问题消失")
    }

    private static func quarterly(entries: [JournalEntry], now: Date, calendar: Calendar,
                                  noun: String, emptyQuarter: String,
                                  footer: String) -> QuarterlyCalendar {
        let valid = entries.filter { $0.timestamp <= now }
        let futureExcluded = entries.count - valid.count
        let parts = calendar.dateComponents([.year, .month], from: now)
        let quarterFirstMonth = ((parts.month ?? 1) - 1) / 3 * 3 + 1
        let currentStart = calendar.date(
            from: DateComponents(year: parts.year, month: quarterFirstMonth, day: 1))
            ?? calendar.startOfDay(for: now)
        let starts: [Date] = (0...3).compactMap {
            calendar.date(byAdding: .month, value: ($0 - 3) * 3, to: currentStart)
        }
        let windowStart = starts.first ?? currentStart
        let outsideWindow = valid.filter { $0.timestamp < windowStart }.count

        let quarters: [QuarterRow] = starts.enumerated().map { index, start in
            let end = calendar.date(byAdding: .month, value: 3, to: start) ?? start
            let isCurrent = index == starts.count - 1
            let inQuarter = valid.filter { $0.timestamp >= start && $0.timestamp < end }
            let days = Set(inQuarter.map { calendar.startOfDay(for: $0.timestamp) })
            var monthDays = [0, 0, 0]
            for day in days {
                let offset = calendar.dateComponents([.month], from: start, to: day).month ?? 0
                if (0..<3).contains(offset) { monthDays[offset] += 1 }
            }
            let startParts = calendar.dateComponents([.year, .month], from: start)
            let quarter = ((startParts.month ?? 1) - 1) / 3 + 1
            let base = "\(startParts.year ?? 0)年第\(quarter)季度"
            let label = isCurrent ? "本季度至今（\(base)）" : base
            let line = inQuarter.isEmpty
                ? "\(label)：\(emptyQuarter)"
                : "\(label)：\(inQuarter.count) 条、记了 \(days.count) 天（首月 \(monthDays[0]) 天、次月 \(monthDays[1]) 天、末月 \(monthDays[2]) 天）"
            return QuarterRow(quarterStart: start, label: label, isCurrentQuarter: isCurrent,
                              entryCount: inQuarter.count, recordedDays: days.count,
                              monthRecordedDays: monthDays, lineText: line)
        }

        // 最近一个完整季度 vs 上一个完整季度：记录天数占该季总天数比例，
        // 两边记录天数各满 10 天才比。
        let complete = Array(quarters.dropLast())
        let recent = complete.last
        let prior = complete.dropLast().last
        func totalDays(_ row: QuarterRow) -> Int {
            (0..<3).reduce(0) { sum, offset in
                guard let monthStart = calendar.date(byAdding: .month, value: offset,
                                                     to: row.quarterStart) else { return sum }
                return sum + (calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 30)
            }
        }
        var summary = "\(noun)按季度看："
        if let recent, let prior, recent.recordedDays >= 10, prior.recordedDays >= 10 {
            let recentShare = Double(recent.recordedDays) / Double(totalDays(recent)) * 100
            let priorShare = Double(prior.recordedDays) / Double(totalDays(prior)) * 100
            let diffPoints = recentShare - priorShare
            if abs(diffPoints) < 5 {
                summary += "最近一个完整季度与上一个完整季度比，记录天数占比基本接近。"
            } else {
                let direction = diffPoints > 0 ? "高" : "低"
                summary += "最近一个完整季度与上一个完整季度比，记录天数占比\(direction)约 \(Int(abs(diffPoints).rounded())) 个百分点。"
            }
        } else {
            summary += "完整季度里记录天数还少，先不比较。"
        }
        summary += footer
        if outsideWindow > 0 {
            summary += "；\(outsideWindow) 条更早的记录不在这 4 个季度内"
        }
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        return QuarterlyCalendar(quarters: quarters, futureExcluded: futureExcluded,
                                 outsideWindow: outsideWindow, summaryLine: summary)
    }
}
