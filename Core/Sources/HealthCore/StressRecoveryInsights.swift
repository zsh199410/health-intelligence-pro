import Foundation

/// Build 75 线A 预备：压力日夜分布 + HRV 周趋势与睡眠关联 + 恢复依据历史。
///
/// 补的真实缺口：
/// - 既有时段分布只有最近 24 小时四段心率中位数，活动时段心率混在里面，
///   且 HRV 时段中位数算了却没展示；这里按日/夜分开，心率只取静息时段。
/// - HRV 只有日级中位数与星期中位数，没有「这一周比上一周」的周趋势，
///   也没有与当晚睡眠的配对（既有关联是步数→睡眠、睡眠→次日静息心率）。
/// - 恢复依据只有当天快照，看不出最近两周哪几天信号一致偏负荷。
///
/// 口径不变：只整理实测，缺数据不补零、不插值，不生成压力/恢复分数，
/// 不作诊断；关联只报伴随关系，不代表因果。

// MARK: - 日夜分布（心率只取静息时段，活动不冒充压力）

public enum DayNightDistribution {

    public struct Result: Equatable, Sendable {
        /// 夜间（23–5 时）静息时段心率中位数与时段数。
        public let nightRestingHeartRate: Double?
        public let nightRestingHours: Int
        /// 日间（6–22 时）静息时段心率中位数与时段数。
        public let dayRestingHeartRate: Double?
        public let dayRestingHours: Int
        /// 夜间 / 日间有 HRV 记录时段的中位数与时段数（不限静息：
        /// HRV 采样多在睡眠与静息时，活动时段本就少有记录）。
        public let nightHRV: Double?
        public let nightHRVHours: Int
        public let dayHRV: Double?
        public let dayHRVHours: Int
        /// 日间静息心率减夜间（两侧各至少 3 个时段才给，否则 nil）。
        public let heartRateDayMinusNight: Double?
        /// 夜间 HRV 减日间（两侧各至少 3 个时段才给，否则 nil）。
        public let hrvNightMinusDay: Double?

        public var line: String {
            var parts: [String] = []
            if let night = nightRestingHeartRate, let day = dayRestingHeartRate,
               let diff = heartRateDayMinusNight {
                parts.append("静息时段心率：夜间中位数 \(fmt(night)) 次/分（\(nightRestingHours) 个时段），"
                    + "日间 \(fmt(day)) 次/分（\(dayRestingHours) 个时段），日间比夜间\(diff >= 0 ? "高" : "低") \(fmt(abs(diff))) 次/分")
            } else {
                parts.append("静息时段心率日夜对照样本不足（夜间 \(nightRestingHours) 个、日间 \(dayRestingHours) 个静息时段，各需至少 3 个），暂不比较")
            }
            if let night = nightHRV, let day = dayHRV, let diff = hrvNightMinusDay {
                parts.append("HRV：夜间中位数 \(fmt(night)) 毫秒（\(nightHRVHours) 个时段），"
                    + "日间 \(fmt(day)) 毫秒（\(dayHRVHours) 个时段），夜间比日间\(diff >= 0 ? "高" : "低") \(fmt(abs(diff))) 毫秒")
            } else {
                parts.append("HRV 日夜对照样本不足（夜间 \(nightHRVHours) 个、日间 \(dayHRVHours) 个时段，各需至少 3 个），暂不比较")
            }
            return parts.joined(separator: "；")
                + "。心率只取静息时段（步数与活动能量均有记录且步数少于 100、能量少于 20 千卡），活动时段不计入；无记录时段不补零。"
        }

        private func fmt(_ value: Double) -> String {
            String(format: "%.0f", value)
        }
    }

    /// 夜间定义 23:00–05:59，日间 06:00–22:59（按时段起始小时）。
    /// 输入窗口由调用方决定（压力页为最近 24 小时）。
    public static func evaluate(hours: [StressHourInput],
                                calendar: Calendar = .current) -> Result {
        func isNight(_ input: StressHourInput) -> Bool {
            let hour = calendar.component(.hour, from: input.hourStart)
            return hour >= 23 || hour < 6
        }
        func isResting(_ input: StressHourInput) -> Bool {
            guard let steps = input.steps, let energy = input.activeEnergyKcal else {
                return false
            }
            return steps < 100 && energy < 20
        }
        let nightResting = hours.filter { isNight($0) && isResting($0) }
            .compactMap(\.heartRateMedian).filter { $0.isFinite && $0 > 0 }
        let dayResting = hours.filter { !isNight($0) && isResting($0) }
            .compactMap(\.heartRateMedian).filter { $0.isFinite && $0 > 0 }
        let nightHRV = hours.filter { isNight($0) }
            .compactMap(\.hrvMedian).filter { $0.isFinite && $0 > 0 }
        let dayHRV = hours.filter { !isNight($0) }
            .compactMap(\.hrvMedian).filter { $0.isFinite && $0 > 0 }
        let nightHR = StressAnalysis.median(nightResting)
        let dayHR = StressAnalysis.median(dayResting)
        let nightH = StressAnalysis.median(nightHRV)
        let dayH = StressAnalysis.median(dayHRV)
        return Result(
            nightRestingHeartRate: nightHR, nightRestingHours: nightResting.count,
            dayRestingHeartRate: dayHR, dayRestingHours: dayResting.count,
            nightHRV: nightH, nightHRVHours: nightHRV.count,
            dayHRV: dayH, dayHRVHours: dayHRV.count,
            heartRateDayMinusNight: (nightResting.count >= 3 && dayResting.count >= 3
                && dayHR != nil && nightHR != nil) ? (dayHR ?? 0) - (nightHR ?? 0) : nil,
            hrvNightMinusDay: (nightHRV.count >= 3 && dayHRV.count >= 3
                && nightH != nil && dayH != nil) ? (nightH ?? 0) - (dayH ?? 0) : nil)
    }
}

// MARK: - HRV 周趋势与当晚睡眠关联

public enum HRVWeeklyTrend {

    public struct Week: Equatable, Sendable {
        /// 0 = 最近 7 天，1 = 再往前 7 天，依此类推。
        public let index: Int
        public let median: Double?
        public let recordedDays: Int
    }

    public struct Result: Equatable, Sendable {
        /// 最近 4 个 7 天窗口（新→旧）。
        public let weeks: [Week]
        /// 最近 7 天中位数相对此前 7 天的变化百分比（两侧各至少 3 天才给）。
        public let recentVsPriorPercent: Double?
        /// 睡眠-HRV 配对数（醒来日睡眠配同日 HRV 日中位数，近 30 天）。
        public let sleepPairCount: Int
        public let sleepMedianMinutes: Double?
        /// 睡得久组（高于睡眠中位数）同日 HRV 中位数。
        public let hrvAfterLongerSleep: Double?
        public let hrvAfterShorterSleep: Double?
        public let longerSleepDays: Int
        public let shorterSleepDays: Int

        public var trendLine: String {
            let described = weeks.map { week -> String in
                let label = week.index == 0 ? "最近7天" : "往前第\(week.index + 1)周"
                guard let median = week.median else { return "\(label)无记录" }
                return "\(label)中位数 \(fmt(median)) 毫秒（\(week.recordedDays) 天）"
            }.joined(separator: "，")
            guard let change = recentVsPriorPercent else {
                return "HRV 周趋势：\(described)。最近两周各需至少 3 天记录才能比较变化，暂不判断升降。"
            }
            let percent = Int((change * 100).rounded())
            if abs(percent) < 5 {
                return "HRV 周趋势：\(described)。最近7天与此前7天相差不到 5%，大致持平。"
            }
            return "HRV 周趋势：\(described)。最近7天比此前7天\(percent > 0 ? "高" : "低")约 \(abs(percent))%。"
        }

        public var sleepLine: String {
            guard sleepPairCount >= 8, let sleepMedian = sleepMedianMinutes,
                  let longer = hrvAfterLongerSleep,
                  let shorter = hrvAfterShorterSleep else {
                return "睡眠与 HRV 的关联样本不足（现有 \(sleepPairCount) 对，需至少 8 对），暂不判断。"
            }
            let diff = Int((longer - shorter).rounded())
            let head = "近30天 \(sleepPairCount) 对记录：睡得久于自己中位数（\(hoursText(sleepMedian))）的 \(longerSleepDays) 天，"
                + "同日 HRV 中位数 \(fmt(longer)) 毫秒；睡得短的 \(shorterSleepDays) 天，HRV 中位数 \(fmt(shorter)) 毫秒"
            if abs(diff) < 3 {
                return head + "，两组相差不到 3 毫秒，没看出明显关联（伴随关系，不代表因果）。"
            }
            return head + (diff > 0
                ? "，睡得久的日子 HRV 往往高约 \(diff) 毫秒（伴随关系，不代表因果）。"
                : "，睡得久的日子 HRV 反而低约 \(-diff) 毫秒（伴随关系，不代表因果）。")
        }

        private func fmt(_ value: Double) -> String { String(format: "%.0f", value) }

        private func hoursText(_ minutes: Double) -> String {
            let total = Int(minutes.rounded())
            return "\(total / 60)小时\(total % 60)分钟"
        }
    }

    /// - sleepMinutes: 主睡眠分钟，按醒来日归组；与同日 HRV 日中位数配对
    ///   （HRV 采样多在当晚睡眠与清晨，同日口径最贴近那一夜）。
    public static func evaluate(hrv: [TrendPoint], sleepMinutes: [TrendPoint],
                                now: Date, calendar: Calendar = .current) -> Result {
        let today = calendar.startOfDay(for: now)
        let hrvDays = BodyPanorama.dailySeries(points: hrv, now: now,
                                               calendar: calendar, windowDays: 35)
        let weeks: [Week] = (0..<4).map { index in
            let end = calendar.date(byAdding: .day, value: -7 * index, to: today) ?? today
            let start = calendar.date(byAdding: .day, value: -6, to: end) ?? end
            let values = hrvDays.filter { $0.recordedAt >= start && $0.recordedAt <= end }
                .map(\.value)
            return Week(index: index, median: StressAnalysis.median(values),
                        recordedDays: values.count)
        }
        var change: Double? = nil
        if weeks.count >= 2, weeks[0].recordedDays >= 3, weeks[1].recordedDays >= 3,
           let recent = weeks[0].median, let prior = weeks[1].median, prior > 0 {
            change = (recent - prior) / prior
        }

        let hrvByDay = Dictionary(uniqueKeysWithValues: hrvDays.map { ($0.recordedAt, $0.value) })
        let sleepDays = BodyPanorama.dailySeries(points: sleepMinutes, now: now,
                                                 calendar: calendar, windowDays: 30)
        var pairs: [(sleep: Double, hrv: Double)] = []
        for day in sleepDays {
            guard let value = hrvByDay[day.recordedAt] else { continue }
            pairs.append((day.value, value))
        }
        guard pairs.count >= 8,
              let sleepMedian = StressAnalysis.median(pairs.map(\.sleep)) else {
            return Result(weeks: weeks, recentVsPriorPercent: change,
                          sleepPairCount: pairs.count, sleepMedianMinutes: nil,
                          hrvAfterLongerSleep: nil, hrvAfterShorterSleep: nil,
                          longerSleepDays: 0, shorterSleepDays: 0)
        }
        let longer = pairs.filter { $0.sleep > sleepMedian }
        let shorter = pairs.filter { $0.sleep <= sleepMedian }
        return Result(weeks: weeks, recentVsPriorPercent: change,
                      sleepPairCount: pairs.count, sleepMedianMinutes: sleepMedian,
                      hrvAfterLongerSleep: StressAnalysis.median(longer.map(\.hrv)),
                      hrvAfterShorterSleep: StressAnalysis.median(shorter.map(\.hrv)),
                      longerSleepDays: longer.count, shorterSleepDays: shorter.count)
    }
}

// MARK: - 恢复依据历史（最近 14 天逐日一致性，不生成分数）

public enum RecoveryHistory {

    public struct Day: Equatable, Sendable {
        public let date: Date
        /// 当天三项全无记录时为 nil（明说无记录，不拿前一天冒充）。
        public let verdict: RecoveryComposition.Verdict?
        public let judgedCount: Int
    }

    public struct Result: Equatable, Sendable {
        /// 旧→新，最近 `days` 个自然日。
        public let days: [Day]
        public let strainDays: Int
        public let easeDays: Int
        public let mixedDays: Int
        public let typicalDays: Int
        public let insufficientDays: Int
        public let noRecordDays: Int
        /// 含最近一天在内、连续自然日信号一致偏负荷的天数（缺测/他态中断）。
        public let currentStrainStreak: Int

        public var line: String {
            let judged = strainDays + easeDays + mixedDays + typicalDays
            guard judged > 0 else {
                return "恢复依据历史：最近 \(days.count) 天里没有一天能判断一致性（依据不足 \(insufficientDays) 天、无记录 \(noRecordDays) 天），暂不总结。"
            }
            var text = "恢复依据历史（最近 \(days.count) 天）：信号一致偏负荷 \(strainDays) 天、"
                + "一致偏轻松 \(easeDays) 天、不一致 \(mixedDays) 天、都在平常范围 \(typicalDays) 天"
            if insufficientDays > 0 { text += "、依据不足 \(insufficientDays) 天" }
            if noRecordDays > 0 { text += "、无记录 \(noRecordDays) 天" }
            text += "。"
            if currentStrainStreak >= 2 {
                text += "最近已连续 \(currentStrainStreak) 天信号一致偏负荷，安排强度时可参考；这不是恢复分，也不是诊断。"
            } else {
                text += "逐日构成口径与今日恢复依据相同，不生成恢复分。"
            }
            return text
        }
    }

    /// 逐日以该日结束时刻为「现在」重算恢复依据（基线取该日之前 30 天，
    /// 与当天口径一致，不用未来数据回看）。当天三项全无记录记无记录。
    public static func evaluate(hrvSDNN: [TrendPoint],
                                restingHeartRate: [TrendPoint],
                                sleepMinutes: [TrendPoint],
                                now: Date, calendar: Calendar = .current,
                                days: Int = 14) -> Result {
        let today = calendar.startOfDay(for: now)
        let recordedDaySets = [hrvSDNN, restingHeartRate, sleepMinutes].map { points in
            Set(points.filter { $0.value.isFinite && $0.value > 0 }
                .map { calendar.startOfDay(for: $0.recordedAt) })
        }
        var entries: [Day] = []
        for offset in stride(from: days - 1, through: 0, by: -1) {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today)
            else { continue }
            guard recordedDaySets.contains(where: { $0.contains(date) }) else {
                entries.append(Day(date: date, verdict: nil, judgedCount: 0))
                continue
            }
            // 该日结束时刻（次日零点前 1 秒）；今天则用实际 now，不越过现在。
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: date)?
                .addingTimeInterval(-1) ?? date
            let asOf = min(dayEnd, now)
            let composition = RecoveryComposition.evaluate(
                hrvSDNN: hrvSDNN, restingHeartRate: restingHeartRate,
                sleepMinutes: sleepMinutes, now: asOf, calendar: calendar)
            entries.append(Day(date: date, verdict: composition.verdict,
                               judgedCount: composition.judgedCount))
        }
        var streak = 0
        for entry in entries.reversed() {
            guard entry.verdict == .consistentStrain else { break }
            streak += 1
        }
        func count(_ verdict: RecoveryComposition.Verdict) -> Int {
            entries.filter { $0.verdict == verdict }.count
        }
        return Result(
            days: entries,
            strainDays: count(.consistentStrain),
            easeDays: count(.consistentEase),
            mixedDays: count(.mixed),
            typicalDays: count(.allTypical),
            insufficientDays: count(.insufficient),
            noRecordDays: entries.filter { $0.verdict == nil }.count,
            currentStrainStreak: streak)
    }
}
