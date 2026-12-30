import Foundation

/// Build 105 pulse deepening phase 7: weekly calendars for pulse
/// rate and signal quality — the last eight complete calendar
/// weeks plus the current week so far, listed separately and
/// never compared with a full week. Pure description of recorded
/// sessions only (caller groups rounds within three hours, same
/// as phase 3); a week with no record is missing, not zero rate
/// or zero quality, weekly differences do not prove change in
/// the body, quality reflects coverage, light shielding and
/// measurement state, and no composite score is produced.
public enum PulseDeepeningPhase7 {

    public typealias Session = PulseDeepeningPhase3.Session

    /// Starts of the eight complete weeks followed by the current
    /// week start, oldest first.
    private static func weekStarts(now: Date,
                                   calendar: Calendar) -> [Date] {
        let current = calendar.dateInterval(
            of: .weekOfYear, for: now)?.start
            ?? calendar.startOfDay(for: now)
        return (0...8).compactMap {
            calendar.date(byAdding: .weekOfYear, value: $0 - 8,
                          to: current)
        }
    }

    private static func label(start: Date, isCurrent: Bool,
                              calendar: Calendar) -> String {
        let month = calendar.component(.month, from: start)
        let day = calendar.component(.day, from: start)
        return isCurrent
            ? "本周至今（" + String(month) + "月" + String(day) + "日起）"
            : String(month) + "月" + String(day) + "日起一周"
    }

    private struct Window {
        var byWeek: [[Session]]
        var futureExcluded: Int
        var outsideWindow: Int
    }

    private static func window(sessions: [Session], starts: [Date],
                               now: Date) -> Window {
        var byWeek: [[Session]] = Array(repeating: [], count: starts.count)
        var future = 0
        var outside = 0
        guard let first = starts.first else {
            return Window(byWeek: byWeek, futureExcluded: 0,
                          outsideWindow: sessions.count)
        }
        for session in sessions {
            if session.date > now { future += 1; continue }
            if session.date < first { outside += 1; continue }
            // Last start not after the session owns it; the final
            // bucket is the current week up to `now`.
            var index = starts.count - 1
            while index > 0, session.date < starts[index] {
                index -= 1
            }
            byWeek[index].append(session)
        }
        return Window(byWeek: byWeek, futureExcluded: future,
                      outsideWindow: outside)
    }

    // MARK: - Rate weekly calendar

    public struct RateWeek: Equatable, Sendable {
        public let label: String
        public let isCurrentWeek: Bool
        /// Sessions with a valid rate that week.
        public let ratedCount: Int
        /// Sessions without a valid rate (named, not zero-filled).
        public let unratedCount: Int
        /// Distinct days with a rated session.
        public let ratedDays: Int
        /// Median rate; nil when the week has no rated session.
        public let medianRate: Double?
    }

    public struct RateWeeklyCalendar: Equatable, Sendable {
        /// Eight complete weeks, then the current week so far.
        public let weeks: [RateWeek]
        public let ratedCount: Int
        public let unratedCount: Int
        public let futureExcluded: Int
        public let outsideWindow: Int
        /// Pooled median over the earlier / recent four complete
        /// weeks (not a median of weekly medians).
        public let earlierPooledMedian: Double?
        public let recentPooledMedian: Double?
        public var textLines: [String] {
            guard ratedCount > 0 else {
                var lines = ["脉率周历：最近 8 个完整周和本周至今"
                    + "还没有带脉率的把脉记录，没有记录不代表脉率有问题；"
                    + "测几次后这里会逐周看脉率。"]
                lines += tailLines
                return lines
            }
            var lines = ["脉率周历（8 个完整周逐周带脉率次数与中位数，"
                + "本周至今单列，共 " + String(ratedCount) + " 次）："]
            for week in weeks {
                if week.ratedCount == 0 {
                    lines.append(week.label + "没有带脉率的记录。")
                } else {
                    var line = week.label + " " + String(week.ratedCount)
                        + " 次（" + String(week.ratedDays) + " 天有记录）"
                    if let medianRate = week.medianRate {
                        line += "，脉率中位数 " + num(medianRate) + " 次/分"
                    }
                    lines.append(line + "。")
                }
            }
            lines.append(comparisonLine)
            if unratedCount > 0 {
                lines.append("另有 " + String(unratedCount)
                    + " 次记录没有有效脉率，未计入周历。")
            }
            lines.append("本周还没过完，单独列出不与整周比；"
                + "逐周差不证明身体变化，某一周没记录不等于脉率正常，"
                + "久没测也不代表有问题。")
            lines += tailLines
            return lines
        }

        private var tailLines: [String] {
            var lines: [String] = []
            if outsideWindow > 0 {
                lines.append("更早的 " + String(outsideWindow)
                    + " 次记录不在这 9 周窗口内，未计入周历。")
            }
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private var comparisonLine: String {
            let full = weeks.filter { !$0.isCurrentWeek }
            let earlier = Array(full.prefix(4))
            let recent = Array(full.suffix(4))
            let earlierCount = earlier.reduce(0) { $0 + $1.ratedCount }
            let recentCount = recent.reduce(0) { $0 + $1.ratedCount }
            guard earlierCount >= 3, recentCount >= 3,
                  let earlierMedian = earlierPooledMedian,
                  let recentMedian = recentPooledMedian else {
                return "近 4 个完整周与此前 4 周的带脉率记录还不够"
                    + "（两边各满 3 次后才对照），先不下结论。"
            }
            let delta = recentMedian - earlierMedian
            let deltaText: String
            if abs(delta) < 2 {
                deltaText = "两边基本接近"
            } else if delta > 0 {
                deltaText = "近 4 周高 " + num(delta) + " 次/分"
            } else {
                deltaText = "近 4 周低 " + num(-delta) + " 次/分"
            }
            return "近 4 个完整周与此前 4 周比：带脉率 "
                + String(earlierCount) + " → " + String(recentCount)
                + " 次，脉率中位数 " + num(earlierMedian) + " → "
                + num(recentMedian) + " 次/分，" + deltaText + "。"
        }

    }

    public static func rateWeeklyCalendar(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> RateWeeklyCalendar {
        let starts = weekStarts(now: now, calendar: calendar)
        let grouped = window(sessions: sessions, starts: starts, now: now)
        var weeks: [RateWeek] = []
        var weeklyRates: [[Double]] = []
        for (index, group) in grouped.byWeek.enumerated() {
            let rated = group.filter {
                ($0.rate ?? 0) > 0 && ($0.rate ?? 0).isFinite
            }
            let rates = rated.compactMap(\.rate)
            weeklyRates.append(rates)
            let days = Set(rated.map {
                calendar.startOfDay(for: $0.date)
            }).count
            weeks.append(RateWeek(
                label: label(start: starts[index],
                             isCurrent: index == starts.count - 1,
                             calendar: calendar),
                isCurrentWeek: index == starts.count - 1,
                ratedCount: rated.count,
                unratedCount: group.count - rated.count,
                ratedDays: days,
                medianRate: rates.isEmpty ? nil : median(rates)))
        }
        let earlierRates = weeklyRates.prefix(4).flatMap { $0 }
        let recentRates = weeklyRates.dropFirst(4).prefix(4).flatMap { $0 }
        return RateWeeklyCalendar(
            weeks: weeks,
            ratedCount: weeks.reduce(0) { $0 + $1.ratedCount },
            unratedCount: weeks.reduce(0) { $0 + $1.unratedCount },
            futureExcluded: grouped.futureExcluded,
            outsideWindow: grouped.outsideWindow,
            earlierPooledMedian: earlierRates.isEmpty
                ? nil : median(earlierRates),
            recentPooledMedian: recentRates.isEmpty
                ? nil : median(recentRates))
    }

    // MARK: - Quality weekly calendar

    public struct QualityWeek: Equatable, Sendable {
        public let label: String
        public let isCurrentWeek: Bool
        public let sessionCount: Int
        /// Sessions graded medium or better.
        public let usableCount: Int
        public let lowCount: Int
        public let unavailableCount: Int
        /// Usable share; nil when the week has no sessions
        /// (missing, not zero quality).
        public let usableShare: Double?
    }

    public struct QualityWeeklyCalendar: Equatable, Sendable {
        /// Eight complete weeks, then the current week so far.
        public let weeks: [QualityWeek]
        public let sessionCount: Int
        public let futureExcluded: Int
        public let outsideWindow: Int
        public var textLines: [String] {
            guard sessionCount > 0 else {
                var lines = ["质量周历：最近 8 个完整周和本周至今"
                    + "还没有把脉记录，没有记录不代表信号质量差；"
                    + "测几次后这里会逐周看可用占比。"]
                lines += tailLines
                return lines
            }
            var lines = ["质量周历（8 个完整周逐周次数与可用占比，"
                + "可用指信号质量中及以上，本周至今单列，共 "
                + String(sessionCount) + " 次）："]
            for week in weeks {
                if week.sessionCount == 0 {
                    lines.append(week.label + "没有记录。")
                } else {
                    var line = week.label + " "
                        + String(week.sessionCount) + " 次"
                    if let usable = week.usableShare {
                        line += "，可用占 " + pct(usable)
                    }
                    if week.lowCount > 0 {
                        line += "，偏低 " + String(week.lowCount) + " 次"
                    }
                    if week.unavailableCount > 0 {
                        line += "，无有效采集 "
                            + String(week.unavailableCount) + " 次"
                    }
                    lines.append(line + "。")
                }
            }
            lines.append(comparisonLine)
            lines.append("本周还没过完，单独列出不与整周比；"
                + "质量只看手法稳定性（覆盖、遮光与测量状态），"
                + "逐周差不代表身体好坏，也不证明医学准确性；"
                + "某一周没记录不等于质量正常。")
            lines += tailLines
            return lines
        }

        private var tailLines: [String] {
            var lines: [String] = []
            if outsideWindow > 0 {
                lines.append("更早的 " + String(outsideWindow)
                    + " 次记录不在这 9 周窗口内，未计入周历。")
            }
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private var comparisonLine: String {
            let full = weeks.filter { !$0.isCurrentWeek }
            let earlier = Array(full.prefix(4))
            let recent = Array(full.suffix(4))
            let earlierCount = earlier.reduce(0) { $0 + $1.sessionCount }
            let recentCount = recent.reduce(0) { $0 + $1.sessionCount }
            guard earlierCount >= 3, recentCount >= 3 else {
                return "近 4 个完整周与此前 4 周的记录还不够"
                    + "（两边各满 3 次后才对照），先不下结论。"
            }
            let earlierShare = Double(
                earlier.reduce(0) { $0 + $1.usableCount })
                / Double(earlierCount)
            let recentShare = Double(
                recent.reduce(0) { $0 + $1.usableCount })
                / Double(recentCount)
            let deltaPoints = (recentShare - earlierShare) * 100
            let deltaText: String
            if abs(deltaPoints) < 5 {
                deltaText = "两边基本接近"
            } else if deltaPoints > 0 {
                deltaText = "近 4 周高 " + num(deltaPoints) + " 个百分点"
            } else {
                deltaText = "近 4 周低 " + num(-deltaPoints) + " 个百分点"
            }
            return "近 4 个完整周与此前 4 周比：记录 "
                + String(earlierCount) + " → " + String(recentCount)
                + " 次，可用占比 " + pct(earlierShare) + " → "
                + pct(recentShare) + "，" + deltaText + "。"
        }
    }

    public static func qualityWeeklyCalendar(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> QualityWeeklyCalendar {
        let starts = weekStarts(now: now, calendar: calendar)
        let grouped = window(sessions: sessions, starts: starts, now: now)
        let weeks = grouped.byWeek.enumerated().map { index, group in
            let usable = group.filter {
                $0.tier == .high || $0.tier == .medium
            }.count
            return QualityWeek(
                label: label(start: starts[index],
                             isCurrent: index == starts.count - 1,
                             calendar: calendar),
                isCurrentWeek: index == starts.count - 1,
                sessionCount: group.count,
                usableCount: usable,
                lowCount: group.filter { $0.tier == .low }.count,
                unavailableCount: group.filter {
                    $0.tier == .unavailable
                }.count,
                usableShare: group.isEmpty ? nil
                    : Double(usable) / Double(group.count))
        }
        return QualityWeeklyCalendar(
            weeks: weeks,
            sessionCount: weeks.reduce(0) { $0 + $1.sessionCount },
            futureExcluded: grouped.futureExcluded,
            outsideWindow: grouped.outsideWindow)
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
