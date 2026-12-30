import Foundation

/// Build 130 pulse deepening phase 12: weekday (Monday to
/// Friday) versus weekend (Saturday and Sunday) distribution
/// of pulse rate and signal quality over the whole recorded
/// history. Grouping is by day of week only — public holidays
/// and adjusted workdays are not recognised, so a holiday
/// Monday still counts as a weekday. Pure description only:
/// a group with no record is missing, not zero rate or zero
/// quality, any gap between the two groups may simply reflect
/// different measurement times, routines and activity, and
/// proves nothing about the body; quality reflects coverage,
/// light shielding and measurement state, and no composite
/// score is produced.
public enum PulseDeepeningPhase12 {

    public typealias Session = PulseDeepeningPhase3.Session

    /// Group order is always weekday, then weekend.
    public static let groupLabels = [
        "工作日（周一至周五）", "周末（周六、周日）"
    ]

    private static func groupIndex(date: Date,
                                   calendar: Calendar) -> Int {
        // Weekday component: 1 is Sunday, 7 is Saturday.
        // Explicit components keep the split independent of
        // locale weekend definitions.
        let weekday = calendar.component(.weekday, from: date)
        return (weekday == 1 || weekday == 7) ? 1 : 0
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

    private static let shortNames = ["工作日", "周末"]

    private static func missingNames(counts: [Int]) -> [String] {
        zip(shortNames, counts)
            .filter { $0.1 == 0 }
            .map { $0.0 }
    }

    // MARK: - Rate weekday/weekend distribution

    public struct RateGroup: Equatable, Sendable {
        public let label: String
        public let ratedCount: Int
        public let ratedDays: Int
        public let share: Double?
        public let medianRate: Double?
    }

    public struct RateWeekdayWeekend: Equatable, Sendable {
        /// Weekday, then weekend — always two.
        public let groups: [RateGroup]
        public let ratedCount: Int
        public let unratedCount: Int
        public let futureExcluded: Int
        public var textLines: [String] {
            guard ratedCount > 0 else {
                var lines = ["脉率工作日周末：还没有带脉率的把脉记录，"
                    + "没有记录不代表脉率有问题；"
                    + "测几次后这里会按工作日、周末看分布。"]
                lines += tailLines
                return lines
            }
            var lines = ["脉率工作日周末（全部记录按星期几分"
                + "工作日、周末两组，共 " + String(ratedCount)
                + " 次带脉率；节假日和调休不识别，"
                + "假期落在周一至周五仍算工作日）："]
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
            if let weekdayMedian = groups[0].medianRate,
               let weekendMedian = groups[1].medianRate {
                lines.append("两组中位数相差 "
                    + num(abs(weekdayMedian - weekendMedian))
                    + " 次/分，只描述这两组记录，"
                    + "不判断哪组更好。")
            }
            let missing = missingNames(
                counts: groups.map(\.ratedCount))
            if missing.isEmpty {
                lines.append("工作日和周末都有带脉率的记录。")
            } else {
                lines.append("还没有带脉率记录的是："
                    + missing.joined(separator: "、")
                    + "；没测过不代表那几天脉率正常。")
            }
            if unratedCount > 0 {
                lines.append("另有 " + String(unratedCount)
                    + " 次记录没有有效脉率，未计入分组。")
            }
            lines.append("工作日与周末的测量时段、作息和活动量"
                + "本就可能不同，两组差多少只描述记录构成，"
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

    public static func rateWeekdayWeekend(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> RateWeekdayWeekend {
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
        return RateWeekdayWeekend(
            groups: groups,
            ratedCount: totalRated,
            unratedCount: totalSessions - totalRated,
            futureExcluded: grouped.futureExcluded)
    }

    // MARK: - Quality weekday/weekend distribution

    public struct QualityGroup: Equatable, Sendable {
        public let label: String
        public let sessionCount: Int
        public let usableCount: Int
        public let lowCount: Int
        public let unavailableCount: Int
        public let usableShare: Double?
    }

    public struct QualityWeekdayWeekend: Equatable, Sendable {
        public let groups: [QualityGroup]
        public let sessionCount: Int
        public let futureExcluded: Int
        public var textLines: [String] {
            guard sessionCount > 0 else {
                var lines = ["质量工作日周末：还没有把脉记录，"
                    + "没有记录不代表信号质量差；"
                    + "测几次后这里会按工作日、周末看可用占比。"]
                lines += tailLines
                return lines
            }
            var lines = ["质量工作日周末（全部记录按星期几分"
                + "工作日、周末两组，可用指信号质量中及以上，共 "
                + String(sessionCount)
                + " 次；节假日和调休不识别）："]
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
            if let weekdayShare = groups[0].usableShare,
               let weekendShare = groups[1].usableShare {
                lines.append("两组可用占比相差 "
                    + num(abs(weekdayShare - weekendShare) * 100)
                    + " 个百分点，只描述这两组记录。")
            }
            let missing = missingNames(
                counts: groups.map(\.sessionCount))
            if !missing.isEmpty {
                lines.append("还没有记录的是："
                    + missing.joined(separator: "、")
                    + "；没测过不代表那几天质量正常。")
            }
            lines.append("质量只看手法稳定性（覆盖、遮光与测量状态），"
                + "工作日与周末差多少不代表身体好坏，"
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

    public static func qualityWeekdayWeekend(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> QualityWeekdayWeekend {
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
        return QualityWeekdayWeekend(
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
