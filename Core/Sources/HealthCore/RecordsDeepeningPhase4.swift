import Foundation

/// Build 93 线B：记录页四期纯逻辑。
/// 症状时段规律 / 日志字数周历。
/// 口径：只数用户自己记下的日志与记录时刻；没记不等于没发生、
/// 更不等于没有症状；记录时刻不等于症状发生或加重的时刻，
/// 时段分布只描述记录习惯，不作诊断、不判断严重程度；
/// 字数只描述记录量，不代表健康状态；未来时间戳不进统计并明示。
public enum RecordsDeepeningPhase4 {

    // MARK: - 症状时段规律

    public struct SymptomTimePattern: Equatable, Sendable {
        /// 近 90 天（含今天）症状记录总条数。
        public let totalCount: Int
        /// 近 90 天有症状记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 四时段记录条数：凌晨（0–6 时）/ 上午（6–12 时）/
        /// 下午（12–18 时）/ 晚上（18–24 时）。
        public let periodCounts: [Int]
        /// 记录最多的时段名；无记录为 nil，并列取较早时段。
        public let mainPeriodName: String?
        /// 主时段占全部记录的比例（0–1）；无记录为 nil。
        public let mainPeriodShare: Double?
        /// 主时段内记录时刻的中位数（距零点分钟数）；
        /// 主时段记录不足 3 条为 nil，先不给典型时刻。
        public let typicalMinutesInMainPeriod: Double?
        /// 工作日（周一至周五）症状记录条数。
        public let weekdayCount: Int
        /// 周末（周六、周日）症状记录条数。
        public let weekendCount: Int
        /// 距上次症状记录的天数：今天记了为 0，近 90 天无记录为 nil。
        public let daysSinceLastRecord: Int?
        /// 90 天窗口外被排除的症状记录条数。
        public let olderExcluded: Int
        /// 未来时间戳被排除的症状记录条数。
        public let futureExcluded: Int
        public let detailLine: String
    }

    private static let periodNames = ["凌晨", "上午", "下午", "晚上"]

    /// 近 90 天症状记录的时段分布、主时段典型时刻与工作日/周末构成。
    /// 只数类别为「症状」的日志，用药与健康笔记不进统计。
    public static func symptomTimePattern(entries: [JournalEntry], now: Date,
                                          calendar: Calendar = .current) -> SymptomTimePattern {
        let symptoms = entries.filter { $0.category == .symptom }
        let valid = symptoms.filter { $0.timestamp <= now }
        let futureExcluded = symptoms.count - valid.count
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -89, to: today) ?? today
        let inWindow = valid.filter { $0.timestamp >= windowStart }
        let olderExcluded = valid.count - inWindow.count

        var periodCounts = [0, 0, 0, 0]
        var minutesByPeriod: [[Double]] = [[], [], [], []]
        var weekdayCount = 0
        var weekendCount = 0
        for entry in inWindow {
            let hour = calendar.component(.hour, from: entry.timestamp)
            let minute = calendar.component(.minute, from: entry.timestamp)
            let period = min(max(hour / 6, 0), 3)
            periodCounts[period] += 1
            minutesByPeriod[period].append(Double(hour * 60 + minute))
            // weekday 1=周日、7=周六，其余为工作日。
            let weekday = calendar.component(.weekday, from: entry.timestamp)
            if weekday == 1 || weekday == 7 {
                weekendCount += 1
            } else {
                weekdayCount += 1
            }
        }
        let recordedDaySet = Set(inWindow.map { calendar.startOfDay(for: $0.timestamp) })
        let sortedDays = recordedDaySet.sorted()
        let daysSinceLast = sortedDays.last.map {
            calendar.dateComponents([.day], from: $0, to: today).day ?? 0
        }

        let maxPeriodCount = periodCounts.max() ?? 0
        let mainIndex = maxPeriodCount > 0 ? periodCounts.firstIndex(of: maxPeriodCount) : nil
        let mainPeriodName = mainIndex.map { periodNames[$0] }
        let mainPeriodShare = inWindow.isEmpty
            ? nil : Double(maxPeriodCount) / Double(inWindow.count)
        let typicalMinutes = mainIndex.flatMap { index -> Double? in
            minutesByPeriod[index].count >= 3
                ? percentile(minutesByPeriod[index], 0.5) : nil
        }

        let detail: String
        if inWindow.isEmpty {
            detail = "近 90 天还没有症状记录；没记不等于没有症状，这里只数记录时刻、不作诊断"
        } else {
            var text = "近 90 天记下症状 \(inWindow.count) 条，分布在 \(recordedDaySet.count) 天"
            if let mainPeriodName, let mainPeriodShare {
                let percent = Int((mainPeriodShare * 100).rounded())
                if inWindow.count >= 6, mainPeriodShare >= 0.5 {
                    text += "，多记在\(mainPeriodName)（占 \(percent)%）"
                } else if inWindow.count >= 6 {
                    text += "，记录时段较分散（最多的是\(mainPeriodName)，占 \(percent)%）"
                } else {
                    text += "，记录还少，先不判断时段规律"
                }
            }
            if let typicalMinutes {
                text += "，主时段典型记录时刻约 \(formatClock(typicalMinutes))"
            }
            text += "；工作日 \(weekdayCount) 条、周末 \(weekendCount) 条"
            if let daysSinceLast, daysSinceLast > 0 {
                text += "，上次记录是 \(daysSinceLast) 天前"
            }
            text += "。记录时刻不等于症状发生或加重的时刻，只描述记录习惯、不判断严重程度；持续或加重请及时就医咨询"
            detail = text
        }
        return SymptomTimePattern(totalCount: inWindow.count,
                                  recordedDays: recordedDaySet.count,
                                  periodCounts: periodCounts,
                                  mainPeriodName: mainPeriodName,
                                  mainPeriodShare: mainPeriodShare,
                                  typicalMinutesInMainPeriod: typicalMinutes,
                                  weekdayCount: weekdayCount,
                                  weekendCount: weekendCount,
                                  daysSinceLastRecord: daysSinceLast,
                                  olderExcluded: olderExcluded,
                                  futureExcluded: futureExcluded,
                                  detailLine: detail)
    }

    // MARK: - 日志字数周历

    public struct JournalWeek: Equatable, Sendable {
        /// 该周周一日期。
        public let weekStart: Date
        /// 是否为本周（尚未过完，不与整周直接比）。
        public let isCurrentWeek: Bool
        /// 该周全部日志条数（症状、用药、健康笔记都算）。
        public let entryCount: Int
        /// 该周有记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 该周日志总字数（标题加详情，不含空白字符）。
        public let totalCharacters: Int
        /// 该周每条日志字数的中位数；无日志为 nil、不填零。
        public let medianCharacters: Double?
    }

    public struct JournalLengthCalendar: Equatable, Sendable {
        /// 最近 8 个完整周（旧到新，周一为一周开始）。
        public let completeWeeks: [JournalWeek]
        /// 本周至今，单列不与整周比。
        public let currentWeek: JournalWeek
        /// 近 4 个完整周日志总字数。
        public let recentTotalCharacters: Int
        /// 再前 4 个完整周日志总字数。
        public let previousTotalCharacters: Int
        /// 近 4 周相对再前 4 周的总字数变化（百分比）；
        /// 两段各不足 3 条或前段总字数为 0 时为 nil（先不比较）。
        public let changePercent: Double?
        /// 未来时间戳被排除的日志条数（全部类别）。
        public let futureExcluded: Int
        public let detailLine: String
    }

    /// 全部日志字数按周周历。字数含标题与详情、不含空白字符，
    /// 只描述记录量，不代表健康状态；无日志周明说没有记录、不填零中位数。
    public static func journalLengthCalendar(entries: [JournalEntry], now: Date,
                                             calendar: Calendar = .current) -> JournalLengthCalendar {
        let valid = entries.filter { $0.timestamp <= now }
        let futureExcluded = entries.count - valid.count

        let today = calendar.startOfDay(for: now)
        // 周一为一周开始：weekday 1=周日…7=周六，换算成距周一的天数。
        let daysSinceMonday = (calendar.component(.weekday, from: today) + 5) % 7
        let currentWeekStart = calendar.date(byAdding: .day, value: -daysSinceMonday,
                                             to: today) ?? today

        func week(start: Date, isCurrent: Bool) -> JournalWeek {
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let inWeek = valid.filter { $0.timestamp >= start && $0.timestamp < end }
            let lengths = inWeek.map { Double(characterCount(of: $0)) }
            return JournalWeek(weekStart: start,
                               isCurrentWeek: isCurrent,
                               entryCount: inWeek.count,
                               recordedDays: Set(inWeek.map {
                                   calendar.startOfDay(for: $0.timestamp)
                               }).count,
                               totalCharacters: lengths.reduce(0) { $0 + Int($1) },
                               medianCharacters: percentile(lengths, 0.5))
        }

        let completeWeeks: [JournalWeek] = (1...8).reversed().map { weeksAgo in
            let start = calendar.date(byAdding: .day, value: -7 * weeksAgo,
                                      to: currentWeekStart) ?? currentWeekStart
            return week(start: start, isCurrent: false)
        }
        let currentWeek = week(start: currentWeekStart, isCurrent: true)

        let recentWeeks = Array(completeWeeks.suffix(4))
        let previousWeeks = Array(completeWeeks.prefix(4))
        let recentTotal = recentWeeks.reduce(0) { $0 + $1.totalCharacters }
        let previousTotal = previousWeeks.reduce(0) { $0 + $1.totalCharacters }
        let recentCount = recentWeeks.reduce(0) { $0 + $1.entryCount }
        let previousCount = previousWeeks.reduce(0) { $0 + $1.entryCount }
        var changePercent: Double?
        if recentCount >= 3, previousCount >= 3, previousTotal > 0 {
            changePercent = Double(recentTotal - previousTotal) / Double(previousTotal) * 100
        }

        let detail: String
        if valid.isEmpty {
            detail = "还没有日志；记下后这里会按周看记录量，字数只描述记录多少、不代表健康状态"
        } else if let changePercent {
            let direction = abs(changePercent) < 5 ? "基本接近"
                : (changePercent > 0 ? "变多" : "变少")
            detail = "近 4 个完整周日志共 \(recentTotal) 字，再前 4 周 \(previousTotal) 字，\(direction)"
                + (abs(changePercent) < 5 ? "" : "约 \(Int(abs(changePercent).rounded()))%")
                + "；本周至今 \(currentWeek.entryCount) 条共 \(currentWeek.totalCharacters) 字还没过完，不与整周比。字数只描述记录量，不代表健康状态"
        } else {
            detail = "完整周日志还少（近 4 周 \(recentCount) 条、再前 4 周 \(previousCount) 条，各满 3 条才比较）；本周至今 \(currentWeek.entryCount) 条。字数只描述记录量，不代表健康状态"
        }
        return JournalLengthCalendar(completeWeeks: completeWeeks,
                                     currentWeek: currentWeek,
                                     recentTotalCharacters: recentTotal,
                                     previousTotalCharacters: previousTotal,
                                     changePercent: changePercent,
                                     futureExcluded: futureExcluded,
                                     detailLine: detail)
    }

    // MARK: - 工具

    /// 标题加详情的字数，不含空白与换行。
    private static func characterCount(of entry: JournalEntry) -> Int {
        (entry.title + entry.detail).filter { !$0.isWhitespace }.count
    }

    /// 线性插值百分位数；空数组为 nil。
    private static func percentile(_ values: [Double], _ fraction: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        if sorted.count == 1 { return sorted[0] }
        let rank = fraction * Double(sorted.count - 1)
        let lower = Int(rank.rounded(.down))
        let upper = min(lower + 1, sorted.count - 1)
        let weight = rank - Double(lower)
        return sorted[lower] * (1 - weight) + sorted[upper] * weight
    }

    /// 距零点分钟数格式化为 HH:mm（四舍五入到分钟，封顶 23:59）。
    private static func formatClock(_ minutes: Double) -> String {
        let total = min(max(Int(minutes.rounded()), 0), 23 * 60 + 59)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
