import Foundation

/// Build 73 线B：睡眠规律性（30 天）、活动量周趋势、夜间体征趋势方向。
/// 全部纯函数，只算已有记录：缺失日不补零、不插值；不生成规律分/活动分；
/// 每项结论都带样本天数与构成说明。时刻统计用环形（跨午夜）口径，
/// 23:50 与 00:10 的中位是 00:00，不是中午。
public enum SleepActivityInsights {

    // MARK: 共用统计

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        return (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
    }

    /// type-7 线性插值分位，与 PersonalBaselineBand 口径一致。
    static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        let index = p * Double(sorted.count - 1)
        let lower = Int(index.rounded(.down)), upper = Int(index.rounded(.up))
        if lower == upper { return sorted[lower] }
        return sorted[lower] + (sorted[upper] - sorted[lower]) * (index - Double(lower))
    }

    /// 把环形时刻（0..<1440 分钟）绕环形均值展开到一条直线上再统计，
    /// 避免跨午夜样本被算术平均拉到中午。
    static func unwrappedClockMinutes(_ minutes: [Double]) -> [Double] {
        guard !minutes.isEmpty else { return [] }
        var sinSum = 0.0, cosSum = 0.0
        for value in minutes {
            let angle = value / 1440 * 2 * Double.pi
            sinSum += sin(angle); cosSum += cos(angle)
        }
        var reference = atan2(sinSum, cosSum) / (2 * Double.pi) * 1440
        if reference < 0 { reference += 1440 }
        return minutes.map { value in
            var delta = value - reference
            if delta > 720 { delta -= 1440 }
            if delta < -720 { delta += 1440 }
            return reference + delta
        }
    }

    static func wrapClock(_ minutes: Double) -> Double {
        var value = minutes.truncatingRemainder(dividingBy: 1440)
        if value < 0 { value += 1440 }
        return value
    }

    /// 时刻分钟 → "23:05"。
    public static func clockText(_ minutes: Double) -> String {
        let total = Int(wrapClock(minutes).rounded()) % 1440
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    // MARK: 睡眠规律性（近 30 个完整日）

    public struct SleepRegularity30: Equatable, Sendable {
        /// 有主睡眠记录的夜数（窗口 30 个完整醒来日）。
        public let nights: Int
        /// 典型入睡/醒来时刻（环形中位，分钟 0..<1440）；夜数 <7 为 nil。
        public let typicalOnset: Double?
        public let typicalWake: Double?
        /// 入睡/醒来时刻的四分位距（分钟）：中间一半夜晚落在多宽的窗口里。
        public let onsetSpread: Double?
        public let wakeSpread: Double?
        /// 周末醒来中位比工作日晚多少分钟（可为负）；任一组 <3 夜为 nil。
        /// 这是作息时差的观察量，不是诊断。
        public let weekendWakeDelay: Double?
        public let weekdayNights: Int
        public let weekendNights: Int

        public var summaryLine: String {
            guard let onset = typicalOnset, let wake = typicalWake,
                  let onsetSpread, let wakeSpread else {
                return "近 30 天只有 \(nights) 夜主睡眠记录，满 7 夜后才给典型作息时刻，记录不足不硬算。"
            }
            var line = "近 30 天 \(nights) 夜：典型入睡 \(SleepActivityInsights.clockText(onset))、典型醒来 \(SleepActivityInsights.clockText(wake))；中间一半夜晚入睡时刻散布约 \(Int(onsetSpread.rounded())) 分钟、醒来散布约 \(Int(wakeSpread.rounded())) 分钟。"
            if let delay = weekendWakeDelay {
                if abs(delay) < 15 {
                    line += "周末与工作日醒来时刻接近（差约 \(Int(abs(delay).rounded())) 分钟）。"
                } else if delay > 0 {
                    line += "周末通常比工作日晚醒约 \(Int(delay.rounded())) 分钟。"
                } else {
                    line += "周末通常比工作日早醒约 \(Int((-delay).rounded())) 分钟。"
                }
            }
            return line
        }
    }

    /// 主睡眠口径与 SleepHistory/SleepTimingVariation 一致：非清醒分段
    /// 间隔 <2 小时归一夜，按醒来日归组，同日取最长一夜；只算完整日
    /// （醒来日在今天之前），午睡不进（同日已有更长主睡眠时自然落选；
    /// 只有午睡的日子该夜时长 <180 分钟也排除，与主睡眠门槛一致）。
    public static func sleepRegularity30(_ samples: [SleepInterval], endingAt now: Date,
                                         calendar: Calendar) -> SleepRegularity30 {
        let today = calendar.startOfDay(for: now)
        guard let windowStart = calendar.date(byAdding: .day, value: -30, to: today) else {
            return SleepRegularity30(nights: 0, typicalOnset: nil, typicalWake: nil,
                                     onsetSpread: nil, wakeSpread: nil,
                                     weekendWakeDelay: nil, weekdayNights: 0, weekendNights: 0)
        }
        var mainByWakeDay: [Date: (start: Date, end: Date, asleepSeconds: TimeInterval)] = [:]
        var run: (start: Date, end: Date, asleepSeconds: TimeInterval)?
        func storeRun() {
            guard let run, run.end >= windowStart, run.end < today,
                  run.asleepSeconds >= 180 * 60 else { return }
            let wakeDay = calendar.startOfDay(for: run.end)
            if run.asleepSeconds > (mainByWakeDay[wakeDay]?.asleepSeconds ?? 0) {
                mainByWakeDay[wakeDay] = run
            }
        }
        for segment in SleepCalculator.segments(samples) where segment.stage != .awake {
            let length = segment.end.timeIntervalSince(segment.start)
            if let previous = run, segment.start.timeIntervalSince(previous.end) < 2 * 3600 {
                run = (previous.start, segment.end, previous.asleepSeconds + length)
            } else {
                storeRun()
                run = (segment.start, segment.end, length)
            }
        }
        storeRun()

        func clockMinutes(_ date: Date) -> Double {
            let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
            return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
                + Double(parts.second ?? 0) / 60
        }
        let nights = mainByWakeDay.count
        guard nights >= 7 else {
            return SleepRegularity30(nights: nights, typicalOnset: nil, typicalWake: nil,
                                     onsetSpread: nil, wakeSpread: nil,
                                     weekendWakeDelay: nil, weekdayNights: 0, weekendNights: 0)
        }
        let onsets = unwrappedClockMinutes(mainByWakeDay.values.map { clockMinutes($0.start) }).sorted()
        let wakes = unwrappedClockMinutes(mainByWakeDay.values.map { clockMinutes($0.end) }).sorted()
        // 周末按醒来日星期判定（周六/周日醒来）。
        var weekdayWakes: [Double] = [], weekendWakes: [Double] = []
        for (day, night) in mainByWakeDay {
            let weekday = calendar.component(.weekday, from: day) // 1=周日 7=周六
            if weekday == 1 || weekday == 7 {
                weekendWakes.append(clockMinutes(night.end))
            } else {
                weekdayWakes.append(clockMinutes(night.end))
            }
        }
        var delay: Double?
        if weekdayWakes.count >= 3, weekendWakes.count >= 3,
           let weekdayMedian = median(unwrappedClockMinutes(weekdayWakes)),
           let weekendMedian = median(unwrappedClockMinutes(weekendWakes)) {
            var diff = weekendMedian - weekdayMedian
            if diff > 720 { diff -= 1440 }
            if diff < -720 { diff += 1440 }
            delay = diff
        }
        return SleepRegularity30(
            nights: nights,
            typicalOnset: median(onsets).map(wrapClock),
            typicalWake: median(wakes).map(wrapClock),
            onsetSpread: percentile(onsets, 0.75) - percentile(onsets, 0.25),
            wakeSpread: percentile(wakes, 0.75) - percentile(wakes, 0.25),
            weekendWakeDelay: delay,
            weekdayNights: weekdayWakes.count,
            weekendNights: weekendWakes.count)
    }

    // MARK: 活动量周趋势与目标

    public struct ActivityWeekly: Equatable, Sendable {
        /// 最近 7 个完整日 / 再前 7 个完整日里有步数记录的天数。
        public let recentDays: Int
        public let priorDays: Int
        public let recentMedianSteps: Double?
        public let priorMedianSteps: Double?
        /// 最近 7 个完整日里达到目标步数的天数（只数有记录的日子）。
        public let goalDays: Int
        public let goalSteps: Int
        /// 两周中位差的百分比；任一周记录 <4 天为 nil，不硬判趋势。
        public let changePercent: Double?

        public var summaryLine: String {
            guard let recent = recentMedianSteps else {
                return "最近 7 个完整日没有步数记录，无法看活动趋势；无记录不按 0 步算。"
            }
            var line = "最近 7 个完整日有记录 \(recentDays) 天，日步数中位 \(Int(recent.rounded())) 步，其中 \(goalDays) 天达到 \(goalSteps) 步。"
            if let change = changePercent, let prior = priorMedianSteps {
                if abs(change) < 10 {
                    line += "与再前一周（中位 \(Int(prior.rounded())) 步）接近。"
                } else if change > 0 {
                    line += "比再前一周（中位 \(Int(prior.rounded())) 步）多约 \(Int(change.rounded()))%。"
                } else {
                    line += "比再前一周（中位 \(Int(prior.rounded())) 步）少约 \(Int((-change).rounded()))%。"
                }
            } else {
                line += "再前一周记录不足 4 天，暂不比较周趋势。"
            }
            return line
        }
    }

    /// 步数日值来自趋势查询的每日累计；同日多点取最大值（累计口径下
    /// 较小值是未走完的中间值）。今天未走完，不进完整日窗口。
    public static func activityWeekly(steps: [TrendPoint], goalSteps: Int = 8000,
                                      endingAt now: Date, calendar: Calendar) -> ActivityWeekly {
        let today = calendar.startOfDay(for: now)
        var byDay: [Date: Double] = [:]
        for point in steps where point.value.isFinite && point.value >= 0 {
            let day = calendar.startOfDay(for: point.recordedAt)
            byDay[day] = max(byDay[day] ?? 0, point.value)
        }
        func window(_ offsetRange: Range<Int>) -> [Double] {
            offsetRange.compactMap { offset in
                calendar.date(byAdding: .day, value: -offset, to: today)
                    .flatMap { byDay[$0] }
            }
        }
        let recent = window(1..<8)
        let prior = window(8..<15)
        let recentMedian = median(recent)
        let priorMedian = median(prior)
        var change: Double?
        if recent.count >= 4, prior.count >= 4,
           let recentMedian, let priorMedian, priorMedian > 0 {
            change = (recentMedian - priorMedian) / priorMedian * 100
        }
        return ActivityWeekly(
            recentDays: recent.count, priorDays: prior.count,
            recentMedianSteps: recentMedian, priorMedianSteps: priorMedian,
            goalDays: recent.filter { $0 >= Double(goalSteps) }.count,
            goalSteps: goalSteps, changePercent: change)
    }

    // MARK: 夜间体征趋势方向（日值口径，明示构成）

    public struct VitalsTrend: Equatable, Sendable {
        public let recentDays: Int
        public let priorDays: Int
        public let recentMedian: Double?
        public let priorMedian: Double?
        /// 最近 7 个完整日中位相对再前 7 日中位的变化（原单位）；
        /// 任一周 <4 天为 nil。只报方向与幅度，不作正常/异常判定。
        public let change: Double?

        public func summaryLine(name: String, unit: String, decimals: Int) -> String {
            let format = "%.\(decimals)f"
            guard let recent = recentMedian else {
                return "\(name)：最近 7 个完整日没有记录，暂不看趋势。"
            }
            var line = "\(name)最近 7 个完整日（有记录 \(recentDays) 天）日值中位 \(String(format: format, recent)) \(unit)"
            if let change, let prior = priorMedian {
                if abs(change) < pow(10, -Double(decimals)) / 2 {
                    line += "，与再前一周（\(String(format: format, prior)) \(unit)）接近。"
                } else {
                    line += "，比再前一周（\(String(format: format, prior)) \(unit)）\(change > 0 ? "高" : "低")约 \(String(format: format, abs(change))) \(unit)。"
                }
            } else {
                line += "；再前一周记录不足 4 天，暂不比较。"
            }
            return line
        }
    }

    /// 日值趋势（呼吸/血氧等每日平均口径的趋势点）；同日多点取中位，
    /// 不把单次采样冒充整夜值，文案由调用方标明口径。
    public static func vitalsTrend(points: [TrendPoint], endingAt now: Date,
                                   calendar: Calendar) -> VitalsTrend {
        let today = calendar.startOfDay(for: now)
        var byDay: [Date: [Double]] = [:]
        for point in points where point.value.isFinite {
            byDay[calendar.startOfDay(for: point.recordedAt), default: []].append(point.value)
        }
        func window(_ offsetRange: Range<Int>) -> [Double] {
            offsetRange.compactMap { offset in
                calendar.date(byAdding: .day, value: -offset, to: today)
                    .flatMap { byDay[$0] }
                    .flatMap { median($0) }
            }
        }
        let recent = window(1..<8)
        let prior = window(8..<15)
        let recentMedian = median(recent)
        let priorMedian = median(prior)
        var change: Double?
        if recent.count >= 4, prior.count >= 4, let recentMedian, let priorMedian {
            change = recentMedian - priorMedian
        }
        return VitalsTrend(recentDays: recent.count, priorDays: prior.count,
                           recentMedian: recentMedian, priorMedian: priorMedian,
                           change: change)
    }
}
