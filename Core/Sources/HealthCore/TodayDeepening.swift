import Foundation

/// Build 77 线B：今日页深化纯逻辑。
/// 目标进度环 / 周活动对比 / 体征新鲜度总览。
/// 口径：参考目标沿用今日页既有习惯环数值（步数 8000、活动能量 400 千卡、
/// 睡眠 480 分钟），只作日常参考、不是医嘱；无记录不等于零、不等于异常；
/// 周对比只算完整日（不含今天这个未走完的日子），无记录日不进分母。
public enum TodayDeepening {

    // MARK: - 目标进度

    public struct GoalProgress: Equatable, Sendable {
        public let title: String
        public let value: Double?
        public let goal: Double
        public let unit: String
        /// 0...1 钳制后的环进度；无记录为 nil（环不画、显示暂无）。
        public let fraction: Double?
        public let percent: Int?
        public let reached: Bool
        /// 距目标还差多少（已达成或无记录为 nil）。
        public let remaining: Double?
        /// 超出目标多少（未达成或无记录为 nil）。
        public let overBy: Double?
        public let detailLine: String
    }

    public static func goalProgress(title: String, value: Double?, goal: Double,
                                    unit: String) -> GoalProgress {
        guard goal > 0 else {
            return GoalProgress(title: title, value: value, goal: goal, unit: unit,
                                fraction: nil, percent: nil, reached: false,
                                remaining: nil, overBy: nil,
                                detailLine: "参考目标未设置")
        }
        guard let value, value.isFinite, value >= 0 else {
            return GoalProgress(title: title, value: nil, goal: goal, unit: unit,
                                fraction: nil, percent: nil, reached: false,
                                remaining: nil, overBy: nil,
                                detailLine: "暂无记录，无记录不等于没活动")
        }
        let raw = value / goal
        let fraction = min(max(raw, 0), 1)
        let percent = Int((raw * 100).rounded())
        let reached = value >= goal
        let remaining = reached ? nil : goal - value
        let overBy = reached && value > goal ? value - goal : nil
        let detail: String
        if let remaining {
            detail = "还差 \(formatNumber(remaining)) \(unit) 到参考目标 \(formatNumber(goal)) \(unit)"
        } else if let overBy {
            detail = "已达成参考目标，超出 \(formatNumber(overBy)) \(unit)"
        } else {
            detail = "刚好达成参考目标 \(formatNumber(goal)) \(unit)"
        }
        return GoalProgress(title: title, value: value, goal: goal, unit: unit,
                            fraction: fraction, percent: percent, reached: reached,
                            remaining: remaining, overBy: overBy, detailLine: detail)
    }

    /// 今日三环（与既有习惯环同一组参考目标，避免两处口径漂移）。
    /// Build 84：目标可由设置页自定义（本地），默认仍为 480/8000/400，
    /// 旧调用不传参行为不变。
    public static func todayGoals(sleepMinutes: Int?, steps: Double?,
                                  activeEnergy: Double?,
                                  goals: CustomGoals = CustomGoals()) -> [GoalProgress] {
        [
            goalProgress(title: "睡眠", value: sleepMinutes.map(Double.init),
                         goal: Double(goals.sleepMinutes), unit: "分钟"),
            goalProgress(title: "步数", value: steps,
                         goal: Double(goals.steps), unit: "步"),
            goalProgress(title: "活动能量", value: activeEnergy,
                         goal: Double(goals.activeEnergyKcal), unit: "千卡"),
        ]
    }

    public static let goalNote = "参考目标为日常习惯参考，不是医嘱；没达成不等于不健康。"

    // MARK: - 周活动对比

    public struct WeeklyComparison: Equatable, Sendable {
        /// 近 7 个完整日（不含今天）有记录天数与日均。
        public let recentDays: Int
        public let recentAverage: Double?
        /// 再往前 7 个完整日。
        public let priorDays: Int
        public let priorAverage: Double?
        /// 日均变化百分比（prior 为 0 或数据不足为 nil）。
        public let deltaPercent: Int?
        public let summaryLine: String
    }

    /// points 为每日总量趋势点；同日多点取最大值（累计量口径），
    /// 未来点与今天（未走完）不计；每窗至少 3 个有记录日才给对比结论。
    public static func weeklyComparison(points: [TrendPoint], unit: String,
                                        now: Date, calendar: Calendar) -> WeeklyComparison {
        let todayStart = calendar.startOfDay(for: now)
        var byDay: [Date: Double] = [:]
        for point in points where point.value.isFinite && point.value >= 0 {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day < todayStart else { continue }
            byDay[day] = max(byDay[day] ?? 0, point.value)
        }
        func window(daysAgoFrom: Int, daysAgoTo: Int) -> [Double] {
            byDay.compactMap { day, value in
                guard let offset = calendar.dateComponents([.day], from: day, to: todayStart).day,
                      offset >= daysAgoFrom, offset <= daysAgoTo else { return nil }
                return value
            }
        }
        let recent = window(daysAgoFrom: 1, daysAgoTo: 7)
        let prior = window(daysAgoFrom: 8, daysAgoTo: 14)
        let recentAverage = recent.isEmpty ? nil : recent.reduce(0, +) / Double(recent.count)
        let priorAverage = prior.isEmpty ? nil : prior.reduce(0, +) / Double(prior.count)

        guard recent.count >= 3, prior.count >= 3,
              let recentAverage, let priorAverage else {
            return WeeklyComparison(
                recentDays: recent.count, recentAverage: recentAverage,
                priorDays: prior.count, priorAverage: priorAverage,
                deltaPercent: nil,
                summaryLine: "完整日记录还不够（近7天 \(recent.count) 天、前7天 \(prior.count) 天，各需至少 3 天），先不下对比结论；今天还没走完，不计入。")
        }
        guard priorAverage > 0 else {
            return WeeklyComparison(
                recentDays: recent.count, recentAverage: recentAverage,
                priorDays: prior.count, priorAverage: priorAverage,
                deltaPercent: nil,
                summaryLine: "前7天日均 \(formatNumber(priorAverage)) \(unit)、近7天日均 \(formatNumber(recentAverage)) \(unit)，前段为零不算百分比。")
        }
        let delta = Int((((recentAverage - priorAverage) / priorAverage) * 100).rounded())
        let direction = delta > 2 ? "比前一周多" : (delta < -2 ? "比前一周少" : "与前一周基本持平")
        return WeeklyComparison(
            recentDays: recent.count, recentAverage: recentAverage,
            priorDays: prior.count, priorAverage: priorAverage,
            deltaPercent: delta,
            summaryLine: "近7个完整日日均 \(formatNumber(recentAverage)) \(unit)（\(recent.count) 天有记录），\(direction) \(abs(delta))%；无记录日不按零算。")
    }

    // MARK: - 体征新鲜度总览

    public enum FreshnessBucket: String, Equatable, Sendable {
        case recent = "近期"
        case old = "较旧"
        case future = "时间异常"
        case missing = "暂无"
    }

    public struct FreshnessItem: Equatable, Sendable {
        public let title: String
        public let recordedAt: Date?
        public let bucket: FreshnessBucket
        public let ageLine: String
    }

    public struct FreshnessOverview: Equatable, Sendable {
        public let items: [FreshnessItem]
        public let recentCount: Int
        public let oldCount: Int
        public let missingCount: Int
        public let summaryLine: String
    }

    /// acceptableAge 内算近期（今日页既有口径 24 小时）；未来时间单独标异常，
    /// 不当近期；缺失明说暂无，不等于正常也不等于异常。
    public static func freshnessOverview(
        entries: [(title: String, recordedAt: Date?)],
        now: Date, acceptableAge: TimeInterval = 24 * 3600
    ) -> FreshnessOverview {
        let items = entries.map { entry -> FreshnessItem in
            guard let recordedAt = entry.recordedAt else {
                return FreshnessItem(title: entry.title, recordedAt: nil,
                                     bucket: .missing, ageLine: "暂无记录")
            }
            let age = now.timeIntervalSince(recordedAt)
            if age < 0 {
                return FreshnessItem(title: entry.title, recordedAt: recordedAt,
                                     bucket: .future, ageLine: "记录时间在未来，请核对设备时间")
            }
            let bucket: FreshnessBucket = age <= acceptableAge ? .recent : .old
            return FreshnessItem(title: entry.title, recordedAt: recordedAt,
                                 bucket: bucket, ageLine: "\(ageText(age))前")
        }
        let recent = items.filter { $0.bucket == .recent }.count
        let old = items.filter { $0.bucket == .old || $0.bucket == .future }.count
        let missing = items.filter { $0.bucket == .missing }.count
        let summary: String
        if items.isEmpty {
            summary = "还没有可核对的体征记录。"
        } else if missing == items.count {
            summary = "\(items.count) 项体征都暂无记录，无记录不等于正常，先确认手表同步与授权。"
        } else {
            var parts = ["\(items.count) 项里 \(recent) 项是 24 小时内记录"]
            if old > 0 { parts.append("\(old) 项较旧或时间异常") }
            if missing > 0 { parts.append("\(missing) 项暂无") }
            summary = parts.joined(separator: "、") + "；较旧只说明没更新，不说明数值异常。"
        }
        return FreshnessOverview(items: items, recentCount: recent, oldCount: old,
                                 missingCount: missing, summaryLine: summary)
    }

    static func ageText(_ age: TimeInterval) -> String {
        let minutes = Int(age / 60)
        if minutes < 1 { return "不到 1 分钟" }
        if minutes < 60 { return "\(minutes) 分钟" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours) 小时" }
        return "\(hours / 24) 天"
    }

    static func formatNumber(_ value: Double) -> String {
        if value == value.rounded() && abs(value) < 1_000_000 {
            return String(Int(value))
        }
        return String(format: "%.1f", value)
    }
}
