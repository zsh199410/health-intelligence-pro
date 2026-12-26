import Foundation

/// Build 103 线A：今日页六期纯逻辑（步数年龄分布 + 能量季节趋势）。
/// 口径：步数与活动能量均为每日累计量，同日多点取最大值；
/// 步数年龄分布按记录距今天数分档报天数与日中位数，只说明
/// 记录新不新与各档水平；能量按最近五个自然季报日中位数，
/// 本季未过完不与整季直比记录天数，季节差多与天气、作息
/// 和佩戴有关，不代表活动够不够。无记录不填零、不等于
/// 没活动；只和自己的历史比，不打健康分、不作诊断。
public enum TodayDeepeningPhase6 {

    // MARK: - 步数年龄分布（按记录距今天数分档）

    public struct StepsAgeBand: Equatable, Sendable, Identifiable {
        public let label: String
        public let recordedDays: Int
        /// 占全部有记录天数的百分比（四舍五入）；无记录为 nil。
        public let sharePercent: Int?
        /// 该档日步数中位数；无记录为 nil，不填零。
        public let medianDailySteps: Double?
        public var id: String { label }
        public var lineText: String {
            guard recordedDays > 0, let medianDailySteps else {
                return "\(label)：没有步数记录"
            }
            var text = "\(label)：有记录 \(recordedDays) 天，日中位数 \(formatNumber(medianDailySteps)) 步"
            if let sharePercent {
                text += " · 占记录天数约 \(sharePercent)%"
            }
            return text
        }
    }

    public struct StepsAgeDistribution: Equatable, Sendable {
        /// 由新到旧四档：近 7 天 / 7–29 天前 / 30–89 天前 /
        /// 90 天及以上前（按自然日差分档，今天为 0 天前）。
        public let bands: [StepsAgeBand]
        public let totalRecordedDays: Int
        /// 最近一条记录距今天数；从无记录为 nil。
        public let daysSinceLatest: Int?
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 按记录年龄分档看步数水平分布；近 7 天与 90 天及以上前
    /// 两档各满 3 天才对照日中位数（差不足 500 步说基本接近）。
    /// 年龄只说明记录新不新，档间差不证明身体变化；页面只读
    /// 近 400 天，更早记录不在分布内。无记录不等于没活动。
    public static func stepsAgeDistribution(points: [TrendPoint],
                                            now: Date,
                                            calendar: Calendar)
        -> StepsAgeDistribution {
        let (byDay, future) = dailyMax(points: points, now: now,
                                       calendar: calendar)
        let todayStart = calendar.startOfDay(for: now)
        let aged: [(age: Int, value: Double)] = byDay.compactMap { day, value in
            guard let age = calendar.dateComponents([.day],
                                                    from: day,
                                                    to: todayStart).day,
                  age >= 0 else { return nil }
            return (age: age, value: value)
        }
        let definitions: [(label: String, range: ClosedRange<Int>?)] = [
            ("近 7 天", 0...6),
            ("7–29 天前", 7...29),
            ("30–89 天前", 30...89),
            ("90 天及以上前", nil),
        ]
        let total = aged.count
        let bands: [StepsAgeBand] = definitions.map { definition in
            let values = aged.filter { entry in
                if let range = definition.range {
                    return range.contains(entry.age)
                }
                return entry.age >= 90
            }.map { $0.value }
            return StepsAgeBand(
                label: definition.label,
                recordedDays: values.count,
                sharePercent: total > 0 && !values.isEmpty
                    ? Int((Double(values.count) / Double(total) * 100).rounded())
                    : nil,
                medianDailySteps: median(values.sorted()))
        }
        let daysSinceLatest = aged.map { $0.age }.min()

        let summary: String
        if total == 0 {
            var line = "步数年龄分布：暂无可读取的步数记录，算不出分布。没有记录不等于没活动，先确认手表同步与授权；页面只读近 400 天。"
            if future > 0 {
                line += "另有 \(future) 条记录时间在未来，未计入。"
            }
            summary = line
        } else {
            var line = "步数年龄分布：共 \(total) 天有记录"
            if let daysSinceLatest {
                line += daysSinceLatest == 0
                    ? "，最近一条是今天"
                    : "，最近一条在 \(daysSinceLatest) 天前"
            }
            let recent = bands[0]
            let oldest = bands[3]
            if recent.recordedDays >= 3, oldest.recordedDays >= 3,
               let recentMedian = recent.medianDailySteps,
               let oldestMedian = oldest.medianDailySteps {
                let diff = recentMedian - oldestMedian
                if abs(diff) < 500 {
                    line += "；近 7 天日中位数与 90 天及以上前基本接近（差 \(formatNumber(diff)) 步）"
                } else if diff > 0 {
                    line += "；近 7 天日中位数比 90 天及以上前高约 \(formatNumber(diff)) 步"
                } else {
                    line += "；近 7 天日中位数比 90 天及以上前低约 \(formatNumber(-diff)) 步"
                }
            } else {
                line += "；近 7 天与 90 天及以上前各满 3 天才对照，目前还不够"
            }
            line += "。年龄只说明记录新不新，档间差不证明身体变化；页面只读近 400 天，更早记录不在分布内，无记录不等于没活动。"
            if future > 0 {
                line += "另有 \(future) 条记录时间在未来，未计入。"
            }
            summary = line
        }
        return StepsAgeDistribution(bands: bands,
                                    totalRecordedDays: total,
                                    daysSinceLatest: daysSinceLatest,
                                    futureExcluded: future,
                                    summaryLine: summary)
    }

    // MARK: - 能量季节趋势（最近五个自然季）

    public struct EnergySeason: Equatable, Sendable, Identifiable {
        public let index: Int
        public let recordedDays: Int
        /// 该季日活动能量中位数（千卡）；无记录为 nil，不填零。
        public let medianDailyKcal: Double?
        public let isCurrentSeason: Bool
        public var id: Int { index }
        public var label: String { seasonLabel(index) }
        public var lineText: String {
            guard let medianDailyKcal else {
                return "\(label)：没有活动能量记录（不填零，也不等于没活动）"
            }
            return "\(label)\(isCurrentSeason ? "（本季至今）" : "")：日中位数 \(formatNumber(medianDailyKcal)) 千卡 · 有记录 \(recordedDays) 天"
        }
    }

    public struct EnergySeasonalTrend: Equatable, Sendable {
        /// 由旧到新，最后一季是本季（未过完）。
        public let seasons: [EnergySeason]
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 最近五个自然季（春 3–5 / 夏 6–8 / 秋 9–11 / 冬 12–2 月，
    /// 冬以起始 12 月年份命名，与五期同口径）逐季日活动能量
    /// 中位数；本季 vs 上一季、本季 vs 去年同季各满 7 天才比，
    /// 差不足 10% 说基本接近。页面只读近 400 天，更早季节
    /// 可能只有部分记录；没有记录不等于当时没活动。
    public static func energySeasonalTrend(points: [TrendPoint],
                                           now: Date,
                                           calendar: Calendar)
        -> EnergySeasonalTrend {
        let (byDay, future) = dailyMax(points: points, now: now,
                                       calendar: calendar)
        let currentIndex = seasonIndex(now, calendar: calendar)
        let seasons = (0..<5).map { offset -> EnergySeason in
            let index = currentIndex - 4 + offset
            let values = byDay.filter {
                seasonIndex($0.key, calendar: calendar) == index
            }.map { $0.value }
            return EnergySeason(index: index,
                                recordedDays: values.count,
                                medianDailyKcal: median(values.sorted()),
                                isCurrentSeason: offset == 4)
        }

        let summary: String
        if let current = seasons.last, current.recordedDays > 0,
           let currentMedian = current.medianDailyKcal {
            var line = "能量季节趋势：本季至今日中位数 \(formatNumber(currentMedian)) 千卡（\(current.recordedDays) 天有记录）"
            line += energyComparison(current: current,
                                     other: seasons.dropLast().last,
                                     name: "上一季")
            line += energyComparison(current: current,
                                     other: seasons.first,
                                     name: "去年同季")
            line += "。季节差多与天气、作息和佩戴有关，只看自己的走向，不代表活动够不够；本季未过完，记录天数不能与整季直接比，页面只读近 400 天、更早季节可能只有部分记录。"
            if future > 0 {
                line += "另有 \(future) 条记录时间在未来，未计入。"
            }
            summary = line
        } else {
            var line = "能量季节趋势：本季还没有可读取的活动能量记录，季节趋势无从对照。没有记录不等于没活动，只是没测或没同步；页面只读近 400 天。"
            if future > 0 {
                line += "另有 \(future) 条记录时间在未来，未计入。"
            }
            summary = line
        }
        return EnergySeasonalTrend(seasons: seasons,
                                   futureExcluded: future,
                                   summaryLine: summary)
    }

    private static func energyComparison(current: EnergySeason,
                                         other: EnergySeason?,
                                         name: String) -> String {
        guard let other, let currentMedian = current.medianDailyKcal,
              let otherMedian = other.medianDailyKcal, otherMedian > 0,
              current.recordedDays >= 7, other.recordedDays >= 7 else {
            return "；与\(name)比两边各满 7 天记录才对照，目前还不够"
        }
        let percent = Int(((currentMedian - otherMedian)
            / otherMedian * 100).rounded())
        if abs(percent) < 10 {
            return "；与\(name)比基本接近（差约 \(percent)%）"
        }
        return percent > 0
            ? "；与\(name)比高约 \(percent)%"
            : "；与\(name)比低约 \(-percent)%"
    }

    // MARK: - 内部

    /// 每日累计量取同日最大值；未来点单独计数，负值与非有限值不计。
    private static func dailyMax(points: [TrendPoint],
                                 now: Date,
                                 calendar: Calendar)
        -> (byDay: [Date: Double], futureExcluded: Int) {
        let todayStart = calendar.startOfDay(for: now)
        var byDay: [Date: Double] = [:]
        var future = 0
        for point in points where point.value.isFinite && point.value >= 0 {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day <= todayStart else { future += 1; continue }
            byDay[day] = max(byDay[day] ?? 0, point.value)
        }
        return (byDay, future)
    }

    /// 季节序号：春 3–5 / 夏 6–8 / 秋 9–11 / 冬 12–2
    /// （冬以起始 12 月年份命名，与五期同口径）。
    private static func seasonIndex(_ date: Date,
                                    calendar: Calendar) -> Int {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let season: Int
        let seasonYear: Int
        switch month {
        case 3...5: season = 0; seasonYear = year
        case 6...8: season = 1; seasonYear = year
        case 9...11: season = 2; seasonYear = year
        case 12: season = 3; seasonYear = year
        default: season = 3; seasonYear = year - 1
        }
        return seasonYear * 4 + season
    }

    private static func seasonLabel(_ index: Int) -> String {
        let year = index / 4
        switch index % 4 {
        case 0: return "\(year)年春（3–5月）"
        case 1: return "\(year)年夏（6–8月）"
        case 2: return "\(year)年秋（9–11月）"
        default: return "\(year)年冬（12–2月）"
        }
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
