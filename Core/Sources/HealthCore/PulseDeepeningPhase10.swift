import Foundation

/// Build 120 pulse deepening phase 10: yearly calendars for
/// pulse rate and signal quality — the previous complete
/// calendar year plus the current year so far, listed
/// separately and never compared with a full year, each split
/// into its four quarters. Pure description of recorded
/// sessions only (caller groups rounds within three hours,
/// same as phase 3); a year with no record is missing, not
/// zero rate or zero quality, yearly differences do not prove
/// change in the body, quality reflects coverage, light
/// shielding and measurement state, and no composite score is
/// produced.
public enum PulseDeepeningPhase10 {

    public typealias Session = PulseDeepeningPhase3.Session

    private static func yearStarts(now: Date,
                                   calendar: Calendar) -> [Date] {
        var components = calendar.dateComponents([.year], from: now)
        components.month = 1
        components.day = 1
        let current = calendar.date(from: components)
            ?? calendar.startOfDay(for: now)
        return [-1, 0].compactMap {
            calendar.date(byAdding: .year, value: $0, to: current)
        }
    }

    private static func label(start: Date, isCurrent: Bool,
                              calendar: Calendar) -> String {
        let year = calendar.component(.year, from: start)
        let base = String(year) + "年"
        return isCurrent ? "本年至今（" + base + "）" : base
    }

    private struct Window {
        var byYear: [[Session]]
        var futureExcluded: Int
        var outsideWindow: Int
    }

    private static func window(sessions: [Session], starts: [Date],
                               now: Date) -> Window {
        var byYear: [[Session]] = Array(
            repeating: [], count: starts.count)
        var future = 0
        var outside = 0
        guard let first = starts.first else {
            return Window(byYear: byYear, futureExcluded: 0,
                          outsideWindow: sessions.count)
        }
        for session in sessions {
            if session.date > now { future += 1; continue }
            if session.date < first { outside += 1; continue }
            var index = starts.count - 1
            while index > 0, session.date < starts[index] {
                index -= 1
            }
            byYear[index].append(session)
        }
        return Window(byYear: byYear, futureExcluded: future,
                      outsideWindow: outside)
    }

    private static func quarterlyCounts(
        sessions: [Session], calendar: Calendar
    ) -> [Int] {
        var counts = [0, 0, 0, 0]
        for session in sessions {
            let month = calendar.component(.month, from: session.date)
            counts[(month - 1) / 3] += 1
        }
        return counts
    }

    private static func quarterlyText(_ counts: [Int]) -> String {
        "年内四季 " + counts.map(String.init).joined(separator: "/")
            + " 次"
    }

    // MARK: - Rate yearly calendar

    public struct RateYear: Equatable, Sendable {
        public let label: String
        public let isCurrentYear: Bool
        public let ratedCount: Int
        public let unratedCount: Int
        public let ratedDays: Int
        public let medianRate: Double?
        public let quarterlyRatedCounts: [Int]
    }

    public struct RateYearlyCalendar: Equatable, Sendable {
        /// Previous complete year, then the current year.
        public let years: [RateYear]
        public let ratedCount: Int
        public let unratedCount: Int
        public let futureExcluded: Int
        public let outsideWindow: Int
        public var textLines: [String] {
            guard ratedCount > 0 else {
                var lines = ["脉率年度：上一完整自然年和本年至今"
                    + "还没有带脉率的把脉记录，没有记录不代表脉率有问题；"
                    + "测几次后这里会逐年看脉率。"]
                lines += tailLines
                return lines
            }
            var lines = ["脉率年度（上一完整自然年带脉率次数与中位数，"
                + "本年至今单列，共 " + String(ratedCount) + " 次）："]
            for year in years {
                if year.ratedCount == 0 {
                    lines.append(year.label + "没有带脉率的记录。")
                } else {
                    var line = year.label + " "
                        + String(year.ratedCount) + " 次（"
                        + String(year.ratedDays) + " 天有记录，"
                        + quarterlyText(year.quarterlyRatedCounts) + "）"
                    if let medianRate = year.medianRate {
                        line += "，脉率中位数 " + num(medianRate) + " 次/分"
                    }
                    lines.append(line + "。")
                }
            }
            if unratedCount > 0 {
                lines.append("另有 " + String(unratedCount)
                    + " 次记录没有有效脉率，未计入年度。")
            }
            lines.append("本年还没过完，单独列出不与整年比；"
                + "逐年差不证明身体变化，某一年没记录不等于脉率正常，"
                + "久没测也不代表有问题。")
            lines += tailLines
            return lines
        }

        private var tailLines: [String] {
            var lines: [String] = []
            if outsideWindow > 0 {
                lines.append("更早的 " + String(outsideWindow)
                    + " 次记录不在这 2 个年度窗口内，未计入年度。")
            }
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }
    }

    public static func rateYearlyCalendar(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> RateYearlyCalendar {
        let starts = yearStarts(now: now, calendar: calendar)
        let grouped = window(sessions: sessions, starts: starts, now: now)
        var years: [RateYear] = []
        for (index, group) in grouped.byYear.enumerated() {
            let rated = group.filter {
                ($0.rate ?? 0) > 0 && ($0.rate ?? 0).isFinite
            }
            let rates = rated.compactMap(\.rate)
            let days = Set(rated.map {
                calendar.startOfDay(for: $0.date)
            }).count
            years.append(RateYear(
                label: label(start: starts[index],
                             isCurrent: index == starts.count - 1,
                             calendar: calendar),
                isCurrentYear: index == starts.count - 1,
                ratedCount: rated.count,
                unratedCount: group.count - rated.count,
                ratedDays: days,
                medianRate: rates.isEmpty ? nil : median(rates),
                quarterlyRatedCounts: quarterlyCounts(
                    sessions: rated, calendar: calendar)))
        }
        return RateYearlyCalendar(
            years: years,
            ratedCount: years.reduce(0) { $0 + $1.ratedCount },
            unratedCount: years.reduce(0) { $0 + $1.unratedCount },
            futureExcluded: grouped.futureExcluded,
            outsideWindow: grouped.outsideWindow)
    }

    // MARK: - Quality yearly calendar

    public struct QualityYear: Equatable, Sendable {
        public let label: String
        public let isCurrentYear: Bool
        public let sessionCount: Int
        public let usableCount: Int
        public let lowCount: Int
        public let unavailableCount: Int
        public let usableShare: Double?
        public let quarterlySessionCounts: [Int]
    }

    public struct QualityYearlyCalendar: Equatable, Sendable {
        public let years: [QualityYear]
        public let sessionCount: Int
        public let futureExcluded: Int
        public let outsideWindow: Int
        public var textLines: [String] {
            guard sessionCount > 0 else {
                var lines = ["质量年度：上一完整自然年和本年至今"
                    + "还没有把脉记录，没有记录不代表信号质量差；"
                    + "测几次后这里会逐年看可用占比。"]
                lines += tailLines
                return lines
            }
            var lines = ["质量年度（上一完整自然年次数与可用占比，"
                + "可用指信号质量中及以上，本年至今单列，共 "
                + String(sessionCount) + " 次）："]
            for year in years {
                if year.sessionCount == 0 {
                    lines.append(year.label + "没有记录。")
                } else {
                    var line = year.label + " "
                        + String(year.sessionCount) + " 次（"
                        + quarterlyText(year.quarterlySessionCounts) + "）"
                    if let usable = year.usableShare {
                        line += "，可用占 " + pct(usable)
                    }
                    if year.lowCount > 0 {
                        line += "，偏低 " + String(year.lowCount) + " 次"
                    }
                    if year.unavailableCount > 0 {
                        line += "，无有效采集 "
                            + String(year.unavailableCount) + " 次"
                    }
                    lines.append(line + "。")
                }
            }
            lines.append("本年还没过完，单独列出不与整年比；"
                + "质量只看手法稳定性（覆盖、遮光与测量状态），"
                + "逐年差不代表身体好坏，也不证明医学准确性；"
                + "某一年没记录不等于质量正常。")
            lines += tailLines
            return lines
        }

        private var tailLines: [String] {
            var lines: [String] = []
            if outsideWindow > 0 {
                lines.append("更早的 " + String(outsideWindow)
                    + " 次记录不在这 2 个年度窗口内，未计入年度。")
            }
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }
    }

    public static func qualityYearlyCalendar(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> QualityYearlyCalendar {
        let starts = yearStarts(now: now, calendar: calendar)
        let grouped = window(sessions: sessions, starts: starts, now: now)
        let years = grouped.byYear.enumerated().map { index, group in
            let usable = group.filter {
                $0.tier == .high || $0.tier == .medium
            }.count
            return QualityYear(
                label: label(start: starts[index],
                             isCurrent: index == starts.count - 1,
                             calendar: calendar),
                isCurrentYear: index == starts.count - 1,
                sessionCount: group.count,
                usableCount: usable,
                lowCount: group.filter { $0.tier == .low }.count,
                unavailableCount: group.filter {
                    $0.tier == .unavailable
                }.count,
                usableShare: group.isEmpty ? nil
                    : Double(usable) / Double(group.count),
                quarterlySessionCounts: quarterlyCounts(
                    sessions: group, calendar: calendar))
        }
        return QualityYearlyCalendar(
            years: years,
            sessionCount: years.reduce(0) { $0 + $1.sessionCount },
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
