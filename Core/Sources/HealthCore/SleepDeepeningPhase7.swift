import Foundation

/// Build 106 线A：睡眠深化七期——时长周历、效率周历（工作日/周末拆分）。
/// 主睡眠口径与三至六期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟、只算完整日，今天醒来的不进）。
/// 周历为周一起始的 8 个完整自然周 + 本周至今（本周只含截至昨日的
/// 醒来日，不与整周比）；工作日/周末按醒来日是周一至周五还是周六周日
/// 拆分。与五期效率周历区别：本期逐周拆工作日与周末中位，五期只看
/// 整周中位。数据来自月历同源约 186 天查询，9 周窗口外记录单列不进
/// 周历；没有记录不等于没睡好。只和自己比，不打分、不作医学判定。
public enum SleepDeepeningPhase7 {

    // MARK: - 时长周历

    public struct WeekDuration: Equatable, Sendable {
        /// 如「12月7日那周」；本周标注「本周至今」。
        public let label: String
        public let isCurrentWeek: Bool
        public let nights: Int
        /// 主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?
        /// 醒来日在周一至周五的时长中位数；无记录为 nil。
        public let weekdayMedianMinutes: Double?
        /// 醒来日在周六周日的时长中位数；无记录为 nil。
        public let weekendMedianMinutes: Double?

        public var lineText: String {
            guard let median = medianMinutes else {
                return "\(label)：没有记录到主睡眠。"
            }
            var line = "\(label)：\(nights) 夜，时长中位约 \(SleepDeepeningPhase5.durationText(median))"
            if let weekday = weekdayMedianMinutes, let weekend = weekendMedianMinutes {
                line += "（工作日醒来中位 \(SleepDeepeningPhase5.durationText(weekday))、周末醒来中位 \(SleepDeepeningPhase5.durationText(weekend))）"
            }
            return line + "。"
        }
    }

    public struct DurationWeeklyCalendar: Equatable, Sendable {
        /// 8 个完整周（旧→新）+ 本周至今，共 9 项。
        public let weeks: [WeekDuration]
        /// 近 4 个完整周 / 此前 4 个完整周逐夜时长合并中位数；
        /// 各 <8 夜为 nil（合并中位数非周中位数再取中位）。
        public let recentMedianMinutes: Double?
        public let priorMedianMinutes: Double?
        /// 9 周窗口外（更早）主睡眠夜数，不进周历。
        public let outsideWindowNights: Int
        public let futureExcluded: Int

        public var summaryLine: String {
            var line: String
            if let recent = recentMedianMinutes, let prior = priorMedianMinutes {
                let diff = recent - prior
                line = "近 4 个完整周时长中位 \(SleepDeepeningPhase5.durationText(recent))，此前 4 个完整周 \(SleepDeepeningPhase5.durationText(prior))"
                if diff >= 15 {
                    line += "，长约 \(Int(diff.rounded())) 分钟。"
                } else if diff <= -15 {
                    line += "，短约 \(Int((-diff).rounded())) 分钟。"
                } else {
                    line += "，基本接近（相差不到 15 分钟）。"
                }
            } else {
                line = "近 4 个完整周与此前 4 个完整周各满 8 夜才比较时长；记录不足不硬算。"
            }
            line += "本周至今只含截至昨日的醒来日、不与整周比；逐周差只描述记录到的时长，不代表睡得好坏，没有记录不等于没睡好。"
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在 9 周窗口外，未计入周历。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    // MARK: - 效率周历（工作日/周末拆分）

    public struct WeekEfficiencySplit: Equatable, Sendable {
        public let label: String
        public let isCurrentWeek: Bool
        public let nights: Int
        /// 效率中位数 0...1（睡着 ÷ 首末样本跨度）；无记录为 nil。
        public let medianEfficiency: Double?
        public let weekdayMedianEfficiency: Double?
        public let weekendMedianEfficiency: Double?

        public var lineText: String {
            guard let median = medianEfficiency else {
                return "\(label)：没有记录到主睡眠。"
            }
            var line = "\(label)：\(nights) 夜，效率中位约 \(Int((median * 100).rounded()))%"
            if let weekday = weekdayMedianEfficiency,
               let weekend = weekendMedianEfficiency {
                line += "（工作日醒来中位 \(Int((weekday * 100).rounded()))%、周末醒来中位 \(Int((weekend * 100).rounded()))%）"
            }
            return line + "。"
        }
    }

    public struct EfficiencyWeeklySplitCalendar: Equatable, Sendable {
        /// 8 个完整周（旧→新）+ 本周至今，共 9 项。
        public let weeks: [WeekEfficiencySplit]
        /// 近 4 个完整周 / 此前 4 个完整周逐夜效率合并中位数；
        /// 各 <8 夜为 nil。
        public let recentMedian: Double?
        public let priorMedian: Double?
        public let outsideWindowNights: Int
        public let futureExcluded: Int

        public var summaryLine: String {
            var line: String
            if let recent = recentMedian, let prior = priorMedian {
                let diffPoints = (recent - prior) * 100
                line = "近 4 个完整周效率中位 \(Int((recent * 100).rounded()))%，此前 4 个完整周 \(Int((prior * 100).rounded()))%"
                if diffPoints >= 2 {
                    line += "，时段内睡着占比高约 \(String(format: "%.1f", diffPoints)) 个百分点。"
                } else if diffPoints <= -2 {
                    line += "，时段内睡着占比低约 \(String(format: "%.1f", -diffPoints)) 个百分点。"
                } else {
                    line += "，基本接近（相差不到 2 个百分点）。"
                }
            } else {
                line = "近 4 个完整周与此前 4 个完整周各满 8 夜才比较睡眠效率；记录不足不硬算。"
            }
            line += "效率是主睡眠时段内睡着占比、不是卧床效率；工作日与周末差只提示作息记录差异，本周至今不与整周比。"
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在 9 周窗口外，未计入周历。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    public struct Report: Equatable, Sendable {
        public let durationCalendar: DurationWeeklyCalendar
        public let efficiencyCalendar: EfficiencyWeeklySplitCalendar
    }

    public static func evaluate(_ samples: [SleepInterval], endingAt now: Date,
                                calendar: Calendar = .current) -> Report {
        let today = calendar.startOfDay(for: now)
        // 会话：非清醒分期间隔 <2 小时归一段（与三至六期一致）。
        var sessions: [(start: Date, end: Date, asleepSeconds: TimeInterval)] = []
        var run: (start: Date, end: Date, asleepSeconds: TimeInterval)?
        func storeRun() {
            if let run { sessions.append(run) }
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

        // 主睡眠：完整日醒来、同日取最长且 ≥180 分钟；未来醒来单列排除。
        var mainByWakeDay: [Date: (start: Date, end: Date, asleepSeconds: TimeInterval)] = [:]
        var futureExcluded = 0
        for session in sessions where session.asleepSeconds >= 180 * 60 {
            let wakeDay = calendar.startOfDay(for: session.end)
            if wakeDay > today {
                futureExcluded += 1
                continue
            }
            guard wakeDay < today else { continue } // 今天醒来未算完整日
            if session.asleepSeconds > (mainByWakeDay[wakeDay]?.asleepSeconds ?? 0) {
                mainByWakeDay[wakeDay] = session
            }
        }
        let nights = mainByWakeDay.sorted { $0.key < $1.key }

        // 周历：周一起始，8 个完整周 + 本周至今（与五期同周界）。
        let weekday = calendar.component(.weekday, from: today) // 1=周日
        let daysSinceMonday = (weekday + 5) % 7
        let currentWeekStart = calendar.date(
            byAdding: .day, value: -daysSinceMonday, to: today) ?? today
        let windowStart = calendar.date(
            byAdding: .day, value: -56, to: currentWeekStart) ?? today
        let outsideWindowNights = nights.filter { $0.key < windowStart }.count

        var durationWeeks: [WeekDuration] = []
        var efficiencyWeeks: [WeekEfficiencySplit] = []
        var recentDurations: [Double] = []
        var priorDurations: [Double] = []
        var recentEfficiencies: [Double] = []
        var priorEfficiencies: [Double] = []
        for index in 0..<9 {
            guard let start = calendar.date(byAdding: .day,
                                            value: -7 * (8 - index),
                                            to: currentWeekStart),
                  let end = calendar.date(byAdding: .day, value: 7, to: start)
            else { continue }
            let weekNights = nights.filter { $0.key >= start && $0.key < end }
            func isWeekendWake(_ day: Date) -> Bool {
                let dayOfWeek = calendar.component(.weekday, from: day)
                return dayOfWeek == 1 || dayOfWeek == 7 // 周日 / 周六醒来
            }
            let durations = weekNights.map { $0.value.asleepSeconds / 60 }
            let weekdayDurations = weekNights
                .filter { !isWeekendWake($0.key) }
                .map { $0.value.asleepSeconds / 60 }
            let weekendDurations = weekNights
                .filter { isWeekendWake($0.key) }
                .map { $0.value.asleepSeconds / 60 }
            func efficiency(
                _ night: (key: Date, value: (start: Date, end: Date, asleepSeconds: TimeInterval))
            ) -> Double {
                let span = night.value.end.timeIntervalSince(night.value.start)
                return span > 0 ? min(1, night.value.asleepSeconds / span) : 0
            }
            let efficiencies = weekNights.map(efficiency)
            let weekdayEfficiencies = weekNights
                .filter { !isWeekendWake($0.key) }.map(efficiency)
            let weekendEfficiencies = weekNights
                .filter { isWeekendWake($0.key) }.map(efficiency)
            if index < 4 {
                priorDurations += durations
                priorEfficiencies += efficiencies
            } else if index < 8 {
                recentDurations += durations
                recentEfficiencies += efficiencies
            }
            let parts = calendar.dateComponents([.month, .day], from: start)
            let label = index == 8 ? "本周至今"
                : "\(parts.month ?? 0)月\(parts.day ?? 0)日那周"
            durationWeeks.append(WeekDuration(
                label: label,
                isCurrentWeek: index == 8,
                nights: durations.count,
                medianMinutes: SleepActivityInsights.median(durations),
                weekdayMedianMinutes: SleepActivityInsights.median(weekdayDurations),
                weekendMedianMinutes: SleepActivityInsights.median(weekendDurations)))
            efficiencyWeeks.append(WeekEfficiencySplit(
                label: label,
                isCurrentWeek: index == 8,
                nights: efficiencies.count,
                medianEfficiency: SleepActivityInsights.median(efficiencies),
                weekdayMedianEfficiency: SleepActivityInsights.median(weekdayEfficiencies),
                weekendMedianEfficiency: SleepActivityInsights.median(weekendEfficiencies)))
        }
        let durationEnough = recentDurations.count >= 8 && priorDurations.count >= 8
        let efficiencyEnough = recentEfficiencies.count >= 8
            && priorEfficiencies.count >= 8
        return Report(
            durationCalendar: DurationWeeklyCalendar(
                weeks: durationWeeks,
                recentMedianMinutes: durationEnough
                    ? SleepActivityInsights.median(recentDurations) : nil,
                priorMedianMinutes: durationEnough
                    ? SleepActivityInsights.median(priorDurations) : nil,
                outsideWindowNights: outsideWindowNights,
                futureExcluded: futureExcluded),
            efficiencyCalendar: EfficiencyWeeklySplitCalendar(
                weeks: efficiencyWeeks,
                recentMedian: efficiencyEnough
                    ? SleepActivityInsights.median(recentEfficiencies) : nil,
                priorMedian: efficiencyEnough
                    ? SleepActivityInsights.median(priorEfficiencies) : nil,
                outsideWindowNights: outsideWindowNights,
                futureExcluded: futureExcluded))
    }
}
