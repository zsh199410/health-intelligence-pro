import Foundation

/// Build 110 pulse deepening phase 8: monthly calendars for
/// pulse rate and signal quality — the last six complete
/// calendar months plus the current month so far, listed
/// separately and never compared with a full month. Pure
/// description of recorded sessions only (caller groups rounds
/// within three hours, same as phase 3); a month with no record
/// is missing, not zero rate or zero quality, monthly
/// differences do not prove change in the body, quality
/// reflects coverage, light shielding and measurement state,
/// and no composite score is produced.
public enum PulseDeepeningPhase8 {

    public typealias Session = PulseDeepeningPhase3.Session

    private static func monthStarts(now: Date,
                                    calendar: Calendar) -> [Date] {
        let current = calendar.dateInterval(
            of: .month, for: now)?.start
            ?? calendar.startOfDay(for: now)
        return (0...6).compactMap {
            calendar.date(byAdding: .month, value: $0 - 6,
                          to: current)
        }
    }

    private static func label(start: Date, isCurrent: Bool,
                              calendar: Calendar) -> String {
        let year = calendar.component(.year, from: start)
        let month = calendar.component(.month, from: start)
        let base = String(year) + "年" + String(month) + "月"
        return isCurrent ? "本月至今（" + base + "）" : base
    }

    private struct Window {
        var byMonth: [[Session]]
        var futureExcluded: Int
        var outsideWindow: Int
    }

    private static func window(sessions: [Session], starts: [Date],
                               now: Date) -> Window {
        var byMonth: [[Session]] = Array(repeating: [], count: starts.count)
        var future = 0
        var outside = 0
        guard let first = starts.first else {
            return Window(byMonth: byMonth, futureExcluded: 0,
                          outsideWindow: sessions.count)
        }
        for session in sessions {
            if session.date > now { future += 1; continue }
            if session.date < first { outside += 1; continue }
            var index = starts.count - 1
            while index > 0, session.date < starts[index] {
                index -= 1
            }
            byMonth[index].append(session)
        }
        return Window(byMonth: byMonth, futureExcluded: future,
                      outsideWindow: outside)
    }

    // MARK: - Rate monthly calendar

    public struct RateMonth: Equatable, Sendable {
        public let label: String
        public let isCurrentMonth: Bool
        public let ratedCount: Int
        public let unratedCount: Int
        public let ratedDays: Int
        public let medianRate: Double?
    }

    public struct RateMonthlyCalendar: Equatable, Sendable {
        /// Six complete months, then the current month so far.
        public let months: [RateMonth]
        public let ratedCount: Int
        public let unratedCount: Int
        public let futureExcluded: Int
        public let outsideWindow: Int
        public let earlierPooledMedian: Double?
        public let recentPooledMedian: Double?
        public var textLines: [String] {
            guard ratedCount > 0 else {
                var lines = ["脉率月历：最近 6 个完整月和本月至今"
                    + "还没有带脉率的把脉记录，没有记录不代表脉率有问题；"
                    + "测几次后这里会逐月看脉率。"]
                lines += tailLines
                return lines
            }
            var lines = ["脉率月历（6 个完整月逐月带脉率次数与中位数，"
                + "本月至今单列，共 " + String(ratedCount) + " 次）："]
            for month in months {
                if month.ratedCount == 0 {
                    lines.append(month.label + "没有带脉率的记录。")
                } else {
                    var line = month.label + " " + String(month.ratedCount)
                        + " 次（" + String(month.ratedDays) + " 天有记录）"
                    if let medianRate = month.medianRate {
                        line += "，脉率中位数 " + num(medianRate) + " 次/分"
                    }
                    lines.append(line + "。")
                }
            }
            lines.append(comparisonLine)
            if unratedCount > 0 {
                lines.append("另有 " + String(unratedCount)
                    + " 次记录没有有效脉率，未计入月历。")
            }
            lines.append("本月还没过完，单独列出不与整月比；"
                + "逐月差不证明身体变化，某一月没记录不等于脉率正常，"
                + "久没测也不代表有问题。")
            lines += tailLines
            return lines
        }

        private var tailLines: [String] {
            var lines: [String] = []
            if outsideWindow > 0 {
                lines.append("更早的 " + String(outsideWindow)
                    + " 次记录不在这 7 个月窗口内，未计入月历。")
            }
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private var comparisonLine: String {
            let full = months.filter { !$0.isCurrentMonth }
            let earlier = Array(full.prefix(3))
            let recent = Array(full.suffix(3))
            let earlierCount = earlier.reduce(0) { $0 + $1.ratedCount }
            let recentCount = recent.reduce(0) { $0 + $1.ratedCount }
            guard earlierCount >= 3, recentCount >= 3,
                  let earlierMedian = earlierPooledMedian,
                  let recentMedian = recentPooledMedian else {
                return "近 3 个完整月与此前 3 个月的带脉率记录还不够"
                    + "（两边各满 3 次后才对照），先不下结论。"
            }
            let delta = recentMedian - earlierMedian
            let deltaText: String
            if abs(delta) < 2 {
                deltaText = "两边基本接近"
            } else if delta > 0 {
                deltaText = "近 3 个月高 " + num(delta) + " 次/分"
            } else {
                deltaText = "近 3 个月低 " + num(-delta) + " 次/分"
            }
            return "近 3 个完整月与此前 3 个月比：带脉率 "
                + String(earlierCount) + " → " + String(recentCount)
                + " 次，脉率中位数 " + num(earlierMedian) + " → "
                + num(recentMedian) + " 次/分，" + deltaText + "。"
        }
    }

    public static func rateMonthlyCalendar(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> RateMonthlyCalendar {
        let starts = monthStarts(now: now, calendar: calendar)
        let grouped = window(sessions: sessions, starts: starts, now: now)
        var months: [RateMonth] = []
        var monthlyRates: [[Double]] = []
        for (index, group) in grouped.byMonth.enumerated() {
            let rated = group.filter {
                ($0.rate ?? 0) > 0 && ($0.rate ?? 0).isFinite
            }
            let rates = rated.compactMap(\.rate)
            monthlyRates.append(rates)
            let days = Set(rated.map {
                calendar.startOfDay(for: $0.date)
            }).count
            months.append(RateMonth(
                label: label(start: starts[index],
                             isCurrent: index == starts.count - 1,
                             calendar: calendar),
                isCurrentMonth: index == starts.count - 1,
                ratedCount: rated.count,
                unratedCount: group.count - rated.count,
                ratedDays: days,
                medianRate: rates.isEmpty ? nil : median(rates)))
        }
        let earlierRates = monthlyRates.prefix(3).flatMap { $0 }
        let recentRates = monthlyRates.dropFirst(3).prefix(3).flatMap { $0 }
        return RateMonthlyCalendar(
            months: months,
            ratedCount: months.reduce(0) { $0 + $1.ratedCount },
            unratedCount: months.reduce(0) { $0 + $1.unratedCount },
            futureExcluded: grouped.futureExcluded,
            outsideWindow: grouped.outsideWindow,
            earlierPooledMedian: earlierRates.isEmpty
                ? nil : median(earlierRates),
            recentPooledMedian: recentRates.isEmpty
                ? nil : median(recentRates))
    }

    // MARK: - Quality monthly calendar

    public struct QualityMonth: Equatable, Sendable {
        public let label: String
        public let isCurrentMonth: Bool
        public let sessionCount: Int
        public let usableCount: Int
        public let lowCount: Int
        public let unavailableCount: Int
        public let usableShare: Double?
    }

    public struct QualityMonthlyCalendar: Equatable, Sendable {
        public let months: [QualityMonth]
        public let sessionCount: Int
        public let futureExcluded: Int
        public let outsideWindow: Int
        public var textLines: [String] {
            guard sessionCount > 0 else {
                var lines = ["质量月历：最近 6 个完整月和本月至今"
                    + "还没有把脉记录，没有记录不代表信号质量差；"
                    + "测几次后这里会逐月看可用占比。"]
                lines += tailLines
                return lines
            }
            var lines = ["质量月历（6 个完整月逐月次数与可用占比，"
                + "可用指信号质量中及以上，本月至今单列，共 "
                + String(sessionCount) + " 次）："]
            for month in months {
                if month.sessionCount == 0 {
                    lines.append(month.label + "没有记录。")
                } else {
                    var line = month.label + " "
                        + String(month.sessionCount) + " 次"
                    if let usable = month.usableShare {
                        line += "，可用占 " + pct(usable)
                    }
                    if month.lowCount > 0 {
                        line += "，偏低 " + String(month.lowCount) + " 次"
                    }
                    if month.unavailableCount > 0 {
                        line += "，无有效采集 "
                            + String(month.unavailableCount) + " 次"
                    }
                    lines.append(line + "。")
                }
            }
            lines.append(comparisonLine)
            lines.append("本月还没过完，单独列出不与整月比；"
                + "质量只看手法稳定性（覆盖、遮光与测量状态），"
                + "逐月差不代表身体好坏，也不证明医学准确性；"
                + "某一月没记录不等于质量正常。")
            lines += tailLines
            return lines
        }

        private var tailLines: [String] {
            var lines: [String] = []
            if outsideWindow > 0 {
                lines.append("更早的 " + String(outsideWindow)
                    + " 次记录不在这 7 个月窗口内，未计入月历。")
            }
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private var comparisonLine: String {
            let full = months.filter { !$0.isCurrentMonth }
            let earlier = Array(full.prefix(3))
            let recent = Array(full.suffix(3))
            let earlierCount = earlier.reduce(0) { $0 + $1.sessionCount }
            let recentCount = recent.reduce(0) { $0 + $1.sessionCount }
            guard earlierCount >= 3, recentCount >= 3 else {
                return "近 3 个完整月与此前 3 个月的记录还不够"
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
                deltaText = "近 3 个月高 " + num(deltaPoints) + " 个百分点"
            } else {
                deltaText = "近 3 个月低 " + num(-deltaPoints) + " 个百分点"
            }
            return "近 3 个完整月与此前 3 个月比：记录 "
                + String(earlierCount) + " → " + String(recentCount)
                + " 次，可用占比 " + pct(earlierShare) + " → "
                + pct(recentShare) + "，" + deltaText + "。"
        }
    }

    public static func qualityMonthlyCalendar(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> QualityMonthlyCalendar {
        let starts = monthStarts(now: now, calendar: calendar)
        let grouped = window(sessions: sessions, starts: starts, now: now)
        let months = grouped.byMonth.enumerated().map { index, group in
            let usable = group.filter {
                $0.tier == .high || $0.tier == .medium
            }.count
            return QualityMonth(
                label: label(start: starts[index],
                             isCurrent: index == starts.count - 1,
                             calendar: calendar),
                isCurrentMonth: index == starts.count - 1,
                sessionCount: group.count,
                usableCount: usable,
                lowCount: group.filter { $0.tier == .low }.count,
                unavailableCount: group.filter {
                    $0.tier == .unavailable
                }.count,
                usableShare: group.isEmpty ? nil
                    : Double(usable) / Double(group.count))
        }
        return QualityMonthlyCalendar(
            months: months,
            sessionCount: months.reduce(0) { $0 + $1.sessionCount },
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
