import Foundation

/// Build 88 线B：记录页三期纯逻辑。
/// 用药记录规律 / 笔记字数趋势。
/// 口径：只数用户自己记下的日志；没记不等于没发生、更不等于没有用药；
/// 用药部分只描述记录的时间与间隔，不能判断是否按医嘱用药，
/// 不给用药建议；字数只描述写作长度，不代表健康状态；
/// 未来时间戳的日志不进统计并明示。
public enum RecordsDeepeningPhase3 {

    // MARK: - 用药记录规律

    public struct MedicationPattern: Equatable, Sendable {
        /// 近 90 天（含今天）用药记录总条数。
        public let totalCount: Int
        /// 近 90 天有记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 四时段记录条数：凌晨（0–6 时）/ 上午（6–12 时）/
        /// 下午（12–18 时）/ 晚上（18–24 时）。
        public let periodCounts: [Int]
        /// 记录最多的时段名；无记录为 nil，并列取较早时段。
        public let mainPeriodName: String?
        /// 主时段占全部记录的比例（0–1）；无记录为 nil。
        public let mainPeriodShare: Double?
        /// 相邻记录日间隔天数的中位数；记录日不足 2 天为 nil。
        public let medianGapDays: Double?
        /// 间隔规整程度文案；间隔不足 4 个时为 nil（先不判断）。
        public let regularityText: String?
        /// 距上次用药记录的天数：今天记了为 0，近 90 天无记录为 nil。
        public let daysSinceLastRecord: Int?
        /// 90 天窗口外被排除的用药记录条数。
        public let olderExcluded: Int
        /// 未来时间戳被排除的用药记录条数。
        public let futureExcluded: Int
        public let detailLine: String
    }

    private static let periodNames = ["凌晨", "上午", "下午", "晚上"]

    /// 近 90 天用药记录的时段分布与记录日间隔。
    /// 只数类别为「用药」的日志，症状与健康笔记不进统计；
    /// 同日多条在间隔里只算一个记录日。
    public static func medicationPattern(entries: [JournalEntry], now: Date,
                                         calendar: Calendar = .current) -> MedicationPattern {
        let medications = entries.filter { $0.category == .medication }
        let valid = medications.filter { $0.timestamp <= now }
        let futureExcluded = medications.count - valid.count
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -89, to: today) ?? today
        let inWindow = valid.filter { $0.timestamp >= windowStart }
        let olderExcluded = valid.count - inWindow.count

        var periodCounts = [0, 0, 0, 0]
        for entry in inWindow {
            let hour = calendar.component(.hour, from: entry.timestamp)
            periodCounts[min(max(hour / 6, 0), 3)] += 1
        }
        let recordedDaySet = Set(inWindow.map { calendar.startOfDay(for: $0.timestamp) })
        let sortedDays = recordedDaySet.sorted()
        let gaps: [Double] = zip(sortedDays, sortedDays.dropFirst()).map {
            Double(calendar.dateComponents([.day], from: $0, to: $1).day ?? 0)
        }
        let medianGap = percentile(gaps, 0.5)

        var regularityText: String?
        if gaps.count >= 4, let medianGap, medianGap >= 1,
           let p25 = percentile(gaps, 0.25), let p75 = percentile(gaps, 0.75) {
            let ratio = (p75 - p25) / medianGap
            if ratio <= 0.5 {
                regularityText = "间隔较规律"
            } else if ratio <= 1.0 {
                regularityText = "间隔有波动"
            } else {
                regularityText = "间隔较分散"
            }
        }

        let maxPeriodCount = periodCounts.max() ?? 0
        let mainIndex = maxPeriodCount > 0 ? periodCounts.firstIndex(of: maxPeriodCount) : nil
        let mainPeriodName = mainIndex.map { periodNames[$0] }
        let mainPeriodShare = inWindow.isEmpty
            ? nil : Double(maxPeriodCount) / Double(inWindow.count)
        let daysSinceLast = sortedDays.last.map {
            calendar.dateComponents([.day], from: $0, to: today).day ?? 0
        }

        let detail: String
        if inWindow.isEmpty {
            detail = "近 90 天还没有用药记录；没记不等于没有用药，这里只数记录、不能判断是否按医嘱用药"
        } else {
            var text = "近 90 天记下用药 \(inWindow.count) 条，分布在 \(recordedDaySet.count) 天"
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
            if let medianGap {
                text += "；记录日间隔中位数 \(formatDays(medianGap)) 天"
                if let regularityText {
                    text += "，\(regularityText)"
                }
            }
            if let daysSinceLast, daysSinceLast > 0 {
                text += "；上次记录是 \(daysSinceLast) 天前"
            }
            text += "。这里只描述记录习惯，不能判断是否按医嘱用药；用药有疑问请咨询医生或药师"
            detail = text
        }
        return MedicationPattern(totalCount: inWindow.count,
                                 recordedDays: recordedDaySet.count,
                                 periodCounts: periodCounts,
                                 mainPeriodName: mainPeriodName,
                                 mainPeriodShare: mainPeriodShare,
                                 medianGapDays: medianGap,
                                 regularityText: regularityText,
                                 daysSinceLastRecord: daysSinceLast,
                                 olderExcluded: olderExcluded,
                                 futureExcluded: futureExcluded,
                                 detailLine: detail)
    }

    // MARK: - 笔记字数趋势

    public struct NoteWeek: Equatable, Sendable {
        /// 该周周一日期。
        public let weekStart: Date
        /// 是否为本周（尚未过完，不与整周直接比）。
        public let isCurrentWeek: Bool
        /// 该周健康笔记条数。
        public let noteCount: Int
        /// 该周笔记总字数（标题加详情，不含空白字符）。
        public let totalCharacters: Int
        /// 该周每条笔记字数的中位数；无笔记为 nil、不填零。
        public let medianCharacters: Double?
    }

    public struct NoteLengthTrend: Equatable, Sendable {
        /// 最近 8 个完整周（旧到新，周一为一周开始）。
        public let completeWeeks: [NoteWeek]
        /// 本周至今，单列不与整周比。
        public let currentWeek: NoteWeek
        /// 近 4 个完整周每条笔记字数中位数；笔记不足 3 条为 nil。
        public let recentMedianCharacters: Double?
        /// 再前 4 个完整周每条笔记字数中位数；笔记不足 3 条为 nil。
        public let previousMedianCharacters: Double?
        /// 近 4 周相对再前 4 周的中位字数变化（百分比）；
        /// 两段各不足 3 条或前段中位数为 0 时为 nil（先不比较）。
        public let changePercent: Double?
        /// 未来时间戳被排除的健康笔记条数。
        public let futureExcluded: Int
        public let detailLine: String
    }

    /// 健康笔记字数按周趋势。只数类别为「健康笔记」的日志；
    /// 字数含标题与详情、不含空白字符，只描述写作长度。
    public static func noteLengthTrend(entries: [JournalEntry], now: Date,
                                       calendar: Calendar = .current) -> NoteLengthTrend {
        let notes = entries.filter { $0.category == .note }
        let valid = notes.filter { $0.timestamp <= now }
        let futureExcluded = notes.count - valid.count

        let today = calendar.startOfDay(for: now)
        // 周一为一周开始：weekday 1=周日…7=周六，换算成距周一的天数。
        let daysSinceMonday = (calendar.component(.weekday, from: today) + 5) % 7
        let currentWeekStart = calendar.date(byAdding: .day, value: -daysSinceMonday,
                                             to: today) ?? today

        func week(start: Date, isCurrent: Bool) -> NoteWeek {
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let inWeek = valid.filter { $0.timestamp >= start && $0.timestamp < end }
            let lengths = inWeek.map { Double(characterCount(of: $0)) }
            return NoteWeek(weekStart: start,
                            isCurrentWeek: isCurrent,
                            noteCount: inWeek.count,
                            totalCharacters: lengths.reduce(0) { $0 + Int($1) },
                            medianCharacters: percentile(lengths, 0.5))
        }

        let completeWeeks: [NoteWeek] = (1...8).reversed().map { weeksAgo in
            let start = calendar.date(byAdding: .day, value: -7 * weeksAgo,
                                      to: currentWeekStart) ?? currentWeekStart
            return week(start: start, isCurrent: false)
        }
        let currentWeek = week(start: currentWeekStart, isCurrent: true)

        func lengths(from start: Date, to end: Date) -> [Double] {
            valid.filter { $0.timestamp >= start && $0.timestamp < end }
                .map { Double(characterCount(of: $0)) }
        }
        let recentStart = calendar.date(byAdding: .day, value: -28,
                                        to: currentWeekStart) ?? currentWeekStart
        let previousStart = calendar.date(byAdding: .day, value: -56,
                                          to: currentWeekStart) ?? currentWeekStart
        let recentLengths = lengths(from: recentStart, to: currentWeekStart)
        let previousLengths = lengths(from: previousStart, to: recentStart)
        let recentMedian = recentLengths.count >= 3 ? percentile(recentLengths, 0.5) : nil
        let previousMedian = previousLengths.count >= 3 ? percentile(previousLengths, 0.5) : nil
        var changePercent: Double?
        if let recentMedian, let previousMedian, previousMedian > 0 {
            changePercent = (recentMedian - previousMedian) / previousMedian * 100
        }

        let detail: String
        if valid.isEmpty {
            detail = "还没有健康笔记；记下后这里会按周看字数变化，字数只描述写作长度、不代表健康状态"
        } else if let changePercent, let recentMedian, let previousMedian {
            let direction = abs(changePercent) < 5 ? "基本接近"
                : (changePercent > 0 ? "变长" : "变短")
            detail = "近 4 个完整周每条笔记中位 \(Int(recentMedian.rounded())) 字，再前 4 周 \(Int(previousMedian.rounded())) 字，\(direction)"
                + (abs(changePercent) < 5 ? "" : "约 \(Int(abs(changePercent).rounded()))%")
                + "；本周至今 \(currentWeek.noteCount) 条还没过完，不与整周比。字数只描述写作长度，不代表健康状态"
        } else {
            detail = "完整周笔记还少（近 4 周 \(recentLengths.count) 条、再前 4 周 \(previousLengths.count) 条，各满 3 条才比较）；本周至今 \(currentWeek.noteCount) 条。字数只描述写作长度，不代表健康状态"
        }
        return NoteLengthTrend(completeWeeks: completeWeeks,
                               currentWeek: currentWeek,
                               recentMedianCharacters: recentMedian,
                               previousMedianCharacters: previousMedian,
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

    private static func formatDays(_ value: Double) -> String {
        value == value.rounded()
            ? "\(Int(value))"
            : String(format: "%.1f", value)
    }
}
