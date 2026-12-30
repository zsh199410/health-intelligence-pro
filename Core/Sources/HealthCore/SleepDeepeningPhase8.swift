import Foundation

/// Build 111 线A：睡眠深化八期——时长月历、效率月历（上下半月拆分）。
/// 主睡眠口径与三至七期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟、只算完整日，今天醒来的不进）。
/// 月历为 6 个完整自然月 + 本月至今（本月只含截至昨日的醒来日，
/// 不与整月比），按醒来日归月；上半月为醒来日 1–15 日、下半月为
/// 16 日至月末。与七期周历区别：本期看逐月走向与月内前后半段。
/// 数据来自月历同源查询（已扩至约 220 天以覆盖 6 个完整月），7 个月
/// 窗口外记录单列不进月历；没有记录不等于没睡好。只和自己比，
/// 不打分、不作医学判定。
public enum SleepDeepeningPhase8 {

    // MARK: - 时长月历

    public struct MonthDuration: Equatable, Sendable {
        /// 如「2026年6月」；本月标注「本月至今（2026年12月）」。
        public let label: String
        public let isCurrentMonth: Bool
        public let nights: Int
        /// 主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?
        /// 醒来日在上半月（1–15 日）的时长中位数；无记录为 nil。
        public let firstHalfMedianMinutes: Double?
        /// 醒来日在下半月（16 日至月末）的时长中位数；无记录为 nil。
        public let secondHalfMedianMinutes: Double?

        public var lineText: String {
            guard let median = medianMinutes else {
                return "\(label)：没有记录到主睡眠。"
            }
            var line = "\(label)：\(nights) 夜，时长中位约 \(SleepDeepeningPhase5.durationText(median))"
            if let first = firstHalfMedianMinutes,
               let second = secondHalfMedianMinutes {
                line += "（上半月醒来中位 \(SleepDeepeningPhase5.durationText(first))、下半月醒来中位 \(SleepDeepeningPhase5.durationText(second))）"
            }
            return line + "。"
        }
    }

    public struct DurationMonthlyCalendar: Equatable, Sendable {
        /// 6 个完整月（旧→新）+ 本月至今，共 7 项。
        public let months: [MonthDuration]
        /// 近 3 个完整月 / 此前 3 个完整月逐夜时长合并中位数；
        /// 各 <12 夜为 nil（合并中位数非月中位数再取中位）。
        public let recentMedianMinutes: Double?
        public let priorMedianMinutes: Double?
        /// 7 个月窗口外（更早）主睡眠夜数，不进月历。
        public let outsideWindowNights: Int
        public let futureExcluded: Int

        public var summaryLine: String {
            var line: String
            if let recent = recentMedianMinutes, let prior = priorMedianMinutes {
                let diff = recent - prior
                line = "近 3 个完整月时长中位 \(SleepDeepeningPhase5.durationText(recent))，此前 3 个完整月 \(SleepDeepeningPhase5.durationText(prior))"
                if diff >= 15 {
                    line += "，长约 \(Int(diff.rounded())) 分钟。"
                } else if diff <= -15 {
                    line += "，短约 \(Int((-diff).rounded())) 分钟。"
                } else {
                    line += "，基本接近（相差不到 15 分钟）。"
                }
            } else {
                line = "近 3 个完整月与此前 3 个完整月各满 12 夜才比较时长；记录不足不硬算。"
            }
            line += "本月至今只含截至昨日的醒来日、不与整月比；逐月差只描述记录到的时长，不代表睡得好坏，没有记录不等于没睡好。"
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在 7 个月窗口外，未计入月历。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    // MARK: - 效率月历（上下半月拆分）

    public struct MonthEfficiencySplit: Equatable, Sendable {
        public let label: String
        public let isCurrentMonth: Bool
        public let nights: Int
        /// 效率中位数 0...1（睡着 ÷ 首末样本跨度）；无记录为 nil。
        public let medianEfficiency: Double?
        public let firstHalfMedianEfficiency: Double?
        public let secondHalfMedianEfficiency: Double?

        public var lineText: String {
            guard let median = medianEfficiency else {
                return "\(label)：没有记录到主睡眠。"
            }
            var line = "\(label)：\(nights) 夜，效率中位约 \(Int((median * 100).rounded()))%"
            if let first = firstHalfMedianEfficiency,
               let second = secondHalfMedianEfficiency {
                line += "（上半月醒来中位 \(Int((first * 100).rounded()))%、下半月醒来中位 \(Int((second * 100).rounded()))%）"
            }
            return line + "。"
        }
    }

    public struct EfficiencyMonthlySplitCalendar: Equatable, Sendable {
        /// 6 个完整月（旧→新）+ 本月至今，共 7 项。
        public let months: [MonthEfficiencySplit]
        /// 近 3 个完整月 / 此前 3 个完整月逐夜效率合并中位数；
        /// 各 <12 夜为 nil。
        public let recentMedian: Double?
        public let priorMedian: Double?
        public let outsideWindowNights: Int
        public let futureExcluded: Int

        public var summaryLine: String {
            var line: String
            if let recent = recentMedian, let prior = priorMedian {
                let diffPoints = (recent - prior) * 100
                line = "近 3 个完整月效率中位 \(Int((recent * 100).rounded()))%，此前 3 个完整月 \(Int((prior * 100).rounded()))%"
                if diffPoints >= 2 {
                    line += "，时段内睡着占比高约 \(String(format: "%.1f", diffPoints)) 个百分点。"
                } else if diffPoints <= -2 {
                    line += "，时段内睡着占比低约 \(String(format: "%.1f", -diffPoints)) 个百分点。"
                } else {
                    line += "，基本接近（相差不到 2 个百分点）。"
                }
            } else {
                line = "近 3 个完整月与此前 3 个完整月各满 12 夜才比较睡眠效率；记录不足不硬算。"
            }
            line += "效率是主睡眠时段内睡着占比、不是卧床效率；上下半月差只提示记录差异，本月至今不与整月比。"
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在 7 个月窗口外，未计入月历。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    public struct Report: Equatable, Sendable {
        public let durationCalendar: DurationMonthlyCalendar
        public let efficiencyCalendar: EfficiencyMonthlySplitCalendar
    }

    public static func evaluate(_ samples: [SleepInterval], endingAt now: Date,
                                calendar: Calendar = .current) -> Report {
        let today = calendar.startOfDay(for: now)
        // 会话：非清醒分期间隔 <2 小时归一段（与三至七期一致）。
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

        // 月历：6 个完整自然月 + 本月至今，按醒来日归月。
        let currentMonthStart = calendar.dateInterval(of: .month, for: today)?.start
            ?? today
        let monthStarts: [Date] = (0...6).compactMap {
            calendar.date(byAdding: .month, value: $0 - 6, to: currentMonthStart)
        }
        let windowStart = monthStarts.first ?? currentMonthStart
        let outsideWindowNights = nights.filter { $0.key < windowStart }.count

        var durationMonths: [MonthDuration] = []
        var efficiencyMonths: [MonthEfficiencySplit] = []
        var recentDurations: [Double] = []
        var priorDurations: [Double] = []
        var recentEfficiencies: [Double] = []
        var priorEfficiencies: [Double] = []
        for (index, start) in monthStarts.enumerated() {
            guard let end = calendar.date(byAdding: .month, value: 1, to: start)
            else { continue }
            let monthNights = nights.filter { $0.key >= start && $0.key < end }
            func isSecondHalfWake(_ day: Date) -> Bool {
                calendar.component(.day, from: day) >= 16
            }
            let durations = monthNights.map { $0.value.asleepSeconds / 60 }
            let firstDurations = monthNights
                .filter { !isSecondHalfWake($0.key) }
                .map { $0.value.asleepSeconds / 60 }
            let secondDurations = monthNights
                .filter { isSecondHalfWake($0.key) }
                .map { $0.value.asleepSeconds / 60 }
            func efficiency(
                _ night: (key: Date, value: (start: Date, end: Date, asleepSeconds: TimeInterval))
            ) -> Double {
                let span = night.value.end.timeIntervalSince(night.value.start)
                return span > 0 ? min(1, night.value.asleepSeconds / span) : 0
            }
            let efficiencies = monthNights.map(efficiency)
            let firstEfficiencies = monthNights
                .filter { !isSecondHalfWake($0.key) }.map(efficiency)
            let secondEfficiencies = monthNights
                .filter { isSecondHalfWake($0.key) }.map(efficiency)
            if index < 3 {
                priorDurations += durations
                priorEfficiencies += efficiencies
            } else if index < 6 {
                recentDurations += durations
                recentEfficiencies += efficiencies
            }
            let year = calendar.component(.year, from: start)
            let month = calendar.component(.month, from: start)
            let base = "\(year)年\(month)月"
            let label = index == 6 ? "本月至今（\(base)）" : base
            durationMonths.append(MonthDuration(
                label: label,
                isCurrentMonth: index == 6,
                nights: durations.count,
                medianMinutes: SleepActivityInsights.median(durations),
                firstHalfMedianMinutes: SleepActivityInsights.median(firstDurations),
                secondHalfMedianMinutes: SleepActivityInsights.median(secondDurations)))
            efficiencyMonths.append(MonthEfficiencySplit(
                label: label,
                isCurrentMonth: index == 6,
                nights: efficiencies.count,
                medianEfficiency: SleepActivityInsights.median(efficiencies),
                firstHalfMedianEfficiency: SleepActivityInsights.median(firstEfficiencies),
                secondHalfMedianEfficiency: SleepActivityInsights.median(secondEfficiencies)))
        }
        let durationEnough = recentDurations.count >= 12 && priorDurations.count >= 12
        let efficiencyEnough = recentEfficiencies.count >= 12
            && priorEfficiencies.count >= 12
        return Report(
            durationCalendar: DurationMonthlyCalendar(
                months: durationMonths,
                recentMedianMinutes: durationEnough
                    ? SleepActivityInsights.median(recentDurations) : nil,
                priorMedianMinutes: durationEnough
                    ? SleepActivityInsights.median(priorDurations) : nil,
                outsideWindowNights: outsideWindowNights,
                futureExcluded: futureExcluded),
            efficiencyCalendar: EfficiencyMonthlySplitCalendar(
                months: efficiencyMonths,
                recentMedian: efficiencyEnough
                    ? SleepActivityInsights.median(recentEfficiencies) : nil,
                priorMedian: efficiencyEnough
                    ? SleepActivityInsights.median(priorEfficiencies) : nil,
                outsideWindowNights: outsideWindowNights,
                futureExcluded: futureExcluded))
    }
}
