import Foundation

/// Build 121 线A：睡眠深化十期——时长年度、效率年度（年内四季拆分）。
/// 主睡眠口径与三至九期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟、只算完整日，今天醒来的不进）。
/// 年度口径与十期把脉/全景一致：上一完整自然年 + 本年至今（本年只含
/// 截至昨日的醒来日，单列、不与整年比），按醒来日归年；年内按
/// 第 1–4 季度拆分。数据来自同源查询（已扩至约 800 天以完整覆盖
/// 上一自然年），窗口外记录单列不进年度；没有记录不等于没睡好。
/// 只和自己比，不打分、不作医学判定。
public enum SleepDeepeningPhase10 {

    // MARK: - 时长年度

    public struct YearDuration: Equatable, Sendable {
        /// 如「2025年」；本年标注「本年至今（2026年）」。
        public let label: String
        public let isCurrentYear: Bool
        public let nights: Int
        /// 主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?
        /// 年内第 1–4 季度醒来时长中位数（4 项）；无记录为 nil。
        public let quarterMedianMinutes: [Double?]

        public var lineText: String {
            guard let median = medianMinutes else {
                return "\(label)：没有记录到主睡眠。"
            }
            var line = "\(label)：\(nights) 夜，时长中位约 \(SleepDeepeningPhase5.durationText(median))"
            let names = ["第1季度", "第2季度", "第3季度", "第4季度"]
            let parts = zip(names, quarterMedianMinutes).compactMap { name, value in
                value.map { "\(name)醒来中位 \(SleepDeepeningPhase5.durationText($0))" }
            }
            if !parts.isEmpty {
                line += "（" + parts.joined(separator: "、") + "）"
            }
            return line + "。"
        }
    }

    public struct DurationAnnualCalendar: Equatable, Sendable {
        /// 上一完整自然年 + 本年至今，共 2 项（旧→新）。
        public let years: [YearDuration]
        /// 窗口外（更早）主睡眠夜数，不进年度。
        public let outsideWindowNights: Int
        public let futureExcluded: Int

        public var summaryLine: String {
            var line = "本年至今只含截至昨日的醒来日、本年还没过完，单独列出不与整年比；"
            line += "逐年差只描述记录到的时长，不代表睡得好坏，没有记录不等于没睡好。"
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在年度窗口外，未计入年度。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    // MARK: - 效率年度（年内四季拆分）

    public struct YearEfficiencySplit: Equatable, Sendable {
        public let label: String
        public let isCurrentYear: Bool
        public let nights: Int
        /// 效率中位数 0...1（睡着 ÷ 首末样本跨度）；无记录为 nil。
        public let medianEfficiency: Double?
        /// 年内第 1–4 季度效率中位数（4 项）；无记录为 nil。
        public let quarterMedianEfficiencies: [Double?]

        public var lineText: String {
            guard let median = medianEfficiency else {
                return "\(label)：没有记录到主睡眠。"
            }
            var line = "\(label)：\(nights) 夜，效率中位约 \(Int((median * 100).rounded()))%"
            let names = ["第1季度", "第2季度", "第3季度", "第4季度"]
            let parts = zip(names, quarterMedianEfficiencies).compactMap { name, value in
                value.map { "\(name)醒来中位 \(Int(($0 * 100).rounded()))%" }
            }
            if !parts.isEmpty {
                line += "（" + parts.joined(separator: "、") + "）"
            }
            return line + "。"
        }
    }

    public struct EfficiencyAnnualSplitCalendar: Equatable, Sendable {
        /// 上一完整自然年 + 本年至今，共 2 项（旧→新）。
        public let years: [YearEfficiencySplit]
        public let outsideWindowNights: Int
        public let futureExcluded: Int

        public var summaryLine: String {
            var line = "效率是主睡眠时段内睡着占比、不是卧床效率；"
            line += "年内逐季差只提示记录差异，本年至今不与整年比，没有记录不等于当时没睡好。"
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在年度窗口外，未计入年度。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    public struct Report: Equatable, Sendable {
        public let durationCalendar: DurationAnnualCalendar
        public let efficiencyCalendar: EfficiencyAnnualSplitCalendar
    }

    public static func evaluate(_ samples: [SleepInterval], endingAt now: Date,
                                calendar: Calendar = .current) -> Report {
        let today = calendar.startOfDay(for: now)
        // 会话：非清醒分期间隔 <2 小时归一段（与三至九期一致）。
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

        // 年度：上一完整自然年 + 本年至今，按醒来日归年。
        let currentYearStart = calendar.date(from: DateComponents(
            year: calendar.component(.year, from: today),
            month: 1, day: 1)) ?? today
        let yearStarts: [Date] = [-1, 0].compactMap {
            calendar.date(byAdding: .year, value: $0, to: currentYearStart)
        }
        let windowStart = yearStarts.first ?? currentYearStart
        let outsideWindowNights = nights.filter { $0.key < windowStart }.count

        var durationYears: [YearDuration] = []
        var efficiencyYears: [YearEfficiencySplit] = []
        for (index, start) in yearStarts.enumerated() {
            guard let end = calendar.date(byAdding: .year, value: 1, to: start)
            else { continue }
            let yearNights = nights.filter { $0.key >= start && $0.key < end }
            func quarterIndex(_ day: Date) -> Int {
                (calendar.component(.month, from: day) - 1) / 3
            }
            func efficiency(
                _ night: (key: Date, value: (start: Date, end: Date, asleepSeconds: TimeInterval))
            ) -> Double {
                let span = night.value.end.timeIntervalSince(night.value.start)
                return span > 0 ? min(1, night.value.asleepSeconds / span) : 0
            }
            let durations = yearNights.map { $0.value.asleepSeconds / 60 }
            let efficiencies = yearNights.map(efficiency)
            let quarterDurations: [Double?] = (0...3).map { offset in
                SleepActivityInsights.median(yearNights
                    .filter { quarterIndex($0.key) == offset }
                    .map { $0.value.asleepSeconds / 60 })
            }
            let quarterEfficiencies: [Double?] = (0...3).map { offset in
                SleepActivityInsights.median(yearNights
                    .filter { quarterIndex($0.key) == offset }
                    .map(efficiency))
            }
            let year = calendar.component(.year, from: start)
            let base = "\(year)年"
            let isCurrent = index == yearStarts.count - 1
            let label = isCurrent ? "本年至今（\(base)）" : base
            durationYears.append(YearDuration(
                label: label,
                isCurrentYear: isCurrent,
                nights: durations.count,
                medianMinutes: SleepActivityInsights.median(durations),
                quarterMedianMinutes: quarterDurations))
            efficiencyYears.append(YearEfficiencySplit(
                label: label,
                isCurrentYear: isCurrent,
                nights: efficiencies.count,
                medianEfficiency: SleepActivityInsights.median(efficiencies),
                quarterMedianEfficiencies: quarterEfficiencies))
        }
        return Report(
            durationCalendar: DurationAnnualCalendar(
                years: durationYears,
                outsideWindowNights: outsideWindowNights,
                futureExcluded: futureExcluded),
            efficiencyCalendar: EfficiencyAnnualSplitCalendar(
                years: efficiencyYears,
                outsideWindowNights: outsideWindowNights,
                futureExcluded: futureExcluded))
    }
}
