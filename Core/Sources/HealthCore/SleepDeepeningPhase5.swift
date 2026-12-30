import Foundation

/// Build 96 线A：睡眠深化五期——时长季节趋势、效率周历。
/// 主睡眠口径与三、四期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟、只算完整日，今天醒来的不进）。
/// 数据来自月历同源约 186 天查询：更早季节可能只有部分记录甚至没有，
/// 没有记录不等于当时没睡好；只和自己比，不打分、不作医学判定。
public enum SleepDeepeningPhase5 {

    // MARK: - 时长季节趋势

    public struct SeasonDuration: Equatable, Sendable {
        /// 如「2026年冬（12–2月）」；冬季按 12 月所在年命名。
        public let label: String
        public let isCurrentSeason: Bool
        public let nights: Int
        /// 主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?

        public var lineText: String {
            guard let median = medianMinutes else {
                return "\(label)\(isCurrentSeason ? "（本季至今）" : "")：没有记录到主睡眠。"
            }
            return "\(label)\(isCurrentSeason ? "（本季至今）" : "")：\(nights) 夜，时长中位约 \(durationText(median))。"
        }
    }

    public struct SeasonalDurationTrend: Equatable, Sendable {
        /// 五个季节实例，最早为去年同季，末为本季（未过完）。
        public let seasons: [SeasonDuration]
        public let futureExcluded: Int

        public var summaryLine: String {
            guard seasons.count == 5 else { return "季节数据不足，先不判断。" }
            var parts: [String] = []
            parts.append(comparison(current: seasons[4], other: seasons[3],
                                    otherName: "上一季"))
            parts.append(comparison(current: seasons[4], other: seasons[0],
                                    otherName: "去年同季"))
            var line = parts.joined(separator: "；") + "。"
            line += "本季还没过完、夜数与整季不能直接比；季节差只描述记录到的时长，不代表睡得好坏。"
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }

        private func comparison(current: SeasonDuration, other: SeasonDuration,
                                otherName: String) -> String {
            guard current.nights >= 7, other.nights >= 7,
                  let currentMedian = current.medianMinutes,
                  let otherMedian = other.medianMinutes else {
                return "本季与\(otherName)各满 7 夜才比较时长（本季 \(current.nights) 夜、\(otherName) \(other.nights) 夜）"
            }
            let diff = currentMedian - otherMedian
            if diff >= 15 {
                return "本季时长中位比\(otherName)长约 \(Int(diff.rounded())) 分钟"
            }
            if diff <= -15 {
                return "本季时长中位比\(otherName)短约 \(Int((-diff).rounded())) 分钟"
            }
            return "本季时长中位与\(otherName)基本接近（相差不到 15 分钟）"
        }
    }

    // MARK: - 效率周历

    public struct WeekEfficiency: Equatable, Sendable {
        /// 如「12月7日那周」；本周标注「本周至今」。
        public let label: String
        public let isCurrentWeek: Bool
        public let nights: Int
        /// 效率中位数 0...1（睡着 ÷ 首末样本跨度）；无记录为 nil。
        public let medianEfficiency: Double?

        public var lineText: String {
            guard let median = medianEfficiency else {
                return "\(label)：没有记录到主睡眠。"
            }
            return "\(label)：\(nights) 夜，效率中位约 \(Int((median * 100).rounded()))%。"
        }
    }

    public struct EfficiencyWeeklyCalendar: Equatable, Sendable {
        /// 8 个完整周（旧→新）+ 本周至今，共 9 项。
        public let weeks: [WeekEfficiency]
        /// 近 4 个完整周 / 此前 4 个完整周逐夜效率中位数；
        /// 各 <8 夜为 nil。
        public let recentMedian: Double?
        public let priorMedian: Double?
        public let futureExcluded: Int

        public var summaryLine: String {
            guard let recent = recentMedian, let prior = priorMedian else {
                return "近 4 个完整周与此前 4 个完整周各满 8 夜才比较睡眠效率；记录不足不硬算，本周至今不与整周比。"
            }
            let diffPoints = (recent - prior) * 100
            var line = "近 4 个完整周效率中位 \(Int((recent * 100).rounded()))%，此前 4 个完整周 \(Int((prior * 100).rounded()))%"
            if diffPoints >= 2 {
                line += "，时段内睡着占比高约 \(String(format: "%.1f", diffPoints)) 个百分点。"
            } else if diffPoints <= -2 {
                line += "，时段内睡着占比低约 \(String(format: "%.1f", -diffPoints)) 个百分点。"
            } else {
                line += "，基本接近。"
            }
            line += "效率是主睡眠时段内睡着占比、不是卧床效率，只看自己的变化。"
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    public struct Report: Equatable, Sendable {
        public let seasonalDuration: SeasonalDurationTrend
        public let efficiencyCalendar: EfficiencyWeeklyCalendar
    }

    static func durationText(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return "\(total / 60) 小时 \(total % 60) 分钟"
    }

    public static func evaluate(_ samples: [SleepInterval], endingAt now: Date,
                                calendar: Calendar = .current) -> Report {
        let today = calendar.startOfDay(for: now)
        // 会话：非清醒分期间隔 <2 小时归一段（与三、四期一致）。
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

        // 季节：春 3–5 / 夏 6–8 / 秋 9–11 / 冬 12–2 月（与把脉五期同口径）。
        func seasonStart(of date: Date) -> Date {
            let parts = calendar.dateComponents([.year, .month], from: date)
            let year = parts.year ?? 0, month = parts.month ?? 1
            let startMonth: Int, startYear: Int
            switch month {
            case 3...5: startMonth = 3; startYear = year
            case 6...8: startMonth = 6; startYear = year
            case 9...11: startMonth = 9; startYear = year
            case 12: startMonth = 12; startYear = year
            default: startMonth = 12; startYear = year - 1 // 1–2 月属上年冬
            }
            return calendar.date(from: DateComponents(
                year: startYear, month: startMonth, day: 1)) ?? today
        }
        func seasonLabel(start: Date) -> String {
            let parts = calendar.dateComponents([.year, .month], from: start)
            let name: String, months: String
            switch parts.month ?? 1 {
            case 3: name = "春"; months = "3–5月"
            case 6: name = "夏"; months = "6–8月"
            case 9: name = "秋"; months = "9–11月"
            default: name = "冬"; months = "12–2月"
            }
            return "\(parts.year ?? 0)年\(name)（\(months)）"
        }
        let currentSeasonStart = seasonStart(of: today)
        var seasons: [SeasonDuration] = []
        for offset in stride(from: -12, through: 0, by: 3) {
            guard let start = calendar.date(byAdding: .month, value: offset,
                                            to: currentSeasonStart),
                  let end = calendar.date(byAdding: .month, value: 3, to: start)
            else { continue }
            let durations = nights
                .filter { $0.key >= start && $0.key < end }
                .map { $0.value.asleepSeconds / 60 }
            seasons.append(SeasonDuration(
                label: seasonLabel(start: start),
                isCurrentSeason: offset == 0,
                nights: durations.count,
                medianMinutes: SleepActivityInsights.median(durations)))
        }

        // 效率周历：周一起始，8 个完整周 + 本周至今。
        let weekday = calendar.component(.weekday, from: today) // 1=周日
        let daysSinceMonday = (weekday + 5) % 7
        let currentWeekStart = calendar.date(
            byAdding: .day, value: -daysSinceMonday, to: today) ?? today
        var weeks: [WeekEfficiency] = []
        var recentEfficiencies: [Double] = []
        var priorEfficiencies: [Double] = []
        for index in 0..<9 {
            guard let start = calendar.date(byAdding: .day,
                                            value: -7 * (8 - index),
                                            to: currentWeekStart),
                  let end = calendar.date(byAdding: .day, value: 7, to: start)
            else { continue }
            let efficiencies = nights
                .filter { $0.key >= start && $0.key < end }
                .map { night -> Double in
                    let span = night.value.end.timeIntervalSince(night.value.start)
                    return span > 0 ? min(1, night.value.asleepSeconds / span) : 0
                }
            if index < 4 {
                priorEfficiencies += efficiencies
            } else if index < 8 {
                recentEfficiencies += efficiencies
            }
            let parts = calendar.dateComponents([.month, .day], from: start)
            weeks.append(WeekEfficiency(
                label: index == 8 ? "本周至今"
                    : "\(parts.month ?? 0)月\(parts.day ?? 0)日那周",
                isCurrentWeek: index == 8,
                nights: efficiencies.count,
                medianEfficiency: SleepActivityInsights.median(efficiencies)))
        }
        let enough = recentEfficiencies.count >= 8 && priorEfficiencies.count >= 8
        return Report(
            seasonalDuration: SeasonalDurationTrend(
                seasons: seasons, futureExcluded: futureExcluded),
            efficiencyCalendar: EfficiencyWeeklyCalendar(
                weeks: weeks,
                recentMedian: enough
                    ? SleepActivityInsights.median(recentEfficiencies) : nil,
                priorMedian: enough
                    ? SleepActivityInsights.median(priorEfficiencies) : nil,
                futureExcluded: futureExcluded))
    }
}
