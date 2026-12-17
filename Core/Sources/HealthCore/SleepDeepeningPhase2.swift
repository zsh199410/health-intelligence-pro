import Foundation

/// Build 82 线A：睡眠深化二期——阶段稳定性、周末补觉分析。
/// 全部纯函数，只算已有记录：缺失不补零、异常日不进均值；
/// 只描述波动与差值，不打分、不作医学判定。
public enum SleepDeepeningPhase2 {

    // MARK: 阶段稳定性（多夜占比波动）

    /// 一夜的分期分钟（醒来日归属；由调用方按主睡眠口径聚合）。
    public struct NightStages: Equatable, Sendable {
        public let date: Date
        public let minutesByStage: [SleepStage: Int]
        public init(date: Date, minutesByStage: [SleepStage: Int]) {
            self.date = date
            self.minutesByStage = minutesByStage
        }
        /// 总睡眠分钟（不含清醒）。
        public var asleepMinutes: Int {
            minutesByStage.reduce(0) { $0 + ($1.key == .awake ? 0 : max(0, $1.value)) }
        }
    }

    public enum StabilityLevel: String, Sendable {
        case stable = "较稳定"
        case moderate = "有波动"
        case variable = "波动较大"
        case insufficient = "夜数不足，暂不判断"
    }

    public struct StageStability: Equatable, Sendable, Identifiable {
        public let stage: SleepStage
        /// 可用夜数（总睡眠 ≥180 分钟且该阶段有记录口径一致）。
        public let nights: Int
        /// 占比中位数 0...1。
        public let medianShare: Double?
        /// 占比四分位距（百分点）；夜数不足为 nil。
        public let iqrPoints: Double?
        /// 占比最小–最大（百分点）。
        public let minShare: Double?
        public let maxShare: Double?
        public let level: StabilityLevel
        public var id: String { stage.rawValue }
        public var line: String {
            guard let median = medianShare, let iqr = iqrPoints else {
                return "\(stage.displayName)：可用 \(nights) 夜，\(level.rawValue)。"
            }
            return "\(stage.displayName)：\(nights) 夜占比中位 \(Int((median * 100).rounded()))%，四分位距 \(String(format: "%.1f", iqr)) 个百分点，\(level.rawValue)。"
        }
    }

    public struct StageStabilityReport: Equatable, Sendable {
        public let usableNights: Int
        public let rows: [StageStability]
        public var summaryLine: String {
            if usableNights < 5 {
                return "近段时间可用主睡眠 \(usableNights) 夜，满 5 夜才看阶段稳定性；夜数少不等于睡得不好。"
            }
            return "基于 \(usableNights) 夜主睡眠的阶段占比波动；波动只描述记录差异，受佩戴与分期算法影响，不作好坏判定。"
        }
    }

    /// 每夜总睡眠 <180 分钟视为不完整夜，不进稳定性；同日多条只取总睡眠最长一夜。
    /// 稳定性按占比四分位距：≤4 个百分点较稳定，≤8 有波动，>8 波动较大。
    public static func stageStability(nights: [NightStages],
                                      calendar: Calendar = .current) -> StageStabilityReport {
        var byDay: [Date: NightStages] = [:]
        for night in nights where night.asleepMinutes >= 180 {
            let day = calendar.startOfDay(for: night.date)
            if let existing = byDay[day], existing.asleepMinutes >= night.asleepMinutes { continue }
            byDay[day] = night
        }
        let usable = byDay.values.sorted { $0.date < $1.date }
        let rows = [SleepStage.deep, .rem, .core].map { stage -> StageStability in
            let shares = usable.map {
                Double(max(0, $0.minutesByStage[stage] ?? 0)) / Double($0.asleepMinutes)
            }.sorted()
            guard shares.count >= 5 else {
                return StageStability(stage: stage, nights: shares.count,
                                      medianShare: nil, iqrPoints: nil,
                                      minShare: nil, maxShare: nil,
                                      level: .insufficient)
            }
            let iqr = (percentile(shares, 0.75) - percentile(shares, 0.25)) * 100
            let level: StabilityLevel = iqr <= 4 ? .stable : iqr <= 8 ? .moderate : .variable
            return StageStability(stage: stage, nights: shares.count,
                                  medianShare: percentile(shares, 0.5),
                                  iqrPoints: iqr,
                                  minShare: shares.first, maxShare: shares.last,
                                  level: level)
        }
        return StageStabilityReport(usableNights: usable.count, rows: rows)
    }

    private static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        guard let first = sorted.first else { return 0 }
        if sorted.count == 1 { return first }
        let index = p * Double(sorted.count - 1)
        let lower = Int(index.rounded(.down)), upper = Int(index.rounded(.up))
        if lower == upper { return sorted[lower] }
        return sorted[lower] + (sorted[upper] - sorted[lower]) * (index - Double(lower))
    }

    // MARK: 周末补觉分析（醒来日口径）

    public struct WeekendCatchUp: Equatable, Sendable {
        /// 近 8 周内工作日醒来（周一–周五）可用天数与日均分钟。
        public let weekdayDays: Int
        public let weekdayAverage: Int?
        /// 周末醒来（周六、周日）可用天数与日均分钟。
        public let weekendDays: Int
        public let weekendAverage: Int?
        /// 周末日均 − 工作日日均（分钟）；任一侧 <3 天为 nil。
        public let differenceMinutes: Int?
        /// 工作日相对目标的日均短缺（分钟）；未设目标或天数不足为 nil。
        public let weekdayShortfall: Int?
        public var summaryLine: String {
            guard let weekday = weekdayAverage, let weekend = weekendAverage,
                  let diff = differenceMinutes else {
                return "近 8 周工作日有记录 \(weekdayDays) 天、周末 \(weekendDays) 天，两边各满 3 天才比较补觉；没记录不等于没睡。"
            }
            let base = "近 8 周工作日醒来日均 \(weekday / 60) 小时 \(weekday % 60) 分（\(weekdayDays) 天），周末醒来日均 \(weekend / 60) 小时 \(weekend % 60) 分（\(weekendDays) 天）"
            if diff >= 30 {
                var line = base + "，周末多睡约 \(diff) 分钟。"
                if let shortfall = weekdayShortfall, shortfall > 0 {
                    line += "工作日日均离目标还差约 \(shortfall) 分钟，周末补觉补不回全部短缺，尽量把入睡提前分摊到平日。"
                }
                return line
            }
            if diff <= -30 {
                return base + "，周末反而少睡约 \(-diff) 分钟；若是轮班或早起安排，按自己的作息看即可。"
            }
            return base + "，周末与平日接近，作息比较一致。"
        }
    }

    /// 近 56 天（不含未来日、异常日与无记录日）；今天未睡完不进分母，
    /// 调用方传入的日汇总若含今天且为已醒来记录则按醒来日计入。
    public static func weekendCatchUp(days: [SleepHistoryDay], endingAt now: Date,
                                      targetMinutes: Int?,
                                      calendar: Calendar = .current) -> WeekendCatchUp {
        let today = calendar.startOfDay(for: now)
        guard let windowStart = calendar.date(byAdding: .day, value: -55, to: today) else {
            return WeekendCatchUp(weekdayDays: 0, weekdayAverage: nil,
                                  weekendDays: 0, weekendAverage: nil,
                                  differenceMinutes: nil, weekdayShortfall: nil)
        }
        var weekday: [Int] = [], weekend: [Int] = []
        for day in days where day.hasRecord && !day.isAnomalous && day.asleepMinutes > 0 {
            let date = calendar.startOfDay(for: day.date)
            guard date >= windowStart, date <= today else { continue }
            let weekdayNumber = calendar.component(.weekday, from: date) // 1=周日 7=周六
            if weekdayNumber == 1 || weekdayNumber == 7 {
                weekend.append(day.asleepMinutes)
            } else {
                weekday.append(day.asleepMinutes)
            }
        }
        func average(_ values: [Int]) -> Int? {
            values.isEmpty ? nil : values.reduce(0, +) / values.count
        }
        let weekdayAvg = average(weekday), weekendAvg = average(weekend)
        let enough = weekday.count >= 3 && weekend.count >= 3
        return WeekendCatchUp(
            weekdayDays: weekday.count,
            weekdayAverage: enough ? weekdayAvg : nil,
            weekendDays: weekend.count,
            weekendAverage: enough ? weekendAvg : nil,
            differenceMinutes: enough ? (weekendAvg ?? 0) - (weekdayAvg ?? 0) : nil,
            weekdayShortfall: (enough ? targetMinutes : nil).flatMap { target in
                weekdayAvg.map { max(0, target - $0) }
            })
    }
}
