import Foundation

/// 睡眠页对标深化（原创实现）：阶段占比、睡眠债、参考构成、
/// 生命体征个人范围、睡眠月历。全部纯函数，只算已有记录，
/// 缺失不补零、不推断；参考分是本 App 的构成说明，不是苹果评分，
/// 更不是医学结论。
public enum SleepInsights {

    // MARK: 阶段占比与参考均值差

    public struct StageShare: Equatable, Sendable, Identifiable {
        public let stage: SleepStage
        public let minutes: Int
        /// 占总睡眠（不含清醒）的比例 0...1；清醒为占在床时间比例。
        public let share: Double
        /// 常见成人参考区间（占总睡眠），仅作对照，不是判定标准。
        public let referenceLow: Double?
        public let referenceHigh: Double?
        public var id: String { stage.rawValue }
        /// 与参考区间中点的差（百分点）；无参考区间为 nil。
        public var deltaPoints: Double? {
            guard let low = referenceLow, let high = referenceHigh else { return nil }
            return (share - (low + high) / 2) * 100
        }
        public var shareText: String { String(format: "%.0f%%", share * 100) }
        public var deltaText: String? {
            guard let delta = deltaPoints else { return nil }
            if abs(delta) < 0.5 { return "与参考中点接近" }
            return delta > 0
                ? String(format: "比参考中点高 %.0f 个百分点", delta)
                : String(format: "比参考中点低 %.0f 个百分点", -delta)
        }
    }

    /// 参考构成（常见成人整夜占比范围，公开睡眠医学常识区间）：
    /// 深睡约 13%–23%、快速眼动约 20%–25%、核心为其余主体。
    /// 个体差异很大，这里只作对照展示，不作好坏判定。
    public static func stageShares(summary: SleepSummary) -> [StageShare] {
        let asleep = max(1, summary.totalAsleepMinutes)
        let inBed = max(1, summary.totalAsleepMinutes + summary.minutesAwake)
        let reference: [SleepStage: (Double, Double)] = [
            .deep: (0.13, 0.23), .rem: (0.20, 0.25), .core: (0.50, 0.65)
        ]
        return [SleepStage.deep, .rem, .core, .unspecified, .awake].map { stage in
            let minutes = summary.minutesByStage[stage] ?? 0
            let base = stage == .awake ? inBed : asleep
            return StageShare(stage: stage, minutes: minutes,
                              share: Double(minutes) / Double(base),
                              referenceLow: reference[stage]?.0,
                              referenceHigh: reference[stage]?.1)
        }
    }

    // MARK: 睡眠债与今晚建议

    public struct SleepDebt: Equatable, Sendable {
        public let recordedDays: Int
        public let debtMinutes: Int
        public let surplusMinutes: Int
        /// 今晚建议睡眠时长 = 目标 + 最多补 60 分钟的债，不一次补完。
        public let tonightSuggestedMinutes: Int
        public var summaryLine: String {
            if recordedDays == 0 { return "暂无可计算的睡眠记录，无法估算睡眠债。" }
            if debtMinutes == 0 {
                return "近 \(recordedDays) 个有记录的日子没有累计短缺，今晚按目标睡即可。"
            }
            return "近 \(recordedDays) 个有记录的日子累计短缺 \(debtMinutes) 分钟；今晚建议睡约 \(tonightSuggestedMinutes / 60) 小时 \(tonightSuggestedMinutes % 60) 分钟，分几天慢慢补，不要一次睡太久。"
        }
    }

    public static func sleepDebt(days: [SleepHistoryDay], targetMinutes: Int) -> SleepDebt {
        let usable = days.filter { $0.hasRecord && !$0.isAnomalous }
        var debt = 0, surplus = 0
        for day in usable {
            if day.asleepMinutes < targetMinutes { debt += targetMinutes - day.asleepMinutes }
            else { surplus += day.asleepMinutes - targetMinutes }
        }
        let tonight = targetMinutes + min(debt, 60)
        return SleepDebt(recordedDays: usable.count, debtMinutes: debt,
                         surplusMinutes: surplus, tonightSuggestedMinutes: tonight)
    }

    // MARK: 参考分（构成与上限明示）

    public struct ReferenceScore: Equatable, Sendable {
        public let durationPoints: Int      // 上限 40
        public let regularityPoints: Int    // 上限 30
        public let compositionPoints: Int   // 上限 30
        public var total: Int { durationPoints + regularityPoints + compositionPoints }
        public var compositionLine: String {
            "本 App 参考分 \(total)/100 = 时长 \(durationPoints)/40 + 规律 \(regularityPoints)/30 + 阶段构成 \(compositionPoints)/30。不是苹果的睡眠评分，也不作医学判定。"
        }
    }

    /// - regularityChangeMinutes: 入睡/醒来变动中位数的较大者；nil 时规律分按缺失计 0 并由文案说明。
    public static func referenceScore(summary: SleepSummary, targetMinutes: Int,
                                      regularityChangeMinutes: Double?) -> ReferenceScore {
        let ratio = targetMinutes > 0
            ? Double(summary.totalAsleepMinutes) / Double(targetMinutes) : 0
        let duration = Int((min(ratio, 1) * 40).rounded())
        let regularity: Int
        if let change = regularityChangeMinutes {
            regularity = change <= 30 ? 30 : change <= 60 ? 22 : change <= 90 ? 14 : 6
        } else { regularity = 0 }
        let shares = stageShares(summary: summary)
        var composition = 30
        for row in shares {
            guard let low = row.referenceLow, let high = row.referenceHigh else { continue }
            if row.share < low { composition -= min(10, Int(((low - row.share) * 100).rounded())) }
            if row.share > high { composition -= min(10, Int(((row.share - high) * 100).rounded())) }
        }
        return ReferenceScore(durationPoints: duration, regularityPoints: regularity,
                              compositionPoints: max(0, composition))
    }

    // MARK: 生命体征对比个人范围

    public enum RangeStatus: String, Sendable {
        case within = "在个人常见范围内"
        case above = "高于个人常见范围"
        case below = "低于个人常见范围"
        case insufficient = "记录不足，暂不比较"
    }

    public struct VitalsComparison: Equatable, Sendable {
        public let status: RangeStatus
        public let personalLow: Double?
        public let personalHigh: Double?
        public let sampleDays: Int
    }

    /// 个人范围取近 30 天日值的 10%–90% 分位；少于 7 天不比较。
    public static func vitalsComparison(current: Double, history: [Double]) -> VitalsComparison {
        let values = history.filter { $0.isFinite }.sorted()
        guard values.count >= 7, current.isFinite else {
            return VitalsComparison(status: .insufficient, personalLow: nil,
                                    personalHigh: nil, sampleDays: values.count)
        }
        func percentile(_ p: Double) -> Double {
            let index = p * Double(values.count - 1)
            let lower = Int(index.rounded(.down)), upper = Int(index.rounded(.up))
            if lower == upper { return values[lower] }
            return values[lower] + (values[upper] - values[lower]) * (index - Double(lower))
        }
        let low = percentile(0.1), high = percentile(0.9)
        let status: RangeStatus = current < low ? .below : current > high ? .above : .within
        return VitalsComparison(status: status, personalLow: low,
                                personalHigh: high, sampleDays: values.count)
    }

    // MARK: 睡眠月历

    public struct CalendarCell: Equatable, Sendable, Identifiable {
        public let date: Date?
        public let asleepMinutes: Int?
        public let isAnomalous: Bool
        public var id: String { date.map { "\($0.timeIntervalSince1970)" } ?? "blank-\(UUID().uuidString)" }
    }

    /// 某月日历格（周一开头）；无记录日 asleepMinutes 为 nil，不显示 0。
    public static func monthCells(monthContaining date: Date, days: [SleepHistoryDay],
                                  calendar: Calendar = .current) -> [CalendarCell] {
        guard let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: date)),
              let range = calendar.range(of: .day, in: .month, for: monthStart) else { return [] }
        let byDay = Dictionary(uniqueKeysWithValues: days.map {
            (calendar.startOfDay(for: $0.date), $0)
        })
        // 周一=1 ... 周日=7 的偏移
        let weekday = calendar.component(.weekday, from: monthStart) // 1=周日
        let leadingBlanks = (weekday + 5) % 7
        var cells: [CalendarCell] = Array(repeating: CalendarCell(date: nil, asleepMinutes: nil, isAnomalous: false),
                                          count: leadingBlanks)
        for day in range {
            guard let cellDate = calendar.date(byAdding: .day, value: day - 1, to: monthStart) else { continue }
            let record = byDay[calendar.startOfDay(for: cellDate)]
            cells.append(CalendarCell(date: cellDate,
                                      asleepMinutes: (record?.hasRecord == true) ? record?.asleepMinutes : nil,
                                      isAnomalous: record?.isAnomalous ?? false))
        }
        return cells
    }
}
