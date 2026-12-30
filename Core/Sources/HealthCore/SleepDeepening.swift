import Foundation

/// Build 76 线B：睡眠深化——月历多月切换与月汇总、作息规律 4 周趋势、
/// 睡眠债分级恢复计划文案。全部纯函数，只算已有记录：缺失不补零、
/// 异常日不进均值；不打分、不作医学判定；恢复建议为养生参考，非医嘱。
public enum SleepDeepening {

    // MARK: 月历多月切换

    /// 月历最多往回翻的月数（数据窗约 186 天，与之对齐）。
    public static let calendarMaxMonthsBack = 5

    public static func canGoBack(offset: Int) -> Bool { offset > -calendarMaxMonthsBack }
    public static func canGoForward(offset: Int) -> Bool { offset < 0 }

    /// offset 0 = 本月，-1 = 上月；越界钳制到 [-5, 0]，返回该月 1 日。
    public static func monthDate(offset: Int, from now: Date, calendar: Calendar) -> Date? {
        let clamped = min(0, max(-calendarMaxMonthsBack, offset))
        guard let thisMonth = calendar.date(
            from: calendar.dateComponents([.year, .month], from: now)) else { return nil }
        return calendar.date(byAdding: .month, value: clamped, to: thisMonth)
    }

    public struct MonthSummary: Equatable, Sendable {
        /// 有可用记录（非异常）的天数。
        public let recordedDays: Int
        public let anomalousDays: Int
        public let averageMinutes: Int?
        public let shortestMinutes: Int?
        public let longestMinutes: Int?
        /// 达到目标的天数；未设目标为 nil。
        public let goalDays: Int?
        public let targetMinutes: Int?

        public var summaryLine: String {
            guard let average = averageMinutes else {
                if anomalousDays > 0 {
                    return "这个月只有 \(anomalousDays) 天数据异常，没有可汇总的睡眠记录。"
                }
                return "这个月暂无睡眠记录；空白是无记录，不代表没睡。"
            }
            var line = "有记录 \(recordedDays) 天，平均每晚 \(average / 60) 小时 \(average % 60) 分钟"
            if let shortest = shortestMinutes, let longest = longestMinutes, recordedDays > 1 {
                line += "，最短 \(shortest / 60) 小时 \(shortest % 60) 分、最长 \(longest / 60) 小时 \(longest % 60) 分"
            }
            if let goalDays, let target = targetMinutes {
                line += "；\(goalDays)/\(recordedDays) 天达到 \(target / 60) 小时目标"
            }
            line += "。"
            if anomalousDays > 0 {
                line += "另有 \(anomalousDays) 天数据异常，未计入平均。"
            }
            return line
        }
    }

    /// 月汇总只算非异常的已记录日；未来日期与无记录日不进分母。
    public static func monthSummary(cells: [SleepInsights.CalendarCell],
                                    targetMinutes: Int?) -> MonthSummary {
        let usable = cells.compactMap { cell -> Int? in
            guard !cell.isAnomalous, let minutes = cell.asleepMinutes, minutes > 0 else { return nil }
            return minutes
        }
        let anomalous = cells.filter { $0.isAnomalous && $0.asleepMinutes != nil }.count
        guard !usable.isEmpty else {
            return MonthSummary(recordedDays: 0, anomalousDays: anomalous,
                                averageMinutes: nil, shortestMinutes: nil,
                                longestMinutes: nil, goalDays: nil,
                                targetMinutes: targetMinutes)
        }
        return MonthSummary(
            recordedDays: usable.count,
            anomalousDays: anomalous,
            averageMinutes: usable.reduce(0, +) / usable.count,
            shortestMinutes: usable.min(),
            longestMinutes: usable.max(),
            goalDays: targetMinutes.map { target in usable.filter { $0 >= target }.count },
            targetMinutes: targetMinutes)
    }

    // MARK: 作息规律趋势（近 4 周逐周 + 近两周 vs 前两周）

    public struct WeekRegularity: Equatable, Sendable {
        /// 0 = 三周前 … 3 = 最近一周（按完整醒来日切分）。
        public let weekIndex: Int
        public let nights: Int
        /// 该周 ≥4 夜才给典型时刻与散布，否则为 nil，不硬算。
        public let typicalOnset: Double?
        public let typicalWake: Double?
        public let onsetSpread: Double?
    }

    public struct RegularityTrend: Equatable, Sendable {
        public let weeks: [WeekRegularity]
        public let recentNights: Int
        public let priorNights: Int
        /// 近 14 个完整日典型入睡/醒来相对前 14 日的移动（分钟，
        /// 负 = 提前）；任一窗 <7 夜为 nil。
        public let onsetShiftMinutes: Double?
        public let wakeShiftMinutes: Double?
        /// 入睡散布（四分位距）变化，负 = 作息更齐整。
        public let onsetSpreadChange: Double?

        public var summaryLine: String {
            guard let onsetShift = onsetShiftMinutes, let wakeShift = wakeShiftMinutes else {
                return "近 28 个完整日共记录 \(recentNights + priorNights) 夜，近两周与前两周各满 7 夜后才看作息趋势，记录不足不硬算。"
            }
            func shiftText(_ label: String, _ shift: Double) -> String {
                if abs(shift) < 15 { return "\(label)时刻与前两周接近" }
                return shift < 0
                    ? "\(label)比前两周提前约 \(Int((-shift).rounded())) 分钟"
                    : "\(label)比前两周推迟约 \(Int(shift.rounded())) 分钟"
            }
            var line = "近两周（\(recentNights) 夜）\(shiftText("入睡", onsetShift))、\(shiftText("醒来", wakeShift))（前两周 \(priorNights) 夜）。"
            if let spread = onsetSpreadChange {
                if spread <= -15 {
                    line += "入睡时刻散布收窄约 \(Int((-spread).rounded())) 分钟，作息更齐整。"
                } else if spread >= 15 {
                    line += "入睡时刻散布变宽约 \(Int(spread.rounded())) 分钟，作息更分散。"
                } else {
                    line += "入睡时刻散布与前两周接近。"
                }
            }
            return line
        }
    }

    /// 主睡眠口径与 sleepRegularity30 一致（间隔 <2 小时归一夜、按醒来日
    /// 归组、同日取最长、≥180 分钟、只算完整日）；窗口扩到 28 个完整日。
    public static func regularityTrend(_ samples: [SleepInterval], endingAt now: Date,
                                       calendar: Calendar) -> RegularityTrend {
        let today = calendar.startOfDay(for: now)
        func emptyWeeks() -> [WeekRegularity] {
            (0..<4).map { WeekRegularity(weekIndex: $0, nights: 0,
                                         typicalOnset: nil, typicalWake: nil, onsetSpread: nil) }
        }
        guard let windowStart = calendar.date(byAdding: .day, value: -28, to: today) else {
            return RegularityTrend(weeks: emptyWeeks(), recentNights: 0, priorNights: 0,
                                   onsetShiftMinutes: nil, wakeShiftMinutes: nil,
                                   onsetSpreadChange: nil)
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
        /// 醒来日距今的天数（1 = 昨天）；周桶 3 = 距今 1...7 天。
        func bucket(for wakeDay: Date) -> Int? {
            let daysAgo = calendar.dateComponents([.day], from: wakeDay, to: today).day ?? 0
            guard (1...28).contains(daysAgo) else { return nil }
            return 3 - (daysAgo - 1) / 7
        }
        var onsetsByBucket: [Int: [Double]] = [:]
        var wakesByBucket: [Int: [Double]] = [:]
        var recentOnsets: [Double] = [], priorOnsets: [Double] = []
        var recentWakes: [Double] = [], priorWakes: [Double] = []
        for (day, night) in mainByWakeDay {
            guard let bucket = bucket(for: day) else { continue }
            let onset = clockMinutes(night.start), wake = clockMinutes(night.end)
            onsetsByBucket[bucket, default: []].append(onset)
            wakesByBucket[bucket, default: []].append(wake)
            if bucket >= 2 {
                recentOnsets.append(onset); recentWakes.append(wake)
            } else {
                priorOnsets.append(onset); priorWakes.append(wake)
            }
        }
        let weeks = (0..<4).map { index -> WeekRegularity in
            let onsets = onsetsByBucket[index] ?? []
            let wakes = wakesByBucket[index] ?? []
            guard onsets.count >= 4 else {
                return WeekRegularity(weekIndex: index, nights: onsets.count,
                                      typicalOnset: nil, typicalWake: nil, onsetSpread: nil)
            }
            let unwrapped = SleepActivityInsights.unwrappedClockMinutes(onsets).sorted()
            return WeekRegularity(
                weekIndex: index, nights: onsets.count,
                typicalOnset: SleepActivityInsights.median(unwrapped)
                    .map(SleepActivityInsights.wrapClock),
                typicalWake: SleepActivityInsights.median(
                    SleepActivityInsights.unwrappedClockMinutes(wakes))
                    .map(SleepActivityInsights.wrapClock),
                onsetSpread: SleepActivityInsights.percentile(unwrapped, 0.75)
                    - SleepActivityInsights.percentile(unwrapped, 0.25))
        }
        func circularShift(recent: [Double], prior: [Double]) -> Double? {
            guard recent.count >= 7, prior.count >= 7,
                  let recentMedian = SleepActivityInsights.median(
                    SleepActivityInsights.unwrappedClockMinutes(recent)),
                  let priorMedian = SleepActivityInsights.median(
                    SleepActivityInsights.unwrappedClockMinutes(prior)) else { return nil }
            var diff = recentMedian - priorMedian
            if diff > 720 { diff -= 1440 }
            if diff < -720 { diff += 1440 }
            return diff
        }
        func spread(_ values: [Double]) -> Double? {
            guard values.count >= 7 else { return nil }
            let unwrapped = SleepActivityInsights.unwrappedClockMinutes(values).sorted()
            return SleepActivityInsights.percentile(unwrapped, 0.75)
                - SleepActivityInsights.percentile(unwrapped, 0.25)
        }
        let spreadChange: Double?
        if let recent = spread(recentOnsets), let prior = spread(priorOnsets) {
            spreadChange = recent - prior
        } else {
            spreadChange = nil
        }
        return RegularityTrend(
            weeks: weeks,
            recentNights: recentOnsets.count, priorNights: priorOnsets.count,
            onsetShiftMinutes: circularShift(recent: recentOnsets, prior: priorOnsets),
            wakeShiftMinutes: circularShift(recent: recentWakes, prior: priorWakes),
            onsetSpreadChange: spreadChange)
    }

    // MARK: 睡眠债分级恢复计划（养生参考，非医嘱）

    public enum DebtLevel: String, Sendable {
        case none = "无累计短缺"
        case mild = "轻度短缺"
        case moderate = "中度短缺"
        case high = "短缺较多"
    }

    public struct DebtRecoveryPlan: Equatable, Sendable {
        public let level: DebtLevel
        public let debtMinutes: Int
        public let targetMinutes: Int
        /// 每晚多睡的分钟数（分摊补，不一次补完）。
        public let perNightExtraMinutes: Int
        public let nightsToRecover: Int
        public let tonightMinutes: Int
        public let lines: [String]

        public var summaryLine: String {
            if level == .none {
                return "没有累计短缺，今晚按目标 \(targetMinutes / 60) 小时 \(targetMinutes % 60) 分钟睡即可，保持固定作息。"
            }
            return "\(level.rawValue)：累计短缺 \(debtMinutes) 分钟，建议每晚多睡约 \(perNightExtraMinutes) 分钟、分 \(nightsToRecover) 晚慢慢补，今晚约睡 \(tonightMinutes / 60) 小时 \(tonightMinutes % 60) 分钟。"
        }
    }

    /// 分级：≤120 分钟每晚 +30、≤300 每晚 +45、>300 每晚 +60 封顶；
    /// typicalOnset 有值时给出提前上床的具体时刻。文案只作养生参考，
    /// 不含用药建议；持续困倦等红旗明确建议就医评估。
    public static func debtRecoveryPlan(debt: SleepInsights.SleepDebt,
                                        targetMinutes: Int,
                                        typicalOnset: Double?) -> DebtRecoveryPlan {
        let debtMinutes = max(0, debt.debtMinutes)
        let level: DebtLevel
        let perNight: Int
        switch debtMinutes {
        case 0: level = .none; perNight = 0
        case ...120: level = .mild; perNight = 30
        case ...300: level = .moderate; perNight = 45
        default: level = .high; perNight = 60
        }
        let nights = perNight == 0 ? 0
            : Int((Double(debtMinutes) / Double(perNight)).rounded(.up))
        var lines: [String] = []
        if level == .none {
            lines.append("保持固定入睡与醒来时刻，周末也别差太多。")
        } else {
            if let onset = typicalOnset {
                lines.append("今晚比典型入睡时刻（\(SleepActivityInsights.clockText(onset))）提前约 \(perNight) 分钟上床，即 \(SleepActivityInsights.clockText(onset - Double(perNight))) 前后熄灯。")
            } else {
                lines.append("今晚比平时提前约 \(perNight) 分钟上床，醒来时刻保持不变。")
            }
            lines.append("不要一次睡太久补债：单晚多睡超过 1 小时容易打乱作息，分 \(nights) 晚补更稳。")
            lines.append("周末补觉也控制在多睡 1 小时以内，避免周一更难起。")
            if level == .moderate || level == .high {
                lines.append("白天困倦可午睡 20–30 分钟，尽量在下午 3 点前结束，别影响夜里入睡。")
            }
            if level == .high {
                lines.append("如果持续白天困倦、注意力明显下降，或伴打鼾憋醒、晨起头痛，建议到睡眠门诊评估，不要只靠补觉硬撑。")
            }
        }
        lines.append("以上为养生参考，不是医嘱；短缺只按有记录的日子估算，无记录不算欠债。")
        return DebtRecoveryPlan(
            level: level, debtMinutes: debtMinutes, targetMinutes: targetMinutes,
            perNightExtraMinutes: perNight, nightsToRecover: nights,
            tonightMinutes: targetMinutes + perNight, lines: lines)
    }
}
