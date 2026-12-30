import Foundation

/// Build 83 线A：今日页二期纯逻辑。
/// 周目标达成率 / 连续记录天数。
/// 口径：参考目标沿用今日页既有习惯环数值（睡眠 480 分钟、步数 8000、
/// 活动能量 400 千卡），只作日常参考、不是医嘱；达成率分母只算有记录的
/// 完整日，无记录日不算没达成、也不等于没活动；今天还没走完，不进达成率，
/// 连续记录里今天暂无记录也不算中断。只描述记录与习惯，不打健康分。
public enum TodayDeepeningPhase2 {

    // MARK: - 周目标达成率

    public struct WeeklyGoalAttainment: Equatable, Sendable {
        public let title: String
        public let goal: Double
        public let unit: String
        /// 近 7 个完整日（不含今天）有记录天数与其中达成参考目标的天数。
        public let recentRecordedDays: Int
        public let recentReachedDays: Int
        /// 达成率百分比（达成天数 / 有记录天数）；无记录为 nil，不填零。
        public let recentPercent: Int?
        /// 再往前 7 个完整日。
        public let priorRecordedDays: Int
        public let priorReachedDays: Int
        public let priorPercent: Int?
        /// 两段达成率的百分点差；任一段有记录不足 3 天为 nil，先不比较。
        public let deltaPoints: Int?
        public let summaryLine: String
    }

    /// points 为每日总量趋势点；同日多点取最大值（累计量 / 主睡眠口径），
    /// 未来点与今天（未走完）不计。
    public static func weeklyGoalAttainment(title: String, points: [TrendPoint],
                                            goal: Double, unit: String,
                                            now: Date, calendar: Calendar) -> WeeklyGoalAttainment {
        let byDay = dailyMaxima(points: points, now: now, calendar: calendar,
                                includeToday: false)
        let todayStart = calendar.startOfDay(for: now)
        func window(daysAgoFrom: Int, daysAgoTo: Int) -> (recorded: Int, reached: Int) {
            var recorded = 0
            var reached = 0
            for (day, value) in byDay {
                guard let offset = calendar.dateComponents([.day], from: day, to: todayStart).day,
                      offset >= daysAgoFrom, offset <= daysAgoTo else { continue }
                recorded += 1
                if goal > 0, value >= goal { reached += 1 }
            }
            return (recorded, reached)
        }
        let recent = window(daysAgoFrom: 1, daysAgoTo: 7)
        let prior = window(daysAgoFrom: 8, daysAgoTo: 14)
        func percent(_ w: (recorded: Int, reached: Int)) -> Int? {
            guard w.recorded > 0, goal > 0 else { return nil }
            return Int((Double(w.reached) / Double(w.recorded) * 100).rounded())
        }
        let recentPercent = percent(recent)
        let priorPercent = percent(prior)
        let deltaPoints: Int?
        if recent.recorded >= 3, prior.recorded >= 3,
           let recentPercent, let priorPercent {
            deltaPoints = recentPercent - priorPercent
        } else {
            deltaPoints = nil
        }

        let summary: String
        if goal <= 0 {
            summary = "\(title)参考目标未设置，暂不算达成率。"
        } else if recent.recorded == 0 {
            summary = "\(title)近7个完整日暂无记录，算不出达成率；无记录不等于没活动，先确认手表同步。"
        } else {
            var line = "\(title)近7个完整日有记录 \(recent.recorded) 天，其中 \(recent.reached) 天达到参考目标 \(formatNumber(goal)) \(unit)，达成率 \(recentPercent ?? 0)%"
            if let deltaPoints {
                if deltaPoints > 0 {
                    line += "，比前一周高 \(deltaPoints) 个百分点"
                } else if deltaPoints < 0 {
                    line += "，比前一周低 \(-deltaPoints) 个百分点"
                } else {
                    line += "，与前一周相同"
                }
            } else if prior.recorded > 0 {
                line += "；前一周记录不足 3 天，先不比较"
            }
            line += "。无记录日不算没达成，今天还没走完不计入；参考目标不是医嘱。"
            summary = line
        }
        return WeeklyGoalAttainment(
            title: title, goal: goal, unit: unit,
            recentRecordedDays: recent.recorded, recentReachedDays: recent.reached,
            recentPercent: recentPercent,
            priorRecordedDays: prior.recorded, priorReachedDays: prior.reached,
            priorPercent: priorPercent, deltaPoints: deltaPoints,
            summaryLine: summary)
    }

    /// 三项周达成率（与既有习惯环同一组参考目标，避免两处口径漂移）。
    public static func weeklyGoals(sleepPoints: [TrendPoint], stepPoints: [TrendPoint],
                                   energyPoints: [TrendPoint],
                                   now: Date, calendar: Calendar) -> [WeeklyGoalAttainment] {
        [
            weeklyGoalAttainment(title: "睡眠", points: sleepPoints,
                                 goal: 480, unit: "分钟", now: now, calendar: calendar),
            weeklyGoalAttainment(title: "步数", points: stepPoints,
                                 goal: 8000, unit: "步", now: now, calendar: calendar),
            weeklyGoalAttainment(title: "活动能量", points: energyPoints,
                                 goal: 400, unit: "千卡", now: now, calendar: calendar),
        ]
    }

    // MARK: - 连续记录天数

    public struct RecordingStreak: Equatable, Sendable {
        public let title: String
        /// 当前连续记录天数：从今天往回数；今天暂无记录时从昨天往回数，
        /// 不因今天还没记录就判中断。昨天也无记录则为 0。
        public let currentStreak: Int
        public let recordedToday: Bool
        /// 窗口内最长连续记录天数。
        public let longestStreak: Int
        /// 近 7 天（含今天）与近 30 天（含今天）有记录天数。
        public let recordedLast7Days: Int
        public let recordedLast30Days: Int
        /// 最近一次记录距今天数（今天为 0）；窗口内无记录为 nil。
        public let daysSinceLastRecord: Int?
        public let summaryLine: String
    }

    /// 只数有没有记录，不看数值大小；未来点不计。窗口取近 30 天（含今天），
    /// 更早的记录不进连续与最长统计，避免拿旧数据冒充当前习惯。
    public static func recordingStreak(title: String, points: [TrendPoint],
                                       now: Date, calendar: Calendar) -> RecordingStreak {
        let todayStart = calendar.startOfDay(for: now)
        var offsets: Set<Int> = []
        for point in points where point.value.isFinite && point.value >= 0 {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard let offset = calendar.dateComponents([.day], from: day, to: todayStart).day,
                  offset >= 0, offset < 30 else { continue }
            offsets.insert(offset)
        }
        let recordedToday = offsets.contains(0)
        var current = 0
        var cursor = recordedToday ? 0 : 1
        while offsets.contains(cursor) {
            current += 1
            cursor += 1
        }
        var longest = 0
        var run = 0
        for offset in 0..<30 {
            if offsets.contains(offset) {
                run += 1
                longest = max(longest, run)
            } else {
                run = 0
            }
        }
        let last7 = offsets.filter { $0 < 7 }.count
        let daysSince = offsets.min()

        let summary: String
        if offsets.isEmpty {
            summary = "\(title)近30天暂无记录，无记录不等于没活动，先确认手表同步与授权。"
        } else if current > 0 {
            var line = "\(title)已连续记录 \(current) 天"
            if !recordedToday { line += "（今天还没记录，不算中断）" }
            line += "；近7天有记录 \(last7) 天、近30天 \(offsets.count) 天，窗口内最长连续 \(longest) 天。只数记录不断不断，不评价数值好坏。"
            summary = line
        } else {
            summary = "\(title)最近一次记录在 \(daysSince ?? 0) 天前，连续记录已中断；近30天有记录 \(offsets.count) 天、最长连续 \(longest) 天。没记录只说明没同步或没戴表，不等于身体异常。"
        }
        return RecordingStreak(
            title: title, currentStreak: current, recordedToday: recordedToday,
            longestStreak: longest, recordedLast7Days: last7,
            recordedLast30Days: offsets.count, daysSinceLastRecord: daysSince,
            summaryLine: summary)
    }

    public static func recordingStreaks(
        entries: [(title: String, points: [TrendPoint])],
        now: Date, calendar: Calendar
    ) -> [RecordingStreak] {
        entries.map { recordingStreak(title: $0.title, points: $0.points,
                                      now: now, calendar: calendar) }
    }

    // MARK: - 内部

    static func dailyMaxima(points: [TrendPoint], now: Date, calendar: Calendar,
                            includeToday: Bool) -> [Date: Double] {
        let todayStart = calendar.startOfDay(for: now)
        var byDay: [Date: Double] = [:]
        for point in points where point.value.isFinite && point.value >= 0 {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard includeToday ? day <= todayStart : day < todayStart else { continue }
            byDay[day] = max(byDay[day] ?? 0, point.value)
        }
        return byDay
    }

    static func formatNumber(_ value: Double) -> String {
        if value == value.rounded() && abs(value) < 1_000_000 {
            return String(Int(value))
        }
        return String(format: "%.1f", value)
    }
}
