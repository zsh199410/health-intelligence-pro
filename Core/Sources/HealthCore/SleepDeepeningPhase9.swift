import Foundation

/// Build 116 线A：睡眠深化九期——时长季度、效率季度（季内三月拆分）。
/// 主睡眠口径与三至八期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟、只算完整日，今天醒来的不进）。
/// 季度为 3 个完整自然季度 + 本季度至今（本季度只含截至昨日的醒来日，
/// 不与整季比），按醒来日归季；季内按首月/次月/末月拆分。与八期月历
/// 区别：本期看逐季走向与季内逐月构成。数据来自同源查询（已扩至约
/// 400 天以覆盖 3 个完整季度），窗口外记录单列不进季度；没有记录不
/// 等于没睡好。只和自己比，不打分、不作医学判定。
public enum SleepDeepeningPhase9 {

    // MARK: - 时长季度

    public struct QuarterDuration: Equatable, Sendable {
        /// 如「2026年第1季度」；本季度标注「本季度至今（2026年第4季度）」。
        public let label: String
        public let isCurrentQuarter: Bool
        public let nights: Int
        /// 主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?
        /// 季内首月/次月/末月醒来时长中位数（3 项）；无记录为 nil。
        public let monthMedianMinutes: [Double?]

        public var lineText: String {
            guard let median = medianMinutes else {
                return "\(label)：没有记录到主睡眠。"
            }
            var line = "\(label)：\(nights) 夜，时长中位约 \(SleepDeepeningPhase5.durationText(median))"
            let names = ["首月", "次月", "末月"]
            let parts = zip(names, monthMedianMinutes).compactMap { name, value in
                value.map { "\(name)醒来中位 \(SleepDeepeningPhase5.durationText($0))" }
            }
            if !parts.isEmpty {
                line += "（" + parts.joined(separator: "、") + "）"
            }
            return line + "。"
        }
    }

    public struct DurationQuarterlyCalendar: Equatable, Sendable {
        /// 3 个完整季度（旧→新）+ 本季度至今，共 4 项。
        public let quarters: [QuarterDuration]
        /// 最近一个完整季度 / 上一个完整季度逐夜时长合并中位数；
        /// 各 <12 夜为 nil。
        public let recentMedianMinutes: Double?
        public let priorMedianMinutes: Double?
        /// 窗口外（更早）主睡眠夜数，不进季度。
        public let outsideWindowNights: Int
        public let futureExcluded: Int

        public var summaryLine: String {
            var line: String
            if let recent = recentMedianMinutes, let prior = priorMedianMinutes {
                let diff = recent - prior
                line = "最近一个完整季度时长中位 \(SleepDeepeningPhase5.durationText(recent))，上一个完整季度 \(SleepDeepeningPhase5.durationText(prior))"
                if diff >= 15 {
                    line += "，长约 \(Int(diff.rounded())) 分钟。"
                } else if diff <= -15 {
                    line += "，短约 \(Int((-diff).rounded())) 分钟。"
                } else {
                    line += "，基本接近（相差不到 15 分钟）。"
                }
            } else {
                line = "最近一个完整季度与上一个完整季度各满 12 夜才比较时长；记录不足不硬算。"
            }
            line += "本季度至今只含截至昨日的醒来日、不与整季比；逐季差只描述记录到的时长，不代表睡得好坏，没有记录不等于没睡好。"
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在季度窗口外，未计入季度。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    // MARK: - 效率季度（季内三月拆分）

    public struct QuarterEfficiencySplit: Equatable, Sendable {
        public let label: String
        public let isCurrentQuarter: Bool
        public let nights: Int
        /// 效率中位数 0...1（睡着 ÷ 首末样本跨度）；无记录为 nil。
        public let medianEfficiency: Double?
        /// 季内首月/次月/末月效率中位数（3 项）；无记录为 nil。
        public let monthMedianEfficiencies: [Double?]

        public var lineText: String {
            guard let median = medianEfficiency else {
                return "\(label)：没有记录到主睡眠。"
            }
            var line = "\(label)：\(nights) 夜，效率中位约 \(Int((median * 100).rounded()))%"
            let names = ["首月", "次月", "末月"]
            let parts = zip(names, monthMedianEfficiencies).compactMap { name, value in
                value.map { "\(name)醒来中位 \(Int(($0 * 100).rounded()))%" }
            }
            if !parts.isEmpty {
                line += "（" + parts.joined(separator: "、") + "）"
            }
            return line + "。"
        }
    }

    public struct EfficiencyQuarterlySplitCalendar: Equatable, Sendable {
        /// 3 个完整季度（旧→新）+ 本季度至今，共 4 项。
        public let quarters: [QuarterEfficiencySplit]
        /// 最近一个完整季度 / 上一个完整季度逐夜效率合并中位数；
        /// 各 <12 夜为 nil。
        public let recentMedian: Double?
        public let priorMedian: Double?
        public let outsideWindowNights: Int
        public let futureExcluded: Int

        public var summaryLine: String {
            var line: String
            if let recent = recentMedian, let prior = priorMedian {
                let diffPoints = (recent - prior) * 100
                line = "最近一个完整季度效率中位 \(Int((recent * 100).rounded()))%，上一个完整季度 \(Int((prior * 100).rounded()))%"
                if diffPoints >= 2 {
                    line += "，时段内睡着占比高约 \(String(format: "%.1f", diffPoints)) 个百分点。"
                } else if diffPoints <= -2 {
                    line += "，时段内睡着占比低约 \(String(format: "%.1f", -diffPoints)) 个百分点。"
                } else {
                    line += "，基本接近（相差不到 2 个百分点）。"
                }
            } else {
                line = "最近一个完整季度与上一个完整季度各满 12 夜才比较睡眠效率；记录不足不硬算。"
            }
            line += "效率是主睡眠时段内睡着占比、不是卧床效率；季内逐月差只提示记录差异，本季度至今不与整季比。"
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在季度窗口外，未计入季度。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    public struct Report: Equatable, Sendable {
        public let durationCalendar: DurationQuarterlyCalendar
        public let efficiencyCalendar: EfficiencyQuarterlySplitCalendar
    }

    public static func evaluate(_ samples: [SleepInterval], endingAt now: Date,
                                calendar: Calendar = .current) -> Report {
        let today = calendar.startOfDay(for: now)
        // 会话：非清醒分期间隔 <2 小时归一段（与三至八期一致）。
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

        // 季度：3 个完整自然季度 + 本季度至今，按醒来日归季。
        let currentMonth = calendar.component(.month, from: today)
        let quarterFirstMonth = ((currentMonth - 1) / 3) * 3 + 1
        let currentQuarterStart = calendar.date(from: DateComponents(
            year: calendar.component(.year, from: today),
            month: quarterFirstMonth, day: 1)) ?? today
        let quarterStarts: [Date] = (0...3).compactMap {
            calendar.date(byAdding: .month, value: ($0 - 3) * 3,
                          to: currentQuarterStart)
        }
        let windowStart = quarterStarts.first ?? currentQuarterStart
        let outsideWindowNights = nights.filter { $0.key < windowStart }.count

        var durationQuarters: [QuarterDuration] = []
        var efficiencyQuarters: [QuarterEfficiencySplit] = []
        var recentDurations: [Double] = []
        var priorDurations: [Double] = []
        var recentEfficiencies: [Double] = []
        var priorEfficiencies: [Double] = []
        for (index, start) in quarterStarts.enumerated() {
            guard let end = calendar.date(byAdding: .month, value: 3, to: start)
            else { continue }
            let quarterNights = nights.filter { $0.key >= start && $0.key < end }
            func monthIndex(_ day: Date) -> Int {
                let month = calendar.component(.month, from: day)
                let startMonth = calendar.component(.month, from: start)
                return (month - startMonth + 12) % 12
            }
            func efficiency(
                _ night: (key: Date, value: (start: Date, end: Date, asleepSeconds: TimeInterval))
            ) -> Double {
                let span = night.value.end.timeIntervalSince(night.value.start)
                return span > 0 ? min(1, night.value.asleepSeconds / span) : 0
            }
            let durations = quarterNights.map { $0.value.asleepSeconds / 60 }
            let efficiencies = quarterNights.map(efficiency)
            let monthDurations: [Double?] = (0...2).map { offset in
                SleepActivityInsights.median(quarterNights
                    .filter { monthIndex($0.key) == offset }
                    .map { $0.value.asleepSeconds / 60 })
            }
            let monthEfficiencies: [Double?] = (0...2).map { offset in
                SleepActivityInsights.median(quarterNights
                    .filter { monthIndex($0.key) == offset }
                    .map(efficiency))
            }
            if index == 1 {
                priorDurations = durations
                priorEfficiencies = efficiencies
            } else if index == 2 {
                recentDurations = durations
                recentEfficiencies = efficiencies
            }
            let year = calendar.component(.year, from: start)
            let quarter = (calendar.component(.month, from: start) - 1) / 3 + 1
            let base = "\(year)年第\(quarter)季度"
            let label = index == 3 ? "本季度至今（\(base)）" : base
            durationQuarters.append(QuarterDuration(
                label: label,
                isCurrentQuarter: index == 3,
                nights: durations.count,
                medianMinutes: SleepActivityInsights.median(durations),
                monthMedianMinutes: monthDurations))
            efficiencyQuarters.append(QuarterEfficiencySplit(
                label: label,
                isCurrentQuarter: index == 3,
                nights: efficiencies.count,
                medianEfficiency: SleepActivityInsights.median(efficiencies),
                monthMedianEfficiencies: monthEfficiencies))
        }
        let durationEnough = recentDurations.count >= 12 && priorDurations.count >= 12
        let efficiencyEnough = recentEfficiencies.count >= 12
            && priorEfficiencies.count >= 12
        return Report(
            durationCalendar: DurationQuarterlyCalendar(
                quarters: durationQuarters,
                recentMedianMinutes: durationEnough
                    ? SleepActivityInsights.median(recentDurations) : nil,
                priorMedianMinutes: durationEnough
                    ? SleepActivityInsights.median(priorDurations) : nil,
                outsideWindowNights: outsideWindowNights,
                futureExcluded: futureExcluded),
            efficiencyCalendar: EfficiencyQuarterlySplitCalendar(
                quarters: efficiencyQuarters,
                recentMedian: efficiencyEnough
                    ? SleepActivityInsights.median(recentEfficiencies) : nil,
                priorMedian: efficiencyEnough
                    ? SleepActivityInsights.median(priorEfficiencies) : nil,
                outsideWindowNights: outsideWindowNights,
                futureExcluded: futureExcluded))
    }
}
