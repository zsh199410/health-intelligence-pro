import Foundation

/// Build 93 线A：今日页四期纯逻辑（能量周历 + 活动日规律）。
/// 口径：活动能量为每日累计量，同日多点取最大值；能量周历按
/// 自然周逐周报有记录天数、日中位数与达到参考目标天数，本周
/// 未过完单独标注、不与整周直接比；无记录周明说没有记录、
/// 不填零。活动日规律以「日活动能量达到参考目标」近似活动日，
/// 这不是正式锻炼记录，没达到不等于没动、没记录不等于没活动；
/// 只数频次与间隔，不评价好坏、不打健康分、不作诊断。
public enum TodayDeepeningPhase4 {

    // MARK: - 能量周历（最近 8 个自然周）

    public struct EnergyWeek: Equatable, Sendable, Identifiable {
        public let weekStart: Date
        public let recordedDays: Int
        /// 该周有记录日活动能量合计（千卡）；无记录为 nil，不填零。
        public let totalKcal: Double?
        /// 该周日活动能量中位数（千卡）；无记录为 nil。
        public let medianDailyKcal: Double?
        /// 该周单日最高活动能量（千卡）；无记录为 nil。
        public let maxDailyKcal: Double?
        /// 达到参考目标的天数（目标未设置时为 nil）。
        public let reachedGoalDays: Int?
        public let isCurrentWeek: Bool
        public var id: Date { weekStart }

        public func lineText(calendar: Calendar) -> String {
            let month = calendar.component(.month, from: weekStart)
            let day = calendar.component(.day, from: weekStart)
            let label = isCurrentWeek
                ? "本周至今（\(month)月\(day)日起）"
                : "\(month)月\(day)日起一周"
            guard recordedDays > 0, let medianDailyKcal, let totalKcal else {
                return "\(label)：没有活动能量记录（不填零，也不等于没活动）"
            }
            var text = "\(label)：有记录 \(recordedDays) 天，日中位数 \(TodayDeepeningPhase4.formatNumber(medianDailyKcal)) 千卡，合计 \(TodayDeepeningPhase4.formatNumber(totalKcal)) 千卡"
            if let maxDailyKcal {
                text += "，单日最高 \(TodayDeepeningPhase4.formatNumber(maxDailyKcal)) 千卡"
            }
            if let reachedGoalDays {
                text += "，\(reachedGoalDays) 天达到参考目标"
            }
            if isCurrentWeek {
                text += "；本周还没过完，不与整周直接比"
            }
            return text
        }
    }

    public struct EnergyWeeklyCalendar: Equatable, Sendable {
        /// 由旧到新，最后一周是本周。
        public let weeks: [EnergyWeek]
        /// 最近整周 vs 此前整周日中位数变化百分比；任一周
        /// 有记录不足 3 天为 nil，先不比较。
        public let latestFullWeekDeltaPercent: Int?
        public let summaryLine: String
    }

    /// points 为每日活动能量趋势点；同日多点取最大值（累计量
    /// 口径），未来点不计，今天计入本周（标注未过完）。goal 为
    /// 参考目标（沿用自定义目标），只作日常参考、不是医嘱。
    public static func energyWeeklyCalendar(points: [TrendPoint],
                                            goal: Double,
                                            now: Date,
                                            calendar: Calendar,
                                            weekCount: Int = 8) -> EnergyWeeklyCalendar {
        let byDay = dailyMax(points: points, now: now, calendar: calendar)
        let count = max(1, weekCount)
        let todayStart = calendar.startOfDay(for: now)
        let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start
            ?? todayStart
        var starts: [Date] = []
        for offset in stride(from: count - 1, through: 0, by: -1) {
            if let start = calendar.date(byAdding: .day, value: -7 * offset,
                                         to: currentWeekStart) {
                starts.append(start)
            }
        }
        let weeks: [EnergyWeek] = starts.enumerated().map { index, start in
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let values = byDay.filter { $0.key >= start && $0.key < end }
                .map { $0.value }.sorted()
            return EnergyWeek(
                weekStart: start,
                recordedDays: values.count,
                totalKcal: values.isEmpty ? nil : values.reduce(0, +),
                medianDailyKcal: median(values),
                maxDailyKcal: values.max(),
                reachedGoalDays: goal > 0
                    ? values.filter { $0 >= goal }.count : nil,
                isCurrentWeek: index == starts.count - 1)
        }

        let fullWeeks = weeks.filter { !$0.isCurrentWeek }
        var deltaPercent: Int? = nil
        if fullWeeks.count >= 2 {
            let latest = fullWeeks[fullWeeks.count - 1]
            let prior = fullWeeks[fullWeeks.count - 2]
            if latest.recordedDays >= 3, prior.recordedDays >= 3,
               let latestMedian = latest.medianDailyKcal,
               let priorMedian = prior.medianDailyKcal, priorMedian > 0 {
                deltaPercent = Int(((latestMedian - priorMedian)
                    / priorMedian * 100).rounded())
            }
        }

        let recordedWeeks = weeks.filter { $0.recordedDays > 0 }.count
        let summary: String
        if recordedWeeks == 0 {
            summary = "能量周历：最近 \(count) 周暂无活动能量记录；无记录不等于没活动，先确认手表同步与授权。"
        } else {
            var line = "能量周历（最近 \(count) 个自然周）：\(recordedWeeks) 周有记录"
            if let deltaPercent {
                if deltaPercent > 0 {
                    line += "，最近整周日中位数比此前整周高约 \(deltaPercent)%"
                } else if deltaPercent < 0 {
                    line += "，最近整周日中位数比此前整周低约 \(-deltaPercent)%"
                } else {
                    line += "，最近整周日中位数与此前整周基本相同"
                }
            } else {
                line += "，整周记录还不够（各需至少 3 天），先不比较周与周"
            }
            line += "。无记录日不按零算，本周未过完不与整周直接比；参考目标不是医嘱。"
            summary = line
        }
        return EnergyWeeklyCalendar(
            weeks: weeks,
            latestFullWeekDeltaPercent: deltaPercent,
            summaryLine: summary)
    }

    // MARK: - 活动日规律（最近 56 个完整日）

    public struct ActivityDayPattern: Equatable, Sendable {
        /// 窗口完整日天数（不含今天）。
        public let windowDays: Int
        /// 窗口内有活动能量记录的天数。
        public let recordedDays: Int
        /// 窗口内达到参考目标的活动日天数；目标未设置为 nil。
        public let activeDays: Int?
        /// 相邻活动日间隔中位数（天）；活动日不足 2 天为 nil。
        public let medianGapDays: Double?
        /// 最长连续活动日天数（只数完整日）。
        public let longestStreakDays: Int
        /// 距上一个活动日的天数（含今天判断）；从未达到为 nil。
        public let daysSinceLastActive: Int?
        public let summaryLine: String
    }

    /// 以日活动能量达到参考目标近似「活动日」，不是正式锻炼
    /// 记录：没达到不等于没动，没记录不等于没活动。窗口为最近
    /// 56 个完整日（今天未过完不进频次与连续，只用于距上次
    /// 判断：今天已达到则距上次为 0）。goal ≤ 0 时不判断活动日。
    public static func activityDayPattern(points: [TrendPoint],
                                          goal: Double,
                                          now: Date,
                                          calendar: Calendar,
                                          windowDays: Int = 56) -> ActivityDayPattern {
        let window = max(1, windowDays)
        let todayStart = calendar.startOfDay(for: now)
        let byDay = dailyMax(points: points, now: now, calendar: calendar)
        let windowStart = calendar.date(byAdding: .day, value: -window,
                                        to: todayStart) ?? todayStart
        let recordedInWindow = byDay.keys.filter {
            $0 >= windowStart && $0 < todayStart
        }.count

        guard goal > 0 else {
            return ActivityDayPattern(
                windowDays: window,
                recordedDays: recordedInWindow,
                activeDays: nil,
                medianGapDays: nil,
                longestStreakDays: 0,
                daysSinceLastActive: nil,
                summaryLine: "活动日规律：参考目标未设置，先不判断活动日；在设置里定个日常参考目标后再看。")
        }

        let activeInWindow = byDay
            .filter { $0.key >= windowStart && $0.key < todayStart && $0.value >= goal }
            .map { $0.key }.sorted()
        let gaps: [Double] = zip(activeInWindow.dropFirst(), activeInWindow)
            .map { Double(calendar.dateComponents([.day], from: $1, to: $0).day ?? 0) }
            .sorted()
        var longestStreak = 0
        var currentStreak = 0
        var previous: Date? = nil
        for day in activeInWindow {
            if let previous,
               calendar.dateComponents([.day], from: previous, to: day).day == 1 {
                currentStreak += 1
            } else {
                currentStreak = 1
            }
            longestStreak = max(longestStreak, currentStreak)
            previous = day
        }
        let lastActive = byDay
            .filter { $0.value >= goal }
            .map { $0.key }.max()
        let daysSinceLast = lastActive.map {
            calendar.dateComponents([.day], from: $0, to: todayStart).day ?? 0
        }

        let summary: String
        if recordedInWindow == 0 {
            summary = "活动日规律：最近 \(window) 个完整日暂无活动能量记录，算不出活动日；没记录不等于没活动，先确认手表同步与授权。"
        } else if activeInWindow.isEmpty {
            var line = "活动日规律（最近 \(window) 个完整日）：有记录 \(recordedInWindow) 天，暂无一天达到参考目标"
            if let daysSinceLast {
                line += "，上一个活动日在 \(daysSinceLast) 天前"
            }
            line += "。达到参考目标只是近似活动日，没达到不等于没动，也不代表锻炼不够。"
            summary = line
        } else {
            var line = "活动日规律（最近 \(window) 个完整日）：有记录 \(recordedInWindow) 天，其中 \(activeInWindow.count) 天达到参考目标"
            if let gap = median(gaps) {
                line += "，相邻活动日间隔中位数 \(formatGap(gap)) 天"
            }
            line += "，最长连续 \(longestStreak) 天"
            if let daysSinceLast {
                line += daysSinceLast == 0
                    ? "，今天已达到参考目标"
                    : "，距上一个活动日 \(daysSinceLast) 天"
            }
            line += "。这是用活动能量近似的活动日，不是正式锻炼记录；没记录或没达到都不等于没动，只描述节奏、不评价好坏。"
            summary = line
        }
        return ActivityDayPattern(
            windowDays: window,
            recordedDays: recordedInWindow,
            activeDays: activeInWindow.count,
            medianGapDays: median(gaps),
            longestStreakDays: longestStreak,
            daysSinceLastActive: daysSinceLast,
            summaryLine: summary)
    }

    // MARK: - 内部

    /// 每日累计量取同日最大值；未来点、负值与非有限值不计。
    private static func dailyMax(points: [TrendPoint],
                                 now: Date,
                                 calendar: Calendar) -> [Date: Double] {
        let todayStart = calendar.startOfDay(for: now)
        var byDay: [Date: Double] = [:]
        for point in points where point.value.isFinite && point.value >= 0 {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day <= todayStart else { continue }
            byDay[day] = max(byDay[day] ?? 0, point.value)
        }
        return byDay
    }

    private static func median(_ sorted: [Double]) -> Double? {
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    private static func formatGap(_ value: Double) -> String {
        if value == value.rounded() { return String(Int(value)) }
        return String(format: "%.1f", value)
    }

    static func formatNumber(_ value: Double) -> String {
        if value == value.rounded() && abs(value) < 1_000_000 {
            return String(Int(value))
        }
        return String(format: "%.0f", value)
    }
}
