import Foundation

/// Build 140 pulse deepening phase 14: distribution of pulse
/// rate and signal quality by calendar month (January to
/// December) over the whole recorded history. The same month
/// in different years is merged into one group, so this is a
/// month-of-year view, not a timeline. Months differ in length
/// and in how often the user happened to measure, so counts
/// and shares are not directly comparable between months.
/// Pure description only: a month with no record is missing,
/// not zero rate or zero quality, any gap between months may
/// simply reflect different measurement times, routines and
/// activity, and proves nothing about the body; quality
/// reflects coverage, light shielding and measurement state,
/// and no composite score is produced.
public enum PulseDeepeningPhase14 {

    public typealias Session = PulseDeepeningPhase3.Session

    /// Group order is always January to December.
    public static let groupLabels = [
        "一月", "二月", "三月", "四月", "五月", "六月",
        "七月", "八月", "九月", "十月", "十一月", "十二月"
    ]

    private static func groupIndex(date: Date,
                                   calendar: Calendar) -> Int {
        // Month component: 1 is January, 12 is December,
        // independent of year and locale.
        calendar.component(.month, from: date) - 1
    }

    private struct Grouped {
        var byGroup: [[Session]]
        var futureExcluded: Int
    }

    private static func group(sessions: [Session], now: Date,
                              calendar: Calendar) -> Grouped {
        var byGroup: [[Session]] = Array(
            repeating: [], count: groupLabels.count)
        var future = 0
        for session in sessions {
            if session.date > now { future += 1; continue }
            byGroup[groupIndex(date: session.date,
                               calendar: calendar)]
                .append(session)
        }
        return Grouped(byGroup: byGroup, futureExcluded: future)
    }

    private static func missingNames(counts: [Int]) -> [String] {
        zip(groupLabels, counts)
            .filter { $0.1 == 0 }
            .map { $0.0 }
    }

    // MARK: - Rate by calendar month

    public struct RateGroup: Equatable, Sendable {
        public let label: String
        public let ratedCount: Int
        public let ratedDays: Int
        public let share: Double?
        public let medianRate: Double?
    }

    public struct RateMonth: Equatable, Sendable {
        /// January to December — always twelve.
        public let groups: [RateGroup]
        public let ratedCount: Int
        public let unratedCount: Int
        public let futureExcluded: Int
        public var textLines: [String] {
            guard ratedCount > 0 else {
                var lines = ["脉率月份：还没有带脉率的把脉记录，"
                    + "没有记录不代表脉率有问题；"
                    + "测几次后这里会按一月到十二月看分布。"]
                lines += tailLines
                return lines
            }
            var lines = ["脉率月份（全部记录按一月到十二月分十二组，"
                + "不同年份的同月合并，共 "
                + String(ratedCount)
                + " 次带脉率；各月天数和记录次数不同，"
                + "次数和占比不直接比多少）："]
            for group in groups {
                if group.ratedCount == 0 {
                    lines.append(group.label + "没有带脉率的记录。")
                } else {
                    var line = group.label + " "
                        + String(group.ratedCount) + " 次（"
                        + String(group.ratedDays) + " 天有记录"
                    if let share = group.share {
                        line += "，占 " + pct(share)
                    }
                    line += "）"
                    if let medianRate = group.medianRate {
                        line += "，脉率中位数 " + num(medianRate) + " 次/分"
                    }
                    lines.append(line + "。")
                }
            }
            let medians = groups.compactMap(\.medianRate)
            if medians.count >= 2,
               let highest = medians.max(),
               let lowest = medians.min() {
                lines.append("各月份中位数最高与最低相差 "
                    + num(highest - lowest)
                    + " 次/分，只描述这几组记录，"
                    + "不判断哪个月更好；记录越少的月份，"
                    + "中位数越容易被单次测量左右。")
            }
            let missing = missingNames(
                counts: groups.map(\.ratedCount))
            if missing.isEmpty {
                lines.append("一月到十二月都有带脉率的记录。")
            } else {
                lines.append("还没有带脉率记录的是："
                    + missing.joined(separator: "、")
                    + "；没测过不代表那个月脉率正常。")
            }
            if unratedCount > 0 {
                lines.append("另有 " + String(unratedCount)
                    + " 次记录没有有效脉率，未计入分组。")
            }
            lines.append("不同月份的气温、作息、活动量和测量时段"
                + "本就可能不同，各月差多少只描述记录构成，"
                + "不证明身体变化，也不判断好坏；"
                + "对照时尽量看相近时段。")
            lines += tailLines
            return lines
        }

        private var tailLines: [String] {
            futureExcluded > 0
                ? ["有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。"]
                : []
        }
    }

    public static func rateMonth(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> RateMonth {
        let grouped = group(sessions: sessions, now: now,
                            calendar: calendar)
        let ratedGroups = grouped.byGroup.map { group in
            group.filter {
                ($0.rate ?? 0) > 0 && ($0.rate ?? 0).isFinite
            }
        }
        let totalRated = ratedGroups.reduce(0) { $0 + $1.count }
        let groups = ratedGroups.enumerated().map { index, rated in
            let rates = rated.compactMap(\.rate)
            return RateGroup(
                label: groupLabels[index],
                ratedCount: rated.count,
                ratedDays: Set(rated.map {
                    calendar.startOfDay(for: $0.date)
                }).count,
                share: totalRated > 0
                    ? Double(rated.count) / Double(totalRated) : nil,
                medianRate: rates.isEmpty ? nil : median(rates))
        }
        let totalSessions = grouped.byGroup.reduce(0) {
            $0 + $1.count
        }
        return RateMonth(
            groups: groups,
            ratedCount: totalRated,
            unratedCount: totalSessions - totalRated,
            futureExcluded: grouped.futureExcluded)
    }

    // MARK: - Quality by calendar month

    public struct QualityGroup: Equatable, Sendable {
        public let label: String
        public let sessionCount: Int
        public let usableCount: Int
        public let lowCount: Int
        public let unavailableCount: Int
        public let usableShare: Double?
    }

    public struct QualityMonth: Equatable, Sendable {
        public let groups: [QualityGroup]
        public let sessionCount: Int
        public let futureExcluded: Int
        public var textLines: [String] {
            guard sessionCount > 0 else {
                var lines = ["质量月份：还没有把脉记录，"
                    + "没有记录不代表信号质量差；"
                    + "测几次后这里会按一月到十二月看可用占比。"]
                lines += tailLines
                return lines
            }
            var lines = ["质量月份（全部记录按一月到十二月分十二组，"
                + "不同年份的同月合并，可用指信号质量中及以上，共 "
                + String(sessionCount)
                + " 次）："]
            for group in groups {
                if group.sessionCount == 0 {
                    lines.append(group.label + "没有记录。")
                } else {
                    var line = group.label + " "
                        + String(group.sessionCount) + " 次"
                    if let usable = group.usableShare {
                        line += "，可用占 " + pct(usable)
                    }
                    if group.lowCount > 0 {
                        line += "，偏低 " + String(group.lowCount) + " 次"
                    }
                    if group.unavailableCount > 0 {
                        line += "，无有效采集 "
                            + String(group.unavailableCount) + " 次"
                    }
                    lines.append(line + "。")
                }
            }
            let shares = groups.compactMap(\.usableShare)
            if shares.count >= 2,
               let highest = shares.max(),
               let lowest = shares.min() {
                lines.append("各月份可用占比最高与最低相差 "
                    + num((highest - lowest) * 100)
                    + " 个百分点，只描述这几组记录；"
                    + "记录越少的月份，占比越容易被单次测量左右。")
            }
            let missing = missingNames(
                counts: groups.map(\.sessionCount))
            if !missing.isEmpty {
                lines.append("还没有记录的是："
                    + missing.joined(separator: "、")
                    + "；没测过不代表那个月质量正常。")
            }
            lines.append("质量只看手法稳定性（覆盖、遮光与测量状态），"
                + "不同月份差多少不代表身体好坏，"
                + "也不证明医学准确性。")
            lines += tailLines
            return lines
        }

        private var tailLines: [String] {
            futureExcluded > 0
                ? ["有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。"]
                : []
        }
    }

    public static func qualityMonth(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> QualityMonth {
        let grouped = group(sessions: sessions, now: now,
                            calendar: calendar)
        let groups = grouped.byGroup.enumerated().map {
            index, group in
            let usable = group.filter {
                $0.tier == .high || $0.tier == .medium
            }.count
            return QualityGroup(
                label: groupLabels[index],
                sessionCount: group.count,
                usableCount: usable,
                lowCount: group.filter { $0.tier == .low }.count,
                unavailableCount: group.filter {
                    $0.tier == .unavailable
                }.count,
                usableShare: group.isEmpty ? nil
                    : Double(usable) / Double(group.count))
        }
        return QualityMonth(
            groups: groups,
            sessionCount: groups.reduce(0) { $0 + $1.sessionCount },
            futureExcluded: grouped.futureExcluded)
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
