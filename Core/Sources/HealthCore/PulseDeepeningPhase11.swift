import Foundation

/// Build 125 pulse deepening phase 11: daypart distribution of
/// pulse rate and signal quality over the whole recorded
/// history — morning (5–11), midday (11–17), evening (17–23)
/// and night (23–5). Distinct from phase 3, which looks at the
/// last 90 days in six buckets; here every recorded session is
/// placed in one of four dayparts so thin or missing dayparts
/// stay visible. Pure description only: a daypart with no
/// record is missing, not zero rate or zero quality, daypart
/// differences are expected across a day and prove nothing
/// about the body, quality reflects coverage, light shielding
/// and measurement state, and no composite score is produced.
public enum PulseDeepeningPhase11 {

    public typealias Session = PulseDeepeningPhase3.Session

    /// Segment order is always morning, midday, evening, night.
    public static let segmentLabels = [
        "晨（5–11 点）", "午（11–17 点）",
        "晚（17–23 点）", "夜（23–5 点）"
    ]

    private static func segmentIndex(hour: Int) -> Int {
        switch hour {
        case 5..<11: return 0
        case 11..<17: return 1
        case 17..<23: return 2
        default: return 3
        }
    }

    private struct Grouped {
        var bySegment: [[Session]]
        var futureExcluded: Int
    }

    private static func group(sessions: [Session], now: Date,
                              calendar: Calendar) -> Grouped {
        var bySegment: [[Session]] = Array(
            repeating: [], count: segmentLabels.count)
        var future = 0
        for session in sessions {
            if session.date > now { future += 1; continue }
            let hour = calendar.component(.hour, from: session.date)
            bySegment[segmentIndex(hour: hour)]
                .append(session)
        }
        return Grouped(bySegment: bySegment, futureExcluded: future)
    }

    private static func missingNames(counts: [Int]) -> [String] {
        zip(segmentLabels, counts)
            .filter { $0.1 == 0 }
            .map { String($0.0.prefix(1)) }
    }

    // MARK: - Rate daypart distribution

    public struct RateSegment: Equatable, Sendable {
        public let label: String
        public let ratedCount: Int
        public let ratedDays: Int
        public let share: Double?
        public let medianRate: Double?
    }

    public struct RateDaypart: Equatable, Sendable {
        /// Morning, midday, evening, night — always four.
        public let segments: [RateSegment]
        public let ratedCount: Int
        public let unratedCount: Int
        public let futureExcluded: Int
        public var textLines: [String] {
            guard ratedCount > 0 else {
                var lines = ["脉率时段：还没有带脉率的把脉记录，"
                    + "没有记录不代表脉率有问题；"
                    + "测几次后这里会按晨、午、晚、夜看分布。"]
                lines += tailLines
                return lines
            }
            var lines = ["脉率时段（全部记录按晨、午、晚、夜四段，"
                + "共 " + String(ratedCount) + " 次带脉率）："]
            for segment in segments {
                if segment.ratedCount == 0 {
                    lines.append(segment.label + "没有带脉率的记录。")
                } else {
                    var line = segment.label + " "
                        + String(segment.ratedCount) + " 次（"
                        + String(segment.ratedDays) + " 天有记录"
                    if let share = segment.share {
                        line += "，占 " + pct(share)
                    }
                    line += "）"
                    if let medianRate = segment.medianRate {
                        line += "，脉率中位数 " + num(medianRate) + " 次/分"
                    }
                    lines.append(line + "。")
                }
            }
            let missing = missingNames(
                counts: segments.map(\.ratedCount))
            if missing.isEmpty {
                lines.append("四段都有带脉率的记录。")
            } else {
                lines.append("还没有带脉率记录的时段："
                    + missing.joined(separator: "、")
                    + "；没测过的时段不代表那个时段脉率正常。")
            }
            if unratedCount > 0 {
                lines.append("另有 " + String(unratedCount)
                    + " 次记录没有有效脉率，未计入时段。")
            }
            lines.append("一天内脉率本就有起伏，时段之间差多少"
                + "只描述记录构成，不证明身体变化，也不判断好坏；"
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

    public static func rateDaypart(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> RateDaypart {
        let grouped = group(sessions: sessions, now: now,
                            calendar: calendar)
        let ratedGroups = grouped.bySegment.map { group in
            group.filter {
                ($0.rate ?? 0) > 0 && ($0.rate ?? 0).isFinite
            }
        }
        let totalRated = ratedGroups.reduce(0) { $0 + $1.count }
        let segments = ratedGroups.enumerated().map { index, rated in
            let rates = rated.compactMap(\.rate)
            return RateSegment(
                label: segmentLabels[index],
                ratedCount: rated.count,
                ratedDays: Set(rated.map {
                    calendar.startOfDay(for: $0.date)
                }).count,
                share: totalRated > 0
                    ? Double(rated.count) / Double(totalRated) : nil,
                medianRate: rates.isEmpty ? nil : median(rates))
        }
        let totalSessions = grouped.bySegment.reduce(0) {
            $0 + $1.count
        }
        return RateDaypart(
            segments: segments,
            ratedCount: totalRated,
            unratedCount: totalSessions - totalRated,
            futureExcluded: grouped.futureExcluded)
    }

    // MARK: - Quality daypart distribution

    public struct QualitySegment: Equatable, Sendable {
        public let label: String
        public let sessionCount: Int
        public let usableCount: Int
        public let lowCount: Int
        public let unavailableCount: Int
        public let usableShare: Double?
    }

    public struct QualityDaypart: Equatable, Sendable {
        public let segments: [QualitySegment]
        public let sessionCount: Int
        public let futureExcluded: Int
        public var textLines: [String] {
            guard sessionCount > 0 else {
                var lines = ["质量时段：还没有把脉记录，"
                    + "没有记录不代表信号质量差；"
                    + "测几次后这里会按晨、午、晚、夜看可用占比。"]
                lines += tailLines
                return lines
            }
            var lines = ["质量时段（全部记录按晨、午、晚、夜四段，"
                + "可用指信号质量中及以上，共 "
                + String(sessionCount) + " 次）："]
            for segment in segments {
                if segment.sessionCount == 0 {
                    lines.append(segment.label + "没有记录。")
                } else {
                    var line = segment.label + " "
                        + String(segment.sessionCount) + " 次"
                    if let usable = segment.usableShare {
                        line += "，可用占 " + pct(usable)
                    }
                    if segment.lowCount > 0 {
                        line += "，偏低 " + String(segment.lowCount) + " 次"
                    }
                    if segment.unavailableCount > 0 {
                        line += "，无有效采集 "
                            + String(segment.unavailableCount) + " 次"
                    }
                    lines.append(line + "。")
                }
            }
            let missing = missingNames(
                counts: segments.map(\.sessionCount))
            if !missing.isEmpty {
                lines.append("还没有记录的时段："
                    + missing.joined(separator: "、")
                    + "；没测过的时段不代表那个时段质量正常。")
            }
            lines.append("质量只看手法稳定性（覆盖、遮光与测量状态），"
                + "时段之间差多少不代表身体好坏，"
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

    public static func qualityDaypart(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> QualityDaypart {
        let grouped = group(sessions: sessions, now: now,
                            calendar: calendar)
        let segments = grouped.bySegment.enumerated().map {
            index, group in
            let usable = group.filter {
                $0.tier == .high || $0.tier == .medium
            }.count
            return QualitySegment(
                label: segmentLabels[index],
                sessionCount: group.count,
                usableCount: usable,
                lowCount: group.filter { $0.tier == .low }.count,
                unavailableCount: group.filter {
                    $0.tier == .unavailable
                }.count,
                usableShare: group.isEmpty ? nil
                    : Double(usable) / Double(group.count))
        }
        return QualityDaypart(
            segments: segments,
            sessionCount: segments.reduce(0) { $0 + $1.sessionCount },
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
