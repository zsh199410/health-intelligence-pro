import Foundation

/// Build 81 线B：压力页深化二期（恢复债务计数 + 昼夜节律提示）。
///
/// 补的真实缺口：
/// - 恢复依据历史只报 14 天各态天数与当前连续偏负荷，看不出「欠账」
///   是否在累积：最长连续、距上次偏轻松多久、偏负荷占可判断日的比例。
/// - 日夜分布只报中位数差，没有把方向翻成节律提示（夜间静息是否更低、
///   HRV 是否更高、深夜是否还在活动）。
///
/// 口径不变：「恢复债务」只是天数计数的比喻说法，不是医学量表，
/// 不生成恢复分/压力分，不作诊断；节律提示只描述记录方向，
/// 样本不足明说暂不判断，无记录不等于节律正常。

// MARK: - 恢复债务（只数天数，不打分）

public enum RecoveryDebt {

    public enum Level: Equatable, Sendable {
        /// 可判断天数太少（< 5 天），暂不谈累积。
        case insufficient
        /// 连续偏负荷 ≥ 3 天，或偏负荷 ≥ 5 天且多于偏轻松。
        case accumulating
        /// 当前连续偏负荷 2 天，或偏负荷多于偏轻松。
        case watch
        /// 其余：偏负荷没有占上风。
        case balanced
    }

    public struct Result: Equatable, Sendable {
        public let level: Level
        /// 能判断一致性的天数（偏负荷+偏轻松+不一致+平常范围）。
        public let judgedDays: Int
        public let strainDays: Int
        public let easeDays: Int
        /// 偏负荷占可判断日的百分比（可判断为 0 时 nil）。
        public let strainSharePercent: Int?
        public let currentStrainStreak: Int
        /// 窗口内最长连续偏负荷（缺测/他态中断，不跨缺口拼接）。
        public let longestStrainStreak: Int
        /// 距最近一次信号一致偏轻松过了几天（今天偏轻松为 0；
        /// 窗口内从未偏轻松为 nil，明说窗口内没有）。
        public let daysSinceEase: Int?

        public var line: String {
            guard level != .insufficient else {
                return "恢复债务：最近能判断一致性的只有 \(judgedDays) 天（需至少 5 天），暂不谈累积；没判断出来不等于恢复得好。"
            }
            var text = "恢复债务（只数天数，不是恢复分）：可判断 \(judgedDays) 天里信号一致偏负荷 \(strainDays) 天"
            if let share = strainSharePercent { text += "（约占 \(share)%）" }
            text += "、一致偏轻松 \(easeDays) 天；最长连续偏负荷 \(longestStrainStreak) 天"
            if let since = daysSinceEase {
                text += since == 0 ? "，今天信号一致偏轻松" : "，距上次偏轻松已 \(since) 天"
            } else {
                text += "，窗口内还没有出现信号一致偏轻松的日子"
            }
            text += "。"
            switch level {
            case .accumulating:
                text += "偏负荷在累积，接下来尽量安排低强度、把觉补上；持续不适请咨询专业人员，这不是诊断。"
            case .watch:
                text += "偏负荷略占上风，留意安排强度与睡眠，别连续硬撑。"
            case .balanced:
                text += "偏负荷没有占上风，按现在的节奏走即可。"
            case .insufficient:
                break
            }
            return text
        }
    }

    public static func evaluate(history: RecoveryHistory.Result) -> Result {
        let judged = history.strainDays + history.easeDays
            + history.mixedDays + history.typicalDays
        var longest = 0
        var run = 0
        for day in history.days {
            if day.verdict == .consistentStrain {
                run += 1
                longest = max(longest, run)
            } else {
                run = 0
            }
        }
        var daysSinceEase: Int? = nil
        for (index, day) in history.days.reversed().enumerated() {
            if day.verdict == .consistentEase {
                daysSinceEase = index
                break
            }
        }
        let level: Level
        if judged < 5 {
            level = .insufficient
        } else if history.currentStrainStreak >= 3
            || (history.strainDays >= 5 && history.strainDays > history.easeDays) {
            level = .accumulating
        } else if history.currentStrainStreak >= 2
            || history.strainDays > history.easeDays {
            level = .watch
        } else {
            level = .balanced
        }
        return Result(
            level: level, judgedDays: judged,
            strainDays: history.strainDays, easeDays: history.easeDays,
            strainSharePercent: judged > 0
                ? Int((Double(history.strainDays) / Double(judged) * 100).rounded()) : nil,
            currentStrainStreak: history.currentStrainStreak,
            longestStrainStreak: longest,
            daysSinceEase: daysSinceEase)
    }
}

// MARK: - 昼夜节律提示（只描述方向，样本不足不判断）

public enum CircadianRhythmHint {

    public enum Pattern: Equatable, Sendable {
        /// 与常见节律方向一致（夜间静息心率更低 / HRV 更高）。
        case expected
        /// 方向相反。
        case reversed
        /// 日夜差很小（静息心率 < 2 次/分、HRV < 3 毫秒）。
        case flat
        /// 两侧样本不足，暂不判断。
        case insufficient
    }

    public struct Result: Equatable, Sendable {
        public let heartRatePattern: Pattern
        public let hrvPattern: Pattern
        /// 23–5 时活动时段数（步数 ≥ 100 或活动能量 ≥ 20 千卡，
        /// 与静息判定同一口径的反面；无活动记录的时段不算活动）。
        public let lateNightActiveHours: Int
        /// 23–5 时有活动记录（步数或能量任一有值）的时段数。
        public let lateNightRecordedHours: Int

        public var line: String {
            var parts: [String] = []
            switch heartRatePattern {
            case .expected:
                parts.append("夜间静息心率低于日间，方向与常见昼夜节律一致")
            case .reversed:
                parts.append("夜间静息心率反而高于日间，留意当晚睡眠与睡前状态")
            case .flat:
                parts.append("静息心率日夜差很小（不到 2 次/分），节律起伏不明显")
            case .insufficient:
                parts.append("静息心率日夜样本不足，节律方向暂不判断")
            }
            switch hrvPattern {
            case .expected:
                parts.append("夜间 HRV 高于日间，方向与常见节律一致")
            case .reversed:
                parts.append("夜间 HRV 反而低于日间，留意睡眠质量与晚间负荷")
            case .flat:
                parts.append("HRV 日夜差很小（不到 3 毫秒），起伏不明显")
            case .insufficient:
                parts.append("HRV 日夜样本不足，暂不判断")
            }
            if lateNightRecordedHours == 0 {
                parts.append("深夜（23–5 时）没有活动记录，不等于已经入睡")
            } else if lateNightActiveHours > 0 {
                parts.append("深夜（23–5 时）有 \(lateNightActiveHours) 个活动时段，睡前尽量把强度降下来")
            } else {
                parts.append("深夜（23–5 时）\(lateNightRecordedHours) 个有记录时段都安静")
            }
            return "昼夜节律提示：" + parts.joined(separator: "；")
                + "。只描述最近 24 小时记录的方向，不是节律诊断；单日方向相反也可能只是当晚状态。"
        }
    }

    /// 输入窗口由调用方决定（压力页为最近 24 小时）。
    public static func evaluate(hours: [StressHourInput],
                                calendar: Calendar = .current) -> Result {
        let dayNight = DayNightDistribution.evaluate(hours: hours, calendar: calendar)
        let heartRatePattern: Pattern
        if let diff = dayNight.heartRateDayMinusNight {
            if abs(diff) < 2 { heartRatePattern = .flat }
            else { heartRatePattern = diff > 0 ? .expected : .reversed }
        } else {
            heartRatePattern = .insufficient
        }
        let hrvPattern: Pattern
        if let diff = dayNight.hrvNightMinusDay {
            if abs(diff) < 3 { hrvPattern = .flat }
            else { hrvPattern = diff > 0 ? .expected : .reversed }
        } else {
            hrvPattern = .insufficient
        }
        var active = 0
        var recorded = 0
        for input in hours {
            let hour = calendar.component(.hour, from: input.hourStart)
            guard hour >= 23 || hour < 6 else { continue }
            guard input.steps != nil || input.activeEnergyKcal != nil else { continue }
            recorded += 1
            if (input.steps ?? 0) >= 100 || (input.activeEnergyKcal ?? 0) >= 20 {
                active += 1
            }
        }
        return Result(heartRatePattern: heartRatePattern, hrvPattern: hrvPattern,
                      lateNightActiveHours: active,
                      lateNightRecordedHours: recorded)
    }
}
