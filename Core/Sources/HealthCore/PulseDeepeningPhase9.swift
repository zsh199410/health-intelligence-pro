import Foundation

/// Build 115 pulse deepening phase 9: quarterly calendars for
/// pulse rate and signal quality — the last four complete
/// calendar quarters plus the current quarter so far, listed
/// separately and never compared with a full quarter. Pure
/// description of recorded sessions only (caller groups rounds
/// within three hours, same as phase 3); a quarter with no
/// record is missing, not zero rate or zero quality, quarterly
/// differences do not prove change in the body, quality
/// reflects coverage, light shielding and measurement state,
/// and no composite score is produced.
public enum PulseDeepeningPhase9 {

    public typealias Session = PulseDeepeningPhase3.Session

    private static func quarterStarts(now: Date,
                                      calendar: Calendar) -> [Date] {
        let month = calendar.component(.month, from: now)
        let firstMonth = ((month - 1) / 3) * 3 + 1
        var components = calendar.dateComponents(
            [.year], from: now)
        components.month = firstMonth
        components.day = 1
        let current = calendar.date(from: components)
            ?? calendar.startOfDay(for: now)
        return (0...4).compactMap {
            calendar.date(byAdding: .month, value: ($0 - 4) * 3,
                          to: current)
        }
    }

    private static func label(start: Date, isCurrent: Bool,
                              calendar: Calendar) -> String {
        let year = calendar.component(.year, from: start)
        let month = calendar.component(.month, from: start)
        let quarter = (month - 1) / 3 + 1
        let base = String(year) + "年第" + String(quarter) + "季度"
        return isCurrent ? "本季度至今（" + base + "）" : base
    }

    private struct Window {
        var byQuarter: [[Session]]
        var futureExcluded: Int
        var outsideWindow: Int
    }

    private static func window(sessions: [Session], starts: [Date],
                               now: Date) -> Window {
        var byQuarter: [[Session]] = Array(
            repeating: [], count: starts.count)
        var future = 0
        var outside = 0
        guard let first = starts.first else {
            return Window(byQuarter: byQuarter, futureExcluded: 0,
                          outsideWindow: sessions.count)
        }
        for session in sessions {
            if session.date > now { future += 1; continue }
            if session.date < first { outside += 1; continue }
            var index = starts.count - 1
            while index > 0, session.date < starts[index] {
                index -= 1
            }
            byQuarter[index].append(session)
        }
        return Window(byQuarter: byQuarter, futureExcluded: future,
                      outsideWindow: outside)
    }

    private static func monthlyCounts(
        sessions: [Session], start: Date, calendar: Calendar
    ) -> [Int] {
        var counts = [0, 0, 0]
        for session in sessions {
            let offset = calendar.dateComponents(
                [.month], from: start, to: session.date).month ?? 0
            if offset >= 0, offset < 3 { counts[offset] += 1 }
        }
        return counts
    }

    private static func monthlyText(_ counts: [Int]) -> String {
        "季内三月 " + counts.map(String.init).joined(separator: "/")
            + " 次"
    }

    // MARK: - Rate quarterly calendar

    public struct RateQuarter: Equatable, Sendable {
        public let label: String
        public let isCurrentQuarter: Bool
        public let ratedCount: Int
        public let unratedCount: Int
        public let ratedDays: Int
        public let medianRate: Double?
        public let monthlyRatedCounts: [Int]
    }

    public struct RateQuarterlyCalendar: Equatable, Sendable {
        /// Four complete quarters, then the current quarter.
        public let quarters: [RateQuarter]
        public let ratedCount: Int
        public let unratedCount: Int
        public let futureExcluded: Int
        public let outsideWindow: Int
        public let earlierPooledMedian: Double?
        public let recentPooledMedian: Double?
        public var textLines: [String] {
            guard ratedCount > 0 else {
                var lines = ["脉率季度：最近 4 个完整季度和本季度至今"
                    + "还没有带脉率的把脉记录，没有记录不代表脉率有问题；"
                    + "测几次后这里会逐季看脉率。"]
                lines += tailLines
                return lines
            }
            var lines = ["脉率季度（4 个完整季度逐季带脉率次数与中位数，"
                + "本季度至今单列，共 " + String(ratedCount) + " 次）："]
            for quarter in quarters {
                if quarter.ratedCount == 0 {
                    lines.append(quarter.label + "没有带脉率的记录。")
                } else {
                    var line = quarter.label + " "
                        + String(quarter.ratedCount) + " 次（"
                        + String(quarter.ratedDays) + " 天有记录，"
                        + monthlyText(quarter.monthlyRatedCounts) + "）"
                    if let medianRate = quarter.medianRate {
                        line += "，脉率中位数 " + num(medianRate) + " 次/分"
                    }
                    lines.append(line + "。")
                }
            }
            lines.append(comparisonLine)
            if unratedCount > 0 {
                lines.append("另有 " + String(unratedCount)
                    + " 次记录没有有效脉率，未计入季度。")
            }
            lines.append("本季度还没过完，单独列出不与整季比；"
                + "逐季差不证明身体变化，某一季没记录不等于脉率正常，"
                + "久没测也不代表有问题。")
            lines += tailLines
            return lines
        }

        private var tailLines: [String] {
            var lines: [String] = []
            if outsideWindow > 0 {
                lines.append("更早的 " + String(outsideWindow)
                    + " 次记录不在这 5 个季度窗口内，未计入季度。")
            }
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private var comparisonLine: String {
            let full = quarters.filter { !$0.isCurrentQuarter }
            let earlier = Array(full.prefix(2))
            let recent = Array(full.suffix(2))
            let earlierCount = earlier.reduce(0) { $0 + $1.ratedCount }
            let recentCount = recent.reduce(0) { $0 + $1.ratedCount }
            guard earlierCount >= 3, recentCount >= 3,
                  let earlierMedian = earlierPooledMedian,
                  let recentMedian = recentPooledMedian else {
                return "近 2 个完整季度与此前 2 个季度的带脉率记录还不够"
                    + "（两边各满 3 次后才对照），先不下结论。"
            }
            let delta = recentMedian - earlierMedian
            let deltaText: String
            if abs(delta) < 2 {
                deltaText = "两边基本接近"
            } else if delta > 0 {
                deltaText = "近 2 个季度高 " + num(delta) + " 次/分"
            } else {
                deltaText = "近 2 个季度低 " + num(-delta) + " 次/分"
            }
            return "近 2 个完整季度与此前 2 个季度比：带脉率 "
                + String(earlierCount) + " → " + String(recentCount)
                + " 次，脉率中位数 " + num(earlierMedian) + " → "
                + num(recentMedian) + " 次/分，" + deltaText + "。"
        }
    }

    public static func rateQuarterlyCalendar(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> RateQuarterlyCalendar {
        let starts = quarterStarts(now: now, calendar: calendar)
        let grouped = window(sessions: sessions, starts: starts, now: now)
        var quarters: [RateQuarter] = []
        var quarterlyRates: [[Double]] = []
        for (index, group) in grouped.byQuarter.enumerated() {
            let rated = group.filter {
                ($0.rate ?? 0) > 0 && ($0.rate ?? 0).isFinite
            }
            let rates = rated.compactMap(\.rate)
            quarterlyRates.append(rates)
            let days = Set(rated.map {
                calendar.startOfDay(for: $0.date)
            }).count
            quarters.append(RateQuarter(
                label: label(start: starts[index],
                             isCurrent: index == starts.count - 1,
                             calendar: calendar),
                isCurrentQuarter: index == starts.count - 1,
                ratedCount: rated.count,
                unratedCount: group.count - rated.count,
                ratedDays: days,
                medianRate: rates.isEmpty ? nil : median(rates),
                monthlyRatedCounts: monthlyCounts(
                    sessions: rated, start: starts[index],
                    calendar: calendar)))
        }
        let earlierRates = quarterlyRates.prefix(2).flatMap { $0 }
        let recentRates = quarterlyRates.dropFirst(2).prefix(2)
            .flatMap { $0 }
        return RateQuarterlyCalendar(
            quarters: quarters,
            ratedCount: quarters.reduce(0) { $0 + $1.ratedCount },
            unratedCount: quarters.reduce(0) { $0 + $1.unratedCount },
            futureExcluded: grouped.futureExcluded,
            outsideWindow: grouped.outsideWindow,
            earlierPooledMedian: earlierRates.isEmpty
                ? nil : median(earlierRates),
            recentPooledMedian: recentRates.isEmpty
                ? nil : median(recentRates))
    }

    // MARK: - Quality quarterly calendar

    public struct QualityQuarter: Equatable, Sendable {
        public let label: String
        public let isCurrentQuarter: Bool
        public let sessionCount: Int
        public let usableCount: Int
        public let lowCount: Int
        public let unavailableCount: Int
        public let usableShare: Double?
        public let monthlySessionCounts: [Int]
    }

    public struct QualityQuarterlyCalendar: Equatable, Sendable {
        public let quarters: [QualityQuarter]
        public let sessionCount: Int
        public let futureExcluded: Int
        public let outsideWindow: Int
        public var textLines: [String] {
            guard sessionCount > 0 else {
                var lines = ["质量季度：最近 4 个完整季度和本季度至今"
                    + "还没有把脉记录，没有记录不代表信号质量差；"
                    + "测几次后这里会逐季看可用占比。"]
                lines += tailLines
                return lines
            }
            var lines = ["质量季度（4 个完整季度逐季次数与可用占比，"
                + "可用指信号质量中及以上，本季度至今单列，共 "
                + String(sessionCount) + " 次）："]
            for quarter in quarters {
                if quarter.sessionCount == 0 {
                    lines.append(quarter.label + "没有记录。")
                } else {
                    var line = quarter.label + " "
                        + String(quarter.sessionCount) + " 次（"
                        + monthlyText(quarter.monthlySessionCounts) + "）"
                    if let usable = quarter.usableShare {
                        line += "，可用占 " + pct(usable)
                    }
                    if quarter.lowCount > 0 {
                        line += "，偏低 " + String(quarter.lowCount) + " 次"
                    }
                    if quarter.unavailableCount > 0 {
                        line += "，无有效采集 "
                            + String(quarter.unavailableCount) + " 次"
                    }
                    lines.append(line + "。")
                }
            }
            lines.append(comparisonLine)
            lines.append("本季度还没过完，单独列出不与整季比；"
                + "质量只看手法稳定性（覆盖、遮光与测量状态），"
                + "逐季差不代表身体好坏，也不证明医学准确性；"
                + "某一季没记录不等于质量正常。")
            lines += tailLines
            return lines
        }

        private var tailLines: [String] {
            var lines: [String] = []
            if outsideWindow > 0 {
                lines.append("更早的 " + String(outsideWindow)
                    + " 次记录不在这 5 个季度窗口内，未计入季度。")
            }
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private var comparisonLine: String {
            let full = quarters.filter { !$0.isCurrentQuarter }
            let earlier = Array(full.prefix(2))
            let recent = Array(full.suffix(2))
            let earlierCount = earlier.reduce(0) { $0 + $1.sessionCount }
            let recentCount = recent.reduce(0) { $0 + $1.sessionCount }
            guard earlierCount >= 3, recentCount >= 3 else {
                return "近 2 个完整季度与此前 2 个季度的记录还不够"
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
                deltaText = "近 2 个季度高 " + num(deltaPoints) + " 个百分点"
            } else {
                deltaText = "近 2 个季度低 " + num(-deltaPoints) + " 个百分点"
            }
            return "近 2 个完整季度与此前 2 个季度比：记录 "
                + String(earlierCount) + " → " + String(recentCount)
                + " 次，可用占比 " + pct(earlierShare) + " → "
                + pct(recentShare) + "，" + deltaText + "。"
        }
    }

    public static func qualityQuarterlyCalendar(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> QualityQuarterlyCalendar {
        let starts = quarterStarts(now: now, calendar: calendar)
        let grouped = window(sessions: sessions, starts: starts, now: now)
        let quarters = grouped.byQuarter.enumerated().map { index, group in
            let usable = group.filter {
                $0.tier == .high || $0.tier == .medium
            }.count
            return QualityQuarter(
                label: label(start: starts[index],
                             isCurrent: index == starts.count - 1,
                             calendar: calendar),
                isCurrentQuarter: index == starts.count - 1,
                sessionCount: group.count,
                usableCount: usable,
                lowCount: group.filter { $0.tier == .low }.count,
                unavailableCount: group.filter {
                    $0.tier == .unavailable
                }.count,
                usableShare: group.isEmpty ? nil
                    : Double(usable) / Double(group.count),
                monthlySessionCounts: monthlyCounts(
                    sessions: group, start: starts[index],
                    calendar: calendar))
        }
        return QualityQuarterlyCalendar(
            quarters: quarters,
            sessionCount: quarters.reduce(0) { $0 + $1.sessionCount },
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
