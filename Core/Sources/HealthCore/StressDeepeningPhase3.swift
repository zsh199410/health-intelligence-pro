import Foundation

/// Build 86 线B：压力页深化三期（负荷信号时段分布 + 恢复速度）。
///
/// 补的真实缺口：
/// - 日夜分布只分两段，看不出负荷信号在一天里哪个时段更集中；
///   这里按凌晨/上午/下午/晚上四段报静息时段心率与活动时段。
/// - 恢复债务只数累积天数，看不出「偏负荷之后通常几天缓过来」；
///   这里数每次偏负荷结束到回到偏轻松/平常范围的间隔天数。
///
/// 口径不变：时段分布只描述信号集中在哪个时段，不等于压力来源，
/// 更不代表因果；活动时段心率由活动可解释，不计入静息对照。
/// 恢复速度只数天数，不是恢复分；窗口内还没缓过来的单列，
/// 不拿未完成的一次冒充已恢复，无记录不等于恢复得快。

// MARK: - 负荷信号时段分布（最近 24 小时，只描述集中时段）

public enum StressPeriodDistribution {

    public struct Period: Equatable, Sendable {
        public let name: String
        /// 该时段静息小时数（步数与能量均有记录且步数 < 100、能量 < 20）。
        public let restingHours: Int
        /// 静息时段心率中位数（无静息记录为 nil，不补零）。
        public let restingHeartRateMedian: Double?
        /// 该时段活动小时数（步数 ≥ 100 或能量 ≥ 20，单列不混入静息）。
        public let activeHours: Int
        /// 步数或能量任一有记录的小时数。
        public let recordedHours: Int
    }

    public struct Result: Equatable, Sendable {
        /// 凌晨（0–5 时）/ 上午（6–11 时）/ 下午（12–17 时）/ 晚上（18–23 时）。
        public let periods: [Period]
        /// 静息时段 ≥ 2 个且中位数最高的时段名（样本不足为 nil）。
        public let peakPeriodName: String?
        public let peakMedian: Double?
        /// 最高与最低时段静息中位数差（可比时段 < 2 个为 nil）。
        public let peakMinusTrough: Double?
        /// 活动时段最多的时段名（全天无活动时段为 nil）。
        public let mostActivePeriodName: String?
        public let mostActiveHours: Int

        public var line: String {
            let described = periods.map { period -> String in
                guard let median = period.restingHeartRateMedian else {
                    return "\(period.name)无静息记录"
                }
                return "\(period.name)静息中位数 \(fmt(median)) 次/分（\(period.restingHours) 个静息时段）"
            }.joined(separator: "，")
            var text = "负荷信号时段（最近 24 小时）：\(described)。"
            if let peak = peakPeriodName, let median = peakMedian,
               let diff = peakMinusTrough {
                if diff >= 5 {
                    text += "静息心率在\(peak)相对更高（中位数 \(fmt(median)) 次/分，比最低时段高约 \(fmt(diff)) 次/分），负荷信号相对集中在这个时段；这只是信号出现的时间，不等于压力来源，也不代表因果。"
                } else {
                    text += "各时段静息心率相差不到 5 次/分，没看出明显集中的时段。"
                }
            } else {
                text += "静息时段太少（每段需至少 2 个），暂不判断信号集中在哪个时段；无静息记录不等于那个时段没有负荷。"
            }
            if let active = mostActivePeriodName {
                text += "活动时段最多在\(active)（\(mostActiveHours) 个时段），活动时心率升高由活动可解释，已单列、不计入静息对照。"
            } else {
                text += "最近 24 小时没有记录到活动时段（步数 ≥ 100 或能量 ≥ 20 千卡），没记录不等于没有活动。"
            }
            return text
        }

        private func fmt(_ value: Double) -> String {
            String(format: "%.0f", value)
        }
    }

    /// 输入窗口由调用方决定（压力页为最近 24 小时）。
    public static func evaluate(hours: [StressHourInput],
                                calendar: Calendar = .current) -> Result {
        let names = ["凌晨", "上午", "下午", "晚上"]
        func periodIndex(_ hour: Int) -> Int {
            switch hour {
            case 0...5: return 0
            case 6...11: return 1
            case 12...17: return 2
            default: return 3
            }
        }
        var restingRates: [[Double]] = [[], [], [], []]
        var activeCounts = [0, 0, 0, 0]
        var recordedCounts = [0, 0, 0, 0]
        for input in hours {
            let index = periodIndex(calendar.component(.hour, from: input.hourStart))
            guard input.steps != nil || input.activeEnergyKcal != nil else { continue }
            recordedCounts[index] += 1
            let isActive = (input.steps ?? 0) >= 100
                || (input.activeEnergyKcal ?? 0) >= 20
            if isActive {
                activeCounts[index] += 1
            } else if let steps = input.steps, let energy = input.activeEnergyKcal,
                      steps < 100, energy < 20,
                      let rate = input.heartRateMedian, rate.isFinite, rate > 0 {
                restingRates[index].append(rate)
            }
        }
        let periods = (0..<4).map { index in
            Period(name: names[index],
                   restingHours: restingRates[index].count,
                   restingHeartRateMedian: StressAnalysis.median(restingRates[index]),
                   activeHours: activeCounts[index],
                   recordedHours: recordedCounts[index])
        }
        let comparable = periods.filter {
            $0.restingHours >= 2 && $0.restingHeartRateMedian != nil
        }
        var peakName: String? = nil
        var peakMedian: Double? = nil
        var spread: Double? = nil
        if comparable.count >= 2,
           let peak = comparable.max(by: {
               ($0.restingHeartRateMedian ?? 0) < ($1.restingHeartRateMedian ?? 0)
           }),
           let trough = comparable.min(by: {
               ($0.restingHeartRateMedian ?? 0) < ($1.restingHeartRateMedian ?? 0)
           }) {
            peakName = peak.name
            peakMedian = peak.restingHeartRateMedian
            spread = (peak.restingHeartRateMedian ?? 0)
                - (trough.restingHeartRateMedian ?? 0)
        }
        let mostActive = periods.max(by: { $0.activeHours < $1.activeHours })
        return Result(
            periods: periods,
            peakPeriodName: peakName, peakMedian: peakMedian,
            peakMinusTrough: spread,
            mostActivePeriodName: (mostActive?.activeHours ?? 0) > 0
                ? mostActive?.name : nil,
            mostActiveHours: mostActive?.activeHours ?? 0)
    }
}

// MARK: - 恢复速度（只数天数，未完成单列）

public enum RecoverySpeed {

    public struct Result: Equatable, Sendable {
        /// 窗口内偏负荷段数（连续偏负荷算一段）。
        public let strainEpisodes: Int
        /// 已缓过来的段数（其后出现偏轻松或平常范围日）。
        public let recoveredEpisodes: Int
        /// 每段从最后偏负荷日到首个偏轻松/平常日的日历天数（旧→新）。
        public let recoveryLags: [Int]
        /// 恢复间隔中位数（已恢复 ≥ 2 段才给，单段只报那一次）。
        public let medianLagDays: Double?
        /// 窗口末尾仍在偏负荷或其后尚无偏轻松/平常日的段数。
        public let pendingEpisodes: Int
        /// 当前连续偏负荷天数（沿用恢复历史口径）。
        public let currentStrainStreak: Int

        public var line: String {
            guard strainEpisodes > 0 else {
                return "恢复速度：最近 \(windowDaysText)没有出现信号一致偏负荷的日子，谈不上恢复快慢；没有偏负荷记录不等于恢复能力好，缺测的日子也不算缓过来了。"
            }
            var text = "恢复速度（只数天数，不是恢复分）：最近 \(windowDaysText)有 \(strainEpisodes) 段偏负荷"
            if recoveredEpisodes > 0 {
                let lags = recoveryLags.map { "\($0) 天" }.joined(separator: "、")
                text += "，其中 \(recoveredEpisodes) 段已回到偏轻松或平常范围，间隔分别为 \(lags)"
                if let median = medianLagDays {
                    text += "，中位数约 \(fmt(median)) 天"
                } else {
                    text += "（只有一段已恢复，先不算中位数）"
                }
            } else {
                text += "，还没有一段在窗口内回到偏轻松或平常范围"
            }
            text += "。"
            if pendingEpisodes > 0 {
                text += "另有 \(pendingEpisodes) 段还没缓过来"
                if currentStrainStreak >= 2 {
                    text += "，当前已连续偏负荷 \(currentStrainStreak) 天，尽量安排低强度、把觉补上"
                }
                text += "；持续不适请咨询专业人员，这不是诊断。"
            } else if recoveredEpisodes > 0 {
                text += "间隔里混有不一致或缺测日时，天数按日历算、不假装逐日都有判断。"
            }
            return text
        }

        /// 窗口天数由调用方以 days 注入展示，默认与恢复历史一致。
        public var windowDays: Int = 14
        private var windowDaysText: String { "\(windowDays) 天" }

        private func fmt(_ value: Double) -> String {
            value == value.rounded()
                ? String(format: "%.0f", value)
                : String(format: "%.1f", value)
        }
    }

    /// 偏负荷段结束后，找其后首个偏轻松/平常日；间隔按日历天数，
    /// 中间的不一致/依据不足/无记录日不中断计数、也不冒充已恢复。
    /// 窗口内找不到的段记为未缓过来，不进中位数。
    public static func evaluate(history: RecoveryHistory.Result) -> Result {
        var lags: [Int] = []
        var episodes = 0
        var pending = 0
        var index = 0
        let days = history.days
        while index < days.count {
            guard days[index].verdict == .consistentStrain else {
                index += 1
                continue
            }
            episodes += 1
            var lastStrain = index
            while lastStrain + 1 < days.count,
                  days[lastStrain + 1].verdict == .consistentStrain {
                lastStrain += 1
            }
            var recoveredAt: Int? = nil
            var cursor = lastStrain + 1
            while cursor < days.count {
                if days[cursor].verdict == .consistentEase
                    || days[cursor].verdict == .allTypical {
                    recoveredAt = cursor
                    break
                }
                if days[cursor].verdict == .consistentStrain { break }
                cursor += 1
            }
            if let recoveredAt {
                lags.append(recoveredAt - lastStrain)
                index = recoveredAt + 1
            } else {
                pending += 1
                index = lastStrain + 1
            }
        }
        var result = Result(
            strainEpisodes: episodes,
            recoveredEpisodes: lags.count,
            recoveryLags: lags,
            medianLagDays: lags.count >= 2
                ? StressAnalysis.median(lags.map { Double($0) }) : nil,
            pendingEpisodes: pending,
            currentStrainStreak: history.currentStrainStreak)
        result.windowDays = days.count
        return result
    }
}
