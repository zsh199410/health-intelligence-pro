import Foundation

/// Build 72 线B 数据分析深化：个人基线范围带 + 恢复依据构成 + 活动-睡眠关联。
///
/// 与既有 `BaselineAnalyzer`（最近一次采样 vs 此前日中位数中位数、±12% 方向）
/// 的区别：这里给的是「自己平常的范围」（此前日中位数的四分位区间
/// P25–P75），并说明最近一天落在范围的什么位置、连续几天在范围外。
/// 只整理实测，不编数、不生成综合分、不作诊断；缺数据明说缺什么。
public enum PersonalBaselineBand {

    /// 最近一天相对个人平常范围（P25–P75）的位置。
    public enum Position: String, Equatable, Sendable {
        case insufficient = "数据不足"
        case belowTypical = "低于平常范围"
        case withinTypical = "在平常范围内"
        case aboveTypical = "高于平常范围"
    }

    public struct Result: Equatable, Sendable {
        public let position: Position
        /// 最近一个有记录日的日中位数（不是最后一次采样，避免单次采样噪声）。
        public let currentValue: Double?
        /// 最近有记录日的起始时刻。
        public let currentDay: Date?
        /// 最近有记录日距今的自然日数（0 = 今天）。过期数据不冒充今天。
        public let currentAgeDays: Int?
        /// 基线日数（最近一天之前、窗口内的有记录日）。
        public let baselineDays: Int
        public let baselineMedian: Double?
        /// 平常范围下界（基线日中位数的第 25 百分位）。
        public let typicalLow: Double?
        /// 平常范围上界（基线日中位数的第 75 百分位）。
        public let typicalHigh: Double?
        /// 最近一天在基线日中的百分位（0–100）：基线日里不高于它的占比。
        public let percentileRank: Double?
        /// 含最近一天在内、连续自然日同侧落在平常范围外的天数。
        /// 在范围内或数据不足时为 0。缺测日会中断连续计数，不跨缺口拼接。
        public let consecutiveDaysOutside: Int

        public init(position: Position, currentValue: Double?, currentDay: Date?,
                    currentAgeDays: Int?, baselineDays: Int, baselineMedian: Double?,
                    typicalLow: Double?, typicalHigh: Double?,
                    percentileRank: Double?, consecutiveDaysOutside: Int) {
            self.position = position
            self.currentValue = currentValue
            self.currentDay = currentDay
            self.currentAgeDays = currentAgeDays
            self.baselineDays = baselineDays
            self.baselineMedian = baselineMedian
            self.typicalLow = typicalLow
            self.typicalHigh = typicalHigh
            self.percentileRank = percentileRank
            self.consecutiveDaysOutside = consecutiveDaysOutside
        }
    }

    /// 评估最近一天相对个人平常范围的位置。
    /// - 窗口默认 30 天，基线取最近一天之前的日中位数，需至少 7 天；
    ///   最近一天不进基线，避免自己和自己比（与 BaselineAnalyzer 一致）。
    /// - 非有限或非正值不纳入；缺测日不补零、不插值。
    /// - 四分位用线性插值（type 7，与常见统计口径一致），文案中明示构成。
    public static func evaluate(points: [TrendPoint], now: Date,
                                calendar: Calendar = .current,
                                windowDays: Int = 30,
                                minBaselineDays: Int = 7) -> Result {
        let series = BodyPanorama.dailySeries(points: points, now: now,
                                              calendar: calendar, windowDays: windowDays)
        guard let current = series.last else {
            return Result(position: .insufficient, currentValue: nil, currentDay: nil,
                          currentAgeDays: nil, baselineDays: 0, baselineMedian: nil,
                          typicalLow: nil, typicalHigh: nil, percentileRank: nil,
                          consecutiveDaysOutside: 0)
        }
        let today = calendar.startOfDay(for: now)
        let age = calendar.dateComponents([.day], from: current.recordedAt, to: today).day
        let baselineValues = series.dropLast().map(\.value)
        guard baselineValues.count >= minBaselineDays,
              let median = percentile(baselineValues, 0.5),
              let low = percentile(baselineValues, 0.25),
              let high = percentile(baselineValues, 0.75) else {
            return Result(position: .insufficient, currentValue: current.value,
                          currentDay: current.recordedAt, currentAgeDays: age,
                          baselineDays: baselineValues.count, baselineMedian: nil,
                          typicalLow: nil, typicalHigh: nil, percentileRank: nil,
                          consecutiveDaysOutside: 0)
        }
        let position: Position = current.value < low ? .belowTypical
            : (current.value > high ? .aboveTypical : .withinTypical)
        let notAbove = baselineValues.filter { $0 <= current.value }.count
        let rank = Double(notAbove) / Double(baselineValues.count) * 100
        return Result(position: position, currentValue: current.value,
                      currentDay: current.recordedAt, currentAgeDays: age,
                      baselineDays: baselineValues.count, baselineMedian: median,
                      typicalLow: low, typicalHigh: high, percentileRank: rank,
                      consecutiveDaysOutside: streak(series: series, low: low, high: high,
                                                      position: position, calendar: calendar))
    }

    /// 含最近一天、连续自然日同侧在范围外的天数。范围由基线（不含最近一天）
    /// 算出；紧邻的前几天本身在基线池里，这是「连续偏离」的描述口径，
    /// 不是独立检验，文案只报天数不下结论。
    private static func streak(series: [TrendPoint], low: Double, high: Double,
                               position: Position, calendar: Calendar) -> Int {
        guard position == .belowTypical || position == .aboveTypical else { return 0 }
        var count = 0
        var expectedDay: Date?
        for point in series.reversed() {
            if let expectedDay, point.recordedAt != expectedDay { break }
            let outside = position == .belowTypical ? point.value < low : point.value > high
            guard outside else { break }
            count += 1
            expectedDay = calendar.date(byAdding: .day, value: -1, to: point.recordedAt)
        }
        return count
    }

    /// 大白话一行：数值、平常范围、位置、百分位、连续天数与数据新鲜度。
    /// formatValue 供睡眠等特殊单位格式化（入参为原始数值）。
    public static func line(name: String, result: Result, unit: String,
                            decimals: Int = 0,
                            formatValue: ((Double) -> String)? = nil) -> String {
        let render: (Double) -> String = formatValue ?? { format($0, decimals: decimals) + " " + unit }
        guard let current = result.currentValue else {
            return "\(name)：近30天暂无记录，戴表同步后这里会给出与自己平常范围的对照。"
        }
        guard result.position != .insufficient,
              let low = result.typicalLow, let high = result.typicalHigh,
              let median = result.baselineMedian, let rank = result.percentileRank else {
            return "\(name)：最近一天 \(render(current))，此前基线需至少 7 天（现有 \(result.baselineDays) 天）才能给出平常范围，暂不判断位置。"
        }
        var text = "\(name)：最近一天 \(render(current))，自己平常范围 \(render(low))–\(render(high))"
            + "（此前 \(result.baselineDays) 天每日值的中间一半，中位数 \(render(median))），"
            + "\(result.position.rawValue)，高于此前 \(Int(rank.rounded()))% 的日子"
        if result.consecutiveDaysOutside >= 2 {
            text += "，已连续 \(result.consecutiveDaysOutside) 天在平常范围外"
        }
        text += "。"
        if let age = result.currentAgeDays, age >= 2 {
            text += "最近记录是 \(age) 天前，不代表今天。"
        }
        return text
    }

    /// 线性插值百分位（type 7）。空数组或非有限输入返回 nil。
    static func percentile(_ values: [Double], _ fraction: Double) -> Double? {
        let sorted = values.filter(\.isFinite).sorted()
        guard !sorted.isEmpty, fraction >= 0, fraction <= 1 else { return nil }
        if sorted.count == 1 { return sorted[0] }
        let rank = fraction * Double(sorted.count - 1)
        let lower = Int(rank.rounded(.down))
        let upper = min(lower + 1, sorted.count - 1)
        let weight = rank - Double(lower)
        return sorted[lower] * (1 - weight) + sorted[upper] * weight
    }

    private static func format(_ value: Double, decimals: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.roundingMode = .halfUp
        formatter.minimumFractionDigits = decimals
        formatter.maximumFractionDigits = decimals
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}

// MARK: - 恢复依据构成：三信号一致性（不生成恢复分）

/// HRV、静息心率、主睡眠三项各自相对个人平常范围的位置，
/// 以及它们指向是否一致。只报构成与一致性，不合成分数、不作诊断。
/// 方向口径：HRV 低于平常、静息心率高于平常、睡眠短于平常 → 往负荷偏高；
/// HRV 高于平常、静息心率低于平常 → 往相对轻松；
/// 睡眠长于平常只记中性（补觉或身体不适都可能，不单凭时长判轻松）。
public enum RecoveryComposition {

    public enum Push: String, Equatable, Sendable {
        case strain = "往负荷偏高"
        case ease = "往相对轻松"
        case neutral = "在平常范围内"
        case unknown = "依据不足"
    }

    public struct Factor: Equatable, Sendable {
        public let name: String
        public let push: Push
        public let detail: String

        public init(name: String, push: Push, detail: String) {
            self.name = name
            self.push = push
            self.detail = detail
        }
    }

    public enum Verdict: String, Equatable, Sendable {
        case insufficient = "依据不足"
        case allTypical = "都在平常范围内"
        case consistentStrain = "信号一致偏负荷"
        case consistentEase = "信号一致偏轻松"
        case mixed = "信号不一致"
    }

    public struct Result: Equatable, Sendable {
        public let verdict: Verdict
        public let factors: [Factor]
        /// 有明确方向（负荷/轻松）的信号数。
        public let directionalCount: Int
        /// 能判断位置（非依据不足）的信号数，含中性。
        public let judgedCount: Int

        public init(verdict: Verdict, factors: [Factor],
                    directionalCount: Int, judgedCount: Int) {
            self.verdict = verdict
            self.factors = factors
            self.directionalCount = directionalCount
            self.judgedCount = judgedCount
        }

        /// 结论一行：先说一致性，再说依据构成；依据不足明说缺几项。
        public var summaryLine: String {
            switch verdict {
            case .insufficient:
                return "恢复依据不足：三项里只有 \(judgedCount) 项能和自己的平常范围比（需至少 2 项），暂不判断一致性，也不生成恢复分。"
            case .allTypical:
                return "恢复依据：能判断的 \(judgedCount) 项都在自己平常范围内，没有哪项把结论往负荷或轻松推；不生成恢复分。"
            case .consistentStrain:
                return "恢复依据：\(directionalCount) 项信号一致往负荷偏高推（构成见下），今天安排强度时可参考；这不是恢复分，也不是诊断。"
            case .consistentEase:
                return "恢复依据：\(directionalCount) 项信号一致往相对轻松推（构成见下）；这不是恢复分，也不是诊断。"
            case .mixed:
                return "恢复依据：信号不一致，有往负荷偏高也有往相对轻松（构成见下），单看哪一项都不够；不生成恢复分。"
            }
        }
    }

    /// - sleepMinutes: 主睡眠分钟数，按醒来日归组（与 sleepHistory 口径一致）。
    public static func evaluate(hrvSDNN: [TrendPoint],
                                restingHeartRate: [TrendPoint],
                                sleepMinutes: [TrendPoint],
                                now: Date, calendar: Calendar = .current) -> Result {
        let hrv = PersonalBaselineBand.evaluate(points: hrvSDNN, now: now, calendar: calendar)
        let resting = PersonalBaselineBand.evaluate(points: restingHeartRate, now: now, calendar: calendar)
        let sleep = PersonalBaselineBand.evaluate(points: sleepMinutes, now: now, calendar: calendar)
        let factors = [
            factor(name: "HRV SDNN", band: hrv, unit: "毫秒",
                   belowPush: .strain, abovePush: .ease, formatValue: nil),
            factor(name: "静息心率", band: resting, unit: "次/分",
                   belowPush: .ease, abovePush: .strain, formatValue: nil),
            factor(name: "主睡眠", band: sleep, unit: "分钟",
                   belowPush: .strain, abovePush: .neutral,
                   formatValue: { hoursText($0) })
        ]
        let judged = factors.filter { $0.push != .unknown }.count
        let strain = factors.filter { $0.push == .strain }.count
        let ease = factors.filter { $0.push == .ease }.count
        let verdict: Verdict
        if judged < 2 {
            verdict = .insufficient
        } else if strain == 0 && ease == 0 {
            verdict = .allTypical
        } else if strain > 0 && ease > 0 {
            verdict = .mixed
        } else if strain > 0 {
            verdict = .consistentStrain
        } else {
            verdict = .consistentEase
        }
        return Result(verdict: verdict, factors: factors,
                      directionalCount: strain + ease, judgedCount: judged)
    }

    private static func factor(name: String, band: PersonalBaselineBand.Result,
                               unit: String, belowPush: Push, abovePush: Push,
                               formatValue: ((Double) -> String)?) -> Factor {
        let push: Push
        switch band.position {
        case .insufficient: push = .unknown
        case .withinTypical: push = .neutral
        case .belowTypical: push = belowPush
        case .aboveTypical: push = abovePush
        }
        var detail = PersonalBaselineBand.line(name: name, result: band, unit: unit,
                                               formatValue: formatValue)
        if name == "主睡眠", band.position == .aboveTypical {
            detail += "睡眠偏长只记中性，补觉或身体不适都可能，不单凭时长判轻松。"
        }
        return Factor(name: name, push: push, detail: detail)
    }

    private static func hoursText(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return "\(total / 60)小时\(total % 60)分钟"
    }
}

// MARK: - 活动与当晚睡眠关联（伴随关系，不作因果）

/// 白天步数与当晚主睡眠时长的配对关联。
/// 睡眠按醒来日归组，所以活动日 D 配对醒来日 D+1 的睡眠。
/// 用「步数高于自身中位数的日子 vs 不高于的日子」两组睡眠中位数对比，
/// 比相关系数更抗离群；样本不足明说，不判断。
public enum ActivitySleepAssociation {

    public struct Result: Equatable, Sendable {
        /// 成功配对的（活动日步数，当晚睡眠分钟）对数。
        public let pairCount: Int
        public let stepsMedian: Double?
        /// 步数偏高组当晚睡眠分钟中位数。
        public let sleepAfterActiveDays: Double?
        /// 步数偏低组当晚睡眠分钟中位数。
        public let sleepAfterQuietDays: Double?
        public let activeDayCount: Int
        public let quietDayCount: Int

        public init(pairCount: Int, stepsMedian: Double?,
                    sleepAfterActiveDays: Double?, sleepAfterQuietDays: Double?,
                    activeDayCount: Int, quietDayCount: Int) {
            self.pairCount = pairCount
            self.stepsMedian = stepsMedian
            self.sleepAfterActiveDays = sleepAfterActiveDays
            self.sleepAfterQuietDays = sleepAfterQuietDays
            self.activeDayCount = activeDayCount
            self.quietDayCount = quietDayCount
        }

        public var line: String {
            guard pairCount >= 8, let stepsMedian,
                  let active = sleepAfterActiveDays,
                  let quiet = sleepAfterQuietDays else {
                return "活动与当晚睡眠的关联样本不足（现有 \(pairCount) 对，需至少 8 对），暂不判断。"
            }
            let diff = Int((active - quiet).rounded())
            let head = "近30天 \(pairCount) 对记录：步数高于自己中位数（\(Int(stepsMedian.rounded())) 步）的 \(activeDayCount) 天，当晚睡眠中位数 \(hoursText(active))；"
                + "步数偏低的 \(quietDayCount) 天，当晚睡眠中位数 \(hoursText(quiet))"
            if abs(diff) < 15 {
                return head + "，两组相差不到 15 分钟，没看出明显关联（伴随关系，不代表因果）。"
            }
            return head + (diff > 0
                ? "，活动多的日子当晚往往睡得久约 \(diff) 分钟（伴随关系，不代表因果）。"
                : "，活动多的日子当晚反而睡得少约 \(-diff) 分钟（伴随关系，不代表因果）。")
        }

        private func hoursText(_ minutes: Double) -> String {
            let total = Int(minutes.rounded())
            return "\(total / 60)小时\(total % 60)分钟"
        }
    }

    /// - steps: 步数趋势点（仓库 trend 为每日总量单点；日内多点时按日中位数归组）。
    /// - sleepMinutes: 主睡眠分钟，按醒来日归组。
    public static func evaluate(steps: [TrendPoint], sleepMinutes: [TrendPoint],
                                now: Date, calendar: Calendar = .current) -> Result {
        let stepDays = BodyPanorama.dailySeries(points: steps, now: now,
                                                calendar: calendar, windowDays: 30)
        let sleepByDay = Dictionary(
            uniqueKeysWithValues: BodyPanorama.dailySeries(
                points: sleepMinutes, now: now, calendar: calendar, windowDays: 30)
                .map { ($0.recordedAt, $0.value) })
        var pairs: [(steps: Double, sleep: Double)] = []
        for day in stepDays {
            guard let wakeDay = calendar.date(byAdding: .day, value: 1, to: day.recordedAt),
                  let sleep = sleepByDay[wakeDay] else { continue }
            pairs.append((day.value, sleep))
        }
        guard pairs.count >= 8,
              let median = PersonalBaselineBand.percentile(pairs.map(\.steps), 0.5) else {
            return Result(pairCount: pairs.count, stepsMedian: nil,
                          sleepAfterActiveDays: nil, sleepAfterQuietDays: nil,
                          activeDayCount: 0, quietDayCount: 0)
        }
        let active = pairs.filter { $0.steps > median }
        let quiet = pairs.filter { $0.steps <= median }
        return Result(pairCount: pairs.count, stepsMedian: median,
                      sleepAfterActiveDays: PersonalBaselineBand.percentile(active.map(\.sleep), 0.5),
                      sleepAfterQuietDays: PersonalBaselineBand.percentile(quiet.map(\.sleep), 0.5),
                      activeDayCount: active.count, quietDayCount: quiet.count)
    }
}
