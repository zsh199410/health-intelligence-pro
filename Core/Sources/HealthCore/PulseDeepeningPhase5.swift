import Foundation

/// Build 95 pulse deepening phase 5: signal quality across natural
/// seasons and a weekly calendar of round-to-round consistency.
/// Pure description of recorded sessions only — quality reflects
/// coverage, light shielding and measurement state, never health
/// or medical accuracy, and no composite score is produced.
/// Sessions are counted once each (the caller groups rounds within
/// three hours, same as phase 3); seasons and weeks without records
/// are named as missing, never filled with zero-quality stand-ins.
public enum PulseDeepeningPhase5 {

    public typealias Session = PulseDeepeningPhase3.Session

    // MARK: - Seasonal quality trend

    public struct SeasonQuality: Equatable, Sendable {
        /// e.g. "2026年秋（9–11月）"; the current season is marked.
        public let label: String
        public let isCurrentSeason: Bool
        public let sessionCount: Int
        /// Sessions graded medium or better.
        public let usableCount: Int
        public let lowCount: Int
        public let unavailableCount: Int
        /// Usable share; nil when the season has no sessions
        /// (missing, not zero quality).
        public let usableShare: Double?
    }

    public struct SeasonalQualityTrend: Equatable, Sendable {
        /// Five season instances, oldest first: the same season last
        /// year through the current (partial) season.
        public let seasons: [SeasonQuality]
        public let futureExcluded: Int
        public var textLines: [String] {
            let recorded = seasons.filter { $0.sessionCount > 0 }
            guard !recorded.isEmpty else {
                return ["质量季节趋势：最近五个季节还没有把脉记录，"
                    + "没有记录不代表信号质量差；跨季测几次后这里会看可用占比随季节的变化。"]
            }
            var lines = ["质量季节趋势（自然季：春 3–5 月、夏 6–8 月、"
                + "秋 9–11 月、冬 12–2 月；可用指信号质量中及以上）："]
            for season in seasons.reversed() {
                let prefix = season.isCurrentSeason ? "本季 " : ""
                if season.sessionCount == 0 {
                    lines.append(prefix + season.label + "没有记录。")
                } else {
                    var line = prefix + season.label + " "
                        + String(season.sessionCount) + " 次"
                    if let share = season.usableShare {
                        line += "，可用占 " + pct(share)
                    }
                    if season.lowCount > 0 {
                        line += "，偏低 " + String(season.lowCount) + " 次"
                    }
                    if season.unavailableCount > 0 {
                        line += "，无有效采集 "
                            + String(season.unavailableCount) + " 次"
                    }
                    lines.append(line + "。")
                }
            }
            if let current = seasons.last,
               let previous = seasons.dropLast().last {
                lines.append(comparisonLine(
                    current: current, other: previous, otherName: "上一季"))
            }
            if let current = seasons.last, let lastYear = seasons.first,
               seasons.count == 5 {
                lines.append(comparisonLine(
                    current: current, other: lastYear, otherName: "去年同季"))
            }
            lines.append("质量随季节变化多半和手部温度、皮肤干湿、遮光与"
                + "测量状态有关，只看手法稳定性，不代表身体好坏，"
                + "也不证明医学准确性。")
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private func comparisonLine(current: SeasonQuality,
                                    other: SeasonQuality,
                                    otherName: String) -> String {
            guard current.sessionCount >= 3, other.sessionCount >= 3,
                  let currentShare = current.usableShare,
                  let otherShare = other.usableShare else {
                return "本季与" + otherName
                    + "还不能比（两边都要满 3 次记录），先不下结论。"
            }
            let deltaPoints = (currentShare - otherShare) * 100
            let deltaText: String
            if abs(deltaPoints) < 5 {
                deltaText = "两边基本接近"
            } else if deltaPoints > 0 {
                deltaText = "本季高 " + num(deltaPoints) + " 个百分点"
            } else {
                deltaText = "本季低 " + num(-deltaPoints) + " 个百分点"
            }
            return "本季与" + otherName + "比：可用占比 " + pct(otherShare)
                + " → " + pct(currentShare) + "，" + deltaText + "。"
        }
    }

    private struct SeasonStart {
        let year: Int
        let month: Int  // 3, 6, 9 or 12
        var name: String {
            switch month {
            case 3: return "春"
            case 6: return "夏"
            case 9: return "秋"
            default: return "冬"
            }
        }
        var monthsText: String {
            switch month {
            case 3: return "3–5月"
            case 6: return "6–8月"
            case 9: return "9–11月"
            default: return "12–2月"
            }
        }
        var label: String {
            String(year) + "年" + name + "（" + monthsText + "）"
        }
    }

    private static func seasonStart(of date: Date,
                                    calendar: Calendar) -> SeasonStart {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        switch month {
        case 3...5: return SeasonStart(year: year, month: 3)
        case 6...8: return SeasonStart(year: year, month: 6)
        case 9...11: return SeasonStart(year: year, month: 9)
        case 12: return SeasonStart(year: year, month: 12)
        default: return SeasonStart(year: year - 1, month: 12)
        }
    }

    /// The current season plus the four before it, so the first entry
    /// is the same season last year. Future-dated sessions are
    /// excluded and counted, never silently dropped.
    public static func seasonalQualityTrend(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> SeasonalQualityTrend {
        let current = seasonStart(of: now, calendar: calendar)
        guard let currentStart = calendar.date(from: DateComponents(
            year: current.year, month: current.month, day: 1)) else {
            return SeasonalQualityTrend(seasons: [], futureExcluded: 0)
        }
        var starts: [(info: SeasonStart, start: Date, end: Date)] = []
        for offset in stride(from: 4, through: 0, by: -1) {
            guard let start = calendar.date(
                byAdding: .month, value: -3 * offset, to: currentStart),
                  let end = calendar.date(byAdding: .month, value: 3,
                                          to: start) else { continue }
            starts.append((seasonStart(of: start, calendar: calendar),
                           start, end))
        }
        var future = 0
        for session in sessions where session.date > now { future += 1 }
        let seasons = starts.enumerated().map { index, entry in
            let inSeason = sessions.filter {
                $0.date >= entry.start && $0.date < entry.end
                    && $0.date <= now
            }
            let usable = inSeason.filter {
                $0.tier == .high || $0.tier == .medium
            }.count
            return SeasonQuality(
                label: entry.info.label,
                isCurrentSeason: index == starts.count - 1,
                sessionCount: inSeason.count,
                usableCount: usable,
                lowCount: inSeason.filter { $0.tier == .low }.count,
                unavailableCount: inSeason.filter {
                    $0.tier == .unavailable
                }.count,
                usableShare: inSeason.isEmpty ? nil
                    : Double(usable) / Double(inSeason.count))
        }
        return SeasonalQualityTrend(seasons: seasons,
                                    futureExcluded: future)
    }

    // MARK: - Weekly consistency calendar

    /// One grouped session with its individual round rates. A single
    /// valid round has no consistency to present and is counted as
    /// single-round, never dressed up as consistent.
    public struct RoundSession: Equatable, Sendable {
        public let date: Date
        public let roundRates: [Double]
        public init(date: Date, roundRates: [Double]) {
            self.date = date
            self.roundRates = roundRates
        }
        /// Round-to-round spread; nil below two valid rounds.
        /// Thresholds match PulseReportQuality.consistency grades:
        /// at most 3 很一致, at most 5 基本一致.
        public var spread: Double? {
            let rates = roundRates.filter { $0.isFinite && $0 > 0 }
            guard rates.count >= 2, rates.count == roundRates.count,
                  let low = rates.min(), let high = rates.max()
            else { return nil }
            return high - low
        }
    }

    public struct WeekConsistency: Equatable, Sendable {
        public let weekStart: Date
        public let isCurrentWeek: Bool
        public let sessionCount: Int
        /// Sessions with at least two valid rounds.
        public let multiRoundCount: Int
        /// Multi-round sessions whose spread is at most 5 次/分.
        public let consistentCount: Int
        /// Multi-round sessions whose spread is at most 3 次/分.
        public let veryConsistentCount: Int
        /// Median spread; nil below two multi-round sessions.
        public let medianSpread: Double?
    }

    public struct ConsistencyCalendar: Equatable, Sendable {
        /// Eight complete natural weeks plus the current (partial)
        /// week, oldest first; the current week is never compared
        /// against complete weeks.
        public let weeks: [WeekConsistency]
        public let futureExcluded: Int
        public var textLines: [String] {
            let recorded = weeks.filter { $0.sessionCount > 0 }
            guard !recorded.isEmpty else {
                return ["三轮一致性周历：近 8 个整周及本周还没有把脉记录，"
                    + "没有记录不代表一致性差。"]
            }
            var lines = ["三轮一致性周历（近 8 个整周及本周至今，轮间最大差不超过 "
                + "5 次/分算基本一致、不超过 3 次/分算很一致）："]
            for week in weeks.reversed() {
                lines.append(weekLine(week))
            }
            let complete = weeks.filter { !$0.isCurrentWeek }
            let recent = Array(complete.suffix(4))
            let prior = Array(complete.prefix(4))
            let recentMulti = recent.reduce(0) { $0 + $1.multiRoundCount }
            let priorMulti = prior.reduce(0) { $0 + $1.multiRoundCount }
            if recentMulti >= 3, priorMulti >= 3,
               let recentShare = pooledShare(recent),
               let priorShare = pooledShare(prior) {
                let deltaPoints = (recentShare - priorShare) * 100
                if abs(deltaPoints) < 5 {
                    lines.append("最近 4 个整周基本一致占比与此前 4 周接近（"
                        + pct(priorShare) + " → " + pct(recentShare) + "）。")
                } else if deltaPoints > 0 {
                    lines.append("最近 4 个整周基本一致占比比此前 4 周提高 "
                        + num(deltaPoints) + " 个百分点（"
                        + pct(priorShare) + " → " + pct(recentShare)
                        + "），轮间更稳了。")
                } else {
                    lines.append("最近 4 个整周基本一致占比比此前 4 周降低 "
                        + num(-deltaPoints) + " 个百分点（"
                        + pct(priorShare) + " → " + pct(recentShare)
                        + "）；看看是不是覆盖、遮光或测量状态变了，"
                        + "差异大时以复测为准，不强行平均。")
                }
            } else {
                lines.append("整周多轮记录还不够（最近 4 周 "
                    + String(recentMulti) + " 次、此前 4 周 "
                    + String(priorMulti)
                    + " 次，各满 3 次后才比较），先不下结论。")
            }
            lines.append("轮间差只说明重复测量的一致程度，"
                + "不证明医学准确性。")
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private func weekLine(_ week: WeekConsistency) -> String {
            let label = week.isCurrentWeek ? "本周至今" : "一周"
            guard week.sessionCount > 0 else {
                return label + "没有记录。"
            }
            var line = label + " " + String(week.sessionCount) + " 次"
            if week.multiRoundCount == 0 {
                return line + "，都是单轮，没有轮间一致性可看。"
            }
            line += "，多轮 " + String(week.multiRoundCount)
                + " 次中基本一致 " + String(week.consistentCount) + " 次"
            if week.veryConsistentCount > 0 {
                line += "（其中很一致 "
                    + String(week.veryConsistentCount) + " 次）"
            }
            if let medianSpread = week.medianSpread {
                line += "，轮间最大差中位数 " + num(medianSpread) + " 次/分"
            }
            let single = week.sessionCount - week.multiRoundCount
            if single > 0 {
                line += "，另有单轮 " + String(single) + " 次"
            }
            return line + "。"
        }

        private func pooledShare(_ weeks: [WeekConsistency]) -> Double? {
            let multi = weeks.reduce(0) { $0 + $1.multiRoundCount }
            guard multi > 0 else { return nil }
            let consistent = weeks.reduce(0) { $0 + $1.consistentCount }
            return Double(consistent) / Double(multi)
        }
    }

    /// Eight complete natural weeks plus the current (partial) week.
    /// Week start follows the calendar's firstWeekday. Future-dated
    /// sessions are excluded and counted.
    public static func consistencyCalendar(
        sessions: [RoundSession], now: Date,
        calendar: Calendar = .current
    ) -> ConsistencyCalendar {
        let currentWeekStart = weekStart(of: now, calendar: calendar)
        var future = 0
        for session in sessions where session.date > now { future += 1 }
        var weeks: [WeekConsistency] = []
        for offset in stride(from: 8, through: 0, by: -1) {
            guard let start = calendar.date(
                byAdding: .day, value: -7 * offset,
                to: currentWeekStart),
                  let end = calendar.date(byAdding: .day, value: 7,
                                          to: start) else { continue }
            let inWeek = sessions.filter {
                $0.date >= start && $0.date < end && $0.date <= now
            }
            let spreads = inWeek.compactMap(\.spread)
            weeks.append(WeekConsistency(
                weekStart: start, isCurrentWeek: offset == 0,
                sessionCount: inWeek.count,
                multiRoundCount: spreads.count,
                consistentCount: spreads.filter { $0 <= 5 }.count,
                veryConsistentCount: spreads.filter { $0 <= 3 }.count,
                medianSpread: spreads.count >= 2 ? median(spreads) : nil))
        }
        return ConsistencyCalendar(weeks: weeks, futureExcluded: future)
    }

    private static func weekStart(of date: Date,
                                  calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: day)
        let delta = (weekday - calendar.firstWeekday + 7) % 7
        return calendar.date(byAdding: .day, value: -delta, to: day)
            ?? day
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count % 2 == 0
            ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    private static func num(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value))
            ?? String(value)
    }

    private static func pct(_ fraction: Double) -> String {
        num(fraction * 100) + "%"
    }
}
