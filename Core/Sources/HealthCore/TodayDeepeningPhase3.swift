import Foundation

/// Build 88 线A：今日页三期纯逻辑（活动时段分布 + 步数周历）。
/// 口径：活动时段用最近 24 小时逐时步数/活动能量（与压力页同一
/// 小时输入），只描述活动落在哪个时段，不评价好坏；占比分母只算
/// 有记录的步数，没记录不等于没活动。步数周历按自然周逐周报
/// 有记录天数、日中位数与达到参考目标天数，本周未过完单独标注、
/// 不与整周直接比；无记录周明说没有记录、不填零。只和自己的
/// 历史比，不打健康分、不作诊断。
public enum TodayDeepeningPhase3 {

    // MARK: - 活动时段分布（最近 24 小时）

    public struct ActivityPeriod: Equatable, Sendable {
        public let name: String
        /// 该时段有记录小时数（步数或活动能量任一有记录）。
        public let recordedHours: Int
        /// 活动小时数（步数 ≥ 100 或活动能量 ≥ 20 千卡，与压力页同口径）。
        public let activeHours: Int
        /// 该时段有记录步数合计；无步数记录为 nil，不补零。
        public let stepsTotal: Double?
        /// 该时段有记录活动能量合计（千卡）；无记录为 nil。
        public let energyTotal: Double?
        /// 该时段步数占有记录步数总量的百分比；总量为零/无记录为 nil。
        public let stepsSharePercent: Int?
    }

    public struct ActivityDistribution: Equatable, Sendable {
        /// 凌晨（0–5 时）/ 上午（6–11 时）/ 下午（12–17 时）/ 晚上（18–23 时）。
        public let periods: [ActivityPeriod]
        public let recordedHours: Int
        public let totalSteps: Double?
        /// 步数最多的时段名与占比；无步数记录或总量为零为 nil。
        public let peakPeriodName: String?
        public let peakSharePercent: Int?
        public let summaryLine: String
    }

    /// 输入窗口由调用方决定（今日页为最近 24 小时逐时输入）。
    /// 未来小时不计；负值/非有限值按无记录处理。
    public static func activityDistribution(hours: [StressHourInput],
                                            now: Date,
                                            calendar: Calendar) -> ActivityDistribution {
        let names = ["凌晨", "上午", "下午", "晚上"]
        func periodIndex(_ hour: Int) -> Int {
            switch hour {
            case 0...5: return 0
            case 6...11: return 1
            case 12...17: return 2
            default: return 3
            }
        }
        var recorded = [0, 0, 0, 0]
        var active = [0, 0, 0, 0]
        var stepsSum: [Double?] = [nil, nil, nil, nil]
        var energySum: [Double?] = [nil, nil, nil, nil]
        for input in hours where input.hourStart <= now {
            let steps = valid(input.steps)
            let energy = valid(input.activeEnergyKcal)
            guard steps != nil || energy != nil else { continue }
            let index = periodIndex(calendar.component(.hour, from: input.hourStart))
            recorded[index] += 1
            if (steps ?? 0) >= 100 || (energy ?? 0) >= 20 {
                active[index] += 1
            }
            if let steps { stepsSum[index] = (stepsSum[index] ?? 0) + steps }
            if let energy { energySum[index] = (energySum[index] ?? 0) + energy }
        }
        let totalSteps: Double? = stepsSum.compactMap { $0 }.isEmpty
            ? nil : stepsSum.compactMap { $0 }.reduce(0, +)
        let periods = (0..<4).map { index in
            ActivityPeriod(
                name: names[index],
                recordedHours: recorded[index],
                activeHours: active[index],
                stepsTotal: stepsSum[index],
                energyTotal: energySum[index],
                stepsSharePercent: share(stepsSum[index], of: totalSteps))
        }
        var peakName: String? = nil
        var peakShare: Int? = nil
        if let totalSteps, totalSteps > 0,
           let peak = periods.max(by: { ($0.stepsTotal ?? -1) < ($1.stepsTotal ?? -1) }),
           (peak.stepsTotal ?? 0) > 0 {
            peakName = peak.name
            peakShare = peak.stepsSharePercent
        }

        let summary: String
        if recorded.reduce(0, +) == 0 {
            summary = "活动时段分布：最近24小时暂无步数或活动能量记录，算不出分布；没记录不等于没活动，先确认手表同步。"
        } else {
            let described = periods.map { period -> String in
                guard period.recordedHours > 0 else {
                    return "\(period.name)无记录"
                }
                var text = "\(period.name)活动 \(period.activeHours) 小时"
                if let steps = period.stepsTotal {
                    text += "、\(TodayDeepeningPhase3.formatNumber(steps)) 步"
                    if let share = period.stepsSharePercent {
                        text += "（占 \(share)%）"
                    }
                }
                return text
            }.joined(separator: "，")
            var line = "活动时段分布（最近24小时）：\(described)。"
            if let peakName, let peakShare {
                if peakShare >= 50 {
                    line += "步数过半集中在\(peakName)（占 \(peakShare)%）。"
                } else if peakShare >= 35 {
                    line += "步数相对多在\(peakName)（占 \(peakShare)%）。"
                } else {
                    line += "各时段步数比较分散，最多的是\(peakName)（占 \(peakShare)%）。"
                }
            } else {
                line += "有记录的步数总量为零或无步数记录，暂不判断活动集中在哪个时段。"
            }
            line += "占比只算有记录的步数，没记录的时段不等于没活动；只描述活动落在哪个时段，不评价好坏。"
            summary = line
        }
        return ActivityDistribution(
            periods: periods,
            recordedHours: recorded.reduce(0, +),
            totalSteps: totalSteps,
            peakPeriodName: peakName,
            peakSharePercent: peakShare,
            summaryLine: summary)
    }

    // MARK: - 步数周历（最近 8 个自然周）

    public struct StepsWeek: Equatable, Sendable, Identifiable {
        public let weekStart: Date
        public let recordedDays: Int
        /// 该周有记录日步数合计；无记录为 nil，不填零。
        public let totalSteps: Double?
        /// 该周日步数中位数；无记录为 nil。
        public let medianDailySteps: Double?
        /// 该周单日最高步数；无记录为 nil。
        public let maxDailySteps: Double?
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
            guard recordedDays > 0, let medianDailySteps, let totalSteps else {
                return "\(label)：没有步数记录（不填零，也不等于没走动）"
            }
            var text = "\(label)：有记录 \(recordedDays) 天，日中位数 \(TodayDeepeningPhase3.formatNumber(medianDailySteps)) 步，合计 \(TodayDeepeningPhase3.formatNumber(totalSteps)) 步"
            if let maxDailySteps {
                text += "，单日最高 \(TodayDeepeningPhase3.formatNumber(maxDailySteps)) 步"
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

    public struct StepsWeeklyCalendar: Equatable, Sendable {
        /// 由旧到新，最后一周是本周。
        public let weeks: [StepsWeek]
        /// 最近整周 vs 此前整周日中位数变化百分比；任一周
        /// 有记录不足 3 天为 nil，先不比较。
        public let latestFullWeekDeltaPercent: Int?
        public let summaryLine: String
    }

    /// points 为每日步数趋势点；同日多点取最大值（累计量口径），
    /// 未来点不计，今天计入本周（标注未过完）。goal 为参考目标
    /// （沿用自定义目标），只作日常参考、不是医嘱。
    public static func stepsWeeklyCalendar(points: [TrendPoint],
                                           goal: Double,
                                           now: Date,
                                           calendar: Calendar,
                                           weekCount: Int = 8) -> StepsWeeklyCalendar {
        let todayStart = calendar.startOfDay(for: now)
        var byDay: [Date: Double] = [:]
        for point in points where point.value.isFinite && point.value >= 0 {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day <= todayStart else { continue }
            byDay[day] = max(byDay[day] ?? 0, point.value)
        }
        let count = max(1, weekCount)
        let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start
            ?? todayStart
        var starts: [Date] = []
        for offset in stride(from: count - 1, through: 0, by: -1) {
            if let start = calendar.date(byAdding: .day, value: -7 * offset,
                                         to: currentWeekStart) {
                starts.append(start)
            }
        }
        let weeks: [StepsWeek] = starts.enumerated().map { index, start in
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let values = byDay.filter { $0.key >= start && $0.key < end }
                .map { $0.value }.sorted()
            return StepsWeek(
                weekStart: start,
                recordedDays: values.count,
                totalSteps: values.isEmpty ? nil : values.reduce(0, +),
                medianDailySteps: median(values),
                maxDailySteps: values.max(),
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
               let latestMedian = latest.medianDailySteps,
               let priorMedian = prior.medianDailySteps, priorMedian > 0 {
                deltaPercent = Int(((latestMedian - priorMedian)
                    / priorMedian * 100).rounded())
            }
        }

        let recordedWeeks = weeks.filter { $0.recordedDays > 0 }.count
        let summary: String
        if recordedWeeks == 0 {
            summary = "步数周历：最近 \(count) 周暂无步数记录；无记录不等于没走动，先确认手表同步与授权。"
        } else {
            var line = "步数周历（最近 \(count) 个自然周）：\(recordedWeeks) 周有记录"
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
        return StepsWeeklyCalendar(
            weeks: weeks,
            latestFullWeekDeltaPercent: deltaPercent,
            summaryLine: summary)
    }

    // MARK: - 内部

    private static func valid(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value >= 0 else { return nil }
        return value
    }

    private static func share(_ part: Double?, of total: Double?) -> Int? {
        guard let part, let total, total > 0 else { return nil }
        return Int((part / total * 100).rounded())
    }

    private static func median(_ sorted: [Double]) -> Double? {
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    static func formatNumber(_ value: Double) -> String {
        if value == value.rounded() && abs(value) < 1_000_000 {
            return String(Int(value))
        }
        return String(format: "%.0f", value)
    }
}
