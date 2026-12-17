import Foundation

/// Build 83 线B：记录页二期纯逻辑。
/// 症状频次月历 / 日志连续天数。
/// 口径：只数用户自己记下的日志；没记不等于没发生、更不等于没有症状；
/// 频次与连续天数只描述记录行为，不作诊断、不打健康分；
/// 未来时间戳的日志不进统计并明示。
public enum RecordsDeepeningPhase2 {

    // MARK: - 症状频次月历

    public struct SymptomDay: Equatable, Sendable {
        /// 当月第几天（1 起）。
        public let day: Int
        /// 当天记下的症状日志条数（未来日期恒为 0）。
        public let count: Int
        /// 是否为本月尚未到来的日期。
        public let isFuture: Bool
    }

    public struct SymptomMonthCalendar: Equatable, Sendable {
        /// 本月每一天（1 日到月末，含未来日期占位）。
        public let days: [SymptomDay]
        /// 月历网格（周一为第一列）首行需要的空白格数。
        public let leadingBlankCount: Int
        /// 本月截至今天症状日志总条数。
        public let totalCount: Int
        /// 本月有症状记录的天数。
        public let recordedDays: Int
        /// 本月已过去的天数（含今天）。
        public let elapsedDays: Int
        /// 单日最高条数；无记录为 0。
        public let maxDayCount: Int
        /// 条数最高的那天（并列取最早）；无记录为 nil。
        public let busiestDay: Int?
        /// 上月整月症状日志条数，仅作对照。
        public let previousMonthCount: Int
        /// 未来时间戳被排除的症状日志条数。
        public let futureExcluded: Int
        public let detailLine: String
    }

    /// 本月症状日志按日频次。只数类别为「症状」的日志，
    /// 用药与健康笔记不进月历；上月整月条数只作对照、不与本月至今直接比多少。
    public static func symptomMonthCalendar(entries: [JournalEntry], now: Date,
                                            calendar: Calendar = .current) -> SymptomMonthCalendar {
        let symptoms = entries.filter { $0.category == .symptom }
        let valid = symptoms.filter { $0.timestamp <= now }
        let futureExcluded = symptoms.count - valid.count
        let current = valid.filter {
            calendar.isDate($0.timestamp, equalTo: now, toGranularity: .month)
        }
        let previousMonthDate = calendar.date(byAdding: .month, value: -1, to: now) ?? now
        let previousCount = valid.filter {
            calendar.isDate($0.timestamp, equalTo: previousMonthDate, toGranularity: .month)
        }.count

        let daysInMonth = calendar.range(of: .day, in: .month, for: now)?.count
            ?? calendar.component(.day, from: now)
        let elapsedDays = calendar.component(.day, from: now)
        var countsByDay: [Int: Int] = [:]
        for entry in current {
            countsByDay[calendar.component(.day, from: entry.timestamp), default: 0] += 1
        }
        let days = (1...daysInMonth).map { day in
            SymptomDay(day: day,
                       count: day <= elapsedDays ? (countsByDay[day] ?? 0) : 0,
                       isFuture: day > elapsedDays)
        }
        let recordedDays = countsByDay.count
        let maxDayCount = countsByDay.values.max() ?? 0
        let busiestDay = maxDayCount > 0
            ? countsByDay.filter { $0.value == maxDayCount }.keys.min()
            : nil

        // 周一为第一列：weekday 1=周日…7=周六，换算成周一=0。
        var leadingBlankCount = 0
        if let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) {
            leadingBlankCount = (calendar.component(.weekday, from: monthStart) + 5) % 7
        }

        let detail: String
        if current.isEmpty {
            detail = "本月还没有记下症状日志；没记不等于没发生、更不等于没有症状"
        } else {
            var text = "本月记下症状 \(current.count) 条，分布在 \(recordedDays)/\(elapsedDays) 天"
            if let busiestDay, maxDayCount > 1 {
                text += "，\(busiestDay) 日最多（\(maxDayCount) 条）"
            }
            text += "；上月整月 \(previousCount) 条（本月还没过完，别直接比多少）"
            text += "。频次只数记录，不作诊断；症状持续或加重建议就医咨询"
            detail = text
        }
        return SymptomMonthCalendar(days: days,
                                    leadingBlankCount: leadingBlankCount,
                                    totalCount: current.count,
                                    recordedDays: recordedDays,
                                    elapsedDays: elapsedDays,
                                    maxDayCount: maxDayCount,
                                    busiestDay: busiestDay,
                                    previousMonthCount: previousCount,
                                    futureExcluded: futureExcluded,
                                    detailLine: detail)
    }

    // MARK: - 日志连续天数

    public struct JournalStreak: Equatable, Sendable {
        /// 当前连续记录天数：今天已记则截至今天；
        /// 今天还没记但昨天记了，连续仍算存续（见 recordedToday）。
        public let currentStreak: Int
        /// 今天是否已有日志。
        public let recordedToday: Bool
        /// 历史最长连续记录天数（跨月照常衔接）。
        public let longestStreak: Int
        /// 累计有记录的天数（同日多条只算一天）。
        public let totalRecordedDays: Int
        /// 距上次记录的天数：今天记了为 0，从未记录为 nil。
        public let daysSinceLastRecord: Int?
        /// 未来时间戳被排除的日志条数。
        public let futureExcluded: Int
        public let detailLine: String
    }

    /// 全部类别日志的连续记录天数。只描述记录习惯，
    /// 断了不代表身体出了问题，漏记一天也没关系。
    public static func journalStreak(entries: [JournalEntry], now: Date,
                                     calendar: Calendar = .current) -> JournalStreak {
        let valid = entries.filter { $0.timestamp <= now }
        let futureExcluded = entries.count - valid.count
        let recordedDaySet = Set(valid.map { calendar.startOfDay(for: $0.timestamp) })
        let today = calendar.startOfDay(for: now)
        let recordedToday = recordedDaySet.contains(today)

        guard let lastDay = recordedDaySet.max() else {
            return JournalStreak(currentStreak: 0,
                                 recordedToday: false,
                                 longestStreak: 0,
                                 totalRecordedDays: 0,
                                 daysSinceLastRecord: nil,
                                 futureExcluded: futureExcluded,
                                 detailLine: "还没有日志，记下第一条后这里会数连续天数；没记录不等于没发生")
        }

        let daysSince = calendar.dateComponents([.day], from: lastDay, to: today).day ?? 0

        // 当前连续：从今天（或昨天，若今天还没记）往回数。
        var currentStreak = 0
        if daysSince <= 1 {
            var cursor = lastDay
            while recordedDaySet.contains(cursor) {
                currentStreak += 1
                guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = previous
            }
        }

        // 历史最长连续：按日升序扫一遍，相邻自然日才衔接。
        var longestStreak = 0
        var run = 0
        var previousDay: Date?
        for day in recordedDaySet.sorted() {
            if let previousDay,
               calendar.dateComponents([.day], from: previousDay, to: day).day == 1 {
                run += 1
            } else {
                run = 1
            }
            longestStreak = max(longestStreak, run)
            previousDay = day
        }

        let detail: String
        if recordedToday {
            detail = "已连续记录 \(currentStreak) 天（累计 \(recordedDaySet.count) 天有记录，历史最长 \(longestStreak) 天）；连续只数记录习惯，不代表健康状态"
        } else if daysSince == 1 {
            detail = "连续记录 \(currentStreak) 天，今天还没记，记一条就接上；漏记一天也没关系"
        } else {
            detail = "上次记录是 \(daysSince) 天前，当前连续已中断（累计 \(recordedDaySet.count) 天有记录，历史最长 \(longestStreak) 天）；断了不代表身体出了问题，想起来再记就行"
        }
        return JournalStreak(currentStreak: currentStreak,
                             recordedToday: recordedToday,
                             longestStreak: longestStreak,
                             totalRecordedDays: recordedDaySet.count,
                             daysSinceLastRecord: daysSince,
                             futureExcluded: futureExcluded,
                             detailLine: detail)
    }
}
