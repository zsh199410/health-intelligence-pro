import Foundation

/// Build 100 pulse deepening phase 6: how recorded sessions are
/// spread across record-age buckets (近 7 天 / 7–29 天前 /
/// 30–89 天前 / 90 天及以上前), once by pulse rate and once by
/// signal quality. Pure description of recorded sessions only —
/// age says how new a record is, never how the body is doing;
/// bucket differences do not prove change over time, quality
/// reflects coverage, light shielding and measurement state,
/// and no composite score is produced. Sessions are counted
/// once each (the caller groups rounds within three hours, same
/// as phase 3); unrated sessions are named separately, never
/// filled with a zero rate.
public enum PulseDeepeningPhase6 {

    public typealias Session = PulseDeepeningPhase3.Session

    private static let bucketNames = [
        "近 7 天", "7–29 天前", "30–89 天前", "90 天及以上前"
    ]

    /// Whole calendar days between the session day and today.
    private static func ageDays(of date: Date, now: Date,
                                calendar: Calendar) -> Int {
        calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: date),
            to: calendar.startOfDay(for: now)).day ?? 0
    }

    private static func bucketIndex(age: Int) -> Int {
        switch age {
        case ..<7: return 0
        case ..<30: return 1
        case ..<90: return 2
        default: return 3
        }
    }

    // MARK: - Rate age distribution

    public struct RateBucket: Equatable, Sendable {
        public let name: String
        /// Sessions with a valid rate in this age bucket.
        public let ratedCount: Int
        /// Share of all rated sessions; nil when none are rated.
        public let share: Double?
        /// Median rate; nil when the bucket has no rated session.
        public let medianRate: Double?
    }

    public struct RateAgeDistribution: Equatable, Sendable {
        public let buckets: [RateBucket]
        public let ratedCount: Int
        /// Sessions without a valid rate (named, not zero-filled).
        public let unratedCount: Int
        /// Age of the newest rated session; nil when none.
        public let latestRatedAgeDays: Int?
        public let futureExcluded: Int
        public var textLines: [String] {
            guard ratedCount > 0 else {
                return ["脉率年龄分布：还没有带脉率的把脉记录，"
                    + "没有记录不代表脉率有问题；测几次后这里会看脉率记录的新旧分布。"]
            }
            var lines = ["脉率年龄分布（按记录距今天数分档，共 "
                + String(ratedCount) + " 次带脉率记录）："]
            for bucket in buckets {
                if bucket.ratedCount == 0 {
                    lines.append(bucket.name + "没有带脉率的记录。")
                } else {
                    var line = bucket.name + " "
                        + String(bucket.ratedCount) + " 次"
                    if let share = bucket.share {
                        line += "（占 " + pct(share) + "）"
                    }
                    if let medianRate = bucket.medianRate {
                        line += "，脉率中位数 " + num(medianRate)
                            + " 次/分"
                    }
                    lines.append(line + "。")
                }
            }
            if let age = latestRatedAgeDays {
                lines.append(age == 0
                    ? "最近一次带脉率的记录是今天。"
                    : "最近一次带脉率的记录在 " + String(age) + " 天前。")
            }
            lines.append(comparisonLine)
            if unratedCount > 0 {
                lines.append("另有 " + String(unratedCount)
                    + " 次记录没有有效脉率，未计入分布。")
            }
            lines.append("年龄只说明记录新不新，档间脉率差不证明身体变化；"
                + "没有记录不等于脉率正常，久没测也不代表有问题。")
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private var comparisonLine: String {
            guard let recent = buckets.first,
                  let old = buckets.last,
                  recent.ratedCount >= 3, old.ratedCount >= 3,
                  let recentMedian = recent.medianRate,
                  let oldMedian = old.medianRate else {
                return "近 7 天与 90 天及以上前的带脉率记录还不够"
                    + "（两边各满 3 次后才对照），先不下结论。"
            }
            let delta = recentMedian - oldMedian
            let deltaText: String
            if abs(delta) < 2 {
                deltaText = "两边基本接近"
            } else if delta > 0 {
                deltaText = "近 7 天高 " + num(delta) + " 次/分"
            } else {
                deltaText = "近 7 天低 " + num(-delta) + " 次/分"
            }
            return "近 7 天与 90 天及以上前比：脉率中位数 "
                + num(oldMedian) + " → " + num(recentMedian)
                + " 次/分，" + deltaText + "。"
        }
    }

    public static func rateAgeDistribution(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> RateAgeDistribution {
        var future = 0
        var unrated = 0
        var rates: [[Double]] = [[], [], [], []]
        var latestAge: Int?
        for session in sessions {
            if session.date > now { future += 1; continue }
            guard let rate = session.rate, rate.isFinite, rate > 0
            else { unrated += 1; continue }
            let age = ageDays(of: session.date, now: now,
                              calendar: calendar)
            rates[bucketIndex(age: age)].append(rate)
            latestAge = min(latestAge ?? age, age)
        }
        let total = rates.reduce(0) { $0 + $1.count }
        let buckets = zip(bucketNames, rates).map { name, values in
            RateBucket(
                name: name, ratedCount: values.count,
                share: total > 0
                    ? Double(values.count) / Double(total) : nil,
                medianRate: values.isEmpty ? nil : median(values))
        }
        return RateAgeDistribution(
            buckets: buckets, ratedCount: total,
            unratedCount: unrated, latestRatedAgeDays: latestAge,
            futureExcluded: future)
    }

    // MARK: - Quality age distribution

    public struct QualityBucket: Equatable, Sendable {
        public let name: String
        public let sessionCount: Int
        /// Share of all sessions; nil when there are none.
        public let share: Double?
        /// Sessions graded medium or better.
        public let usableCount: Int
        public let lowCount: Int
        public let unavailableCount: Int
        /// Usable share; nil when the bucket has no sessions
        /// (missing, not zero quality).
        public let usableShare: Double?
    }

    public struct QualityAgeDistribution: Equatable, Sendable {
        public let buckets: [QualityBucket]
        public let sessionCount: Int
        /// Age of the newest session; nil when none.
        public let latestAgeDays: Int?
        public let futureExcluded: Int
        public var textLines: [String] {
            guard sessionCount > 0 else {
                return ["质量年龄分布：还没有把脉记录，"
                    + "没有记录不代表信号质量差；测几次后这里会看可用占比随记录新旧的分布。"]
            }
            var lines = ["质量年龄分布（按记录距今天数分档，可用指信号质量中及以上，共 "
                + String(sessionCount) + " 次）："]
            for bucket in buckets {
                if bucket.sessionCount == 0 {
                    lines.append(bucket.name + "没有记录。")
                } else {
                    var line = bucket.name + " "
                        + String(bucket.sessionCount) + " 次"
                    if let share = bucket.share {
                        line += "（占 " + pct(share) + "）"
                    }
                    if let usable = bucket.usableShare {
                        line += "，可用占 " + pct(usable)
                    }
                    if bucket.lowCount > 0 {
                        line += "，偏低 " + String(bucket.lowCount)
                            + " 次"
                    }
                    if bucket.unavailableCount > 0 {
                        line += "，无有效采集 "
                            + String(bucket.unavailableCount) + " 次"
                    }
                    lines.append(line + "。")
                }
            }
            if let age = latestAgeDays {
                lines.append(age == 0
                    ? "最近一次把脉记录是今天。"
                    : "最近一次把脉记录在 " + String(age) + " 天前。")
            }
            lines.append(comparisonLine)
            lines.append("质量只看手法稳定性（覆盖、遮光与测量状态），"
                + "年龄档间差不代表身体好坏，也不证明医学准确性；"
                + "没有记录不等于质量正常。")
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private var comparisonLine: String {
            guard let recent = buckets.first,
                  let old = buckets.last,
                  recent.sessionCount >= 3, old.sessionCount >= 3,
                  let recentShare = recent.usableShare,
                  let oldShare = old.usableShare else {
                return "近 7 天与 90 天及以上前的记录还不够"
                    + "（两边各满 3 次后才对照），先不下结论。"
            }
            let deltaPoints = (recentShare - oldShare) * 100
            let deltaText: String
            if abs(deltaPoints) < 5 {
                deltaText = "两边基本接近"
            } else if deltaPoints > 0 {
                deltaText = "近 7 天高 " + num(deltaPoints)
                    + " 个百分点"
            } else {
                deltaText = "近 7 天低 " + num(-deltaPoints)
                    + " 个百分点"
            }
            return "近 7 天与 90 天及以上前比：可用占比 "
                + pct(oldShare) + " → " + pct(recentShare)
                + "，" + deltaText + "。"
        }
    }

    public static func qualityAgeDistribution(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> QualityAgeDistribution {
        var future = 0
        var grouped: [[Session]] = [[], [], [], []]
        var latestAge: Int?
        for session in sessions {
            if session.date > now { future += 1; continue }
            let age = ageDays(of: session.date, now: now,
                              calendar: calendar)
            grouped[bucketIndex(age: age)].append(session)
            latestAge = min(latestAge ?? age, age)
        }
        let total = grouped.reduce(0) { $0 + $1.count }
        let buckets = zip(bucketNames, grouped).map { name, group in
            let usable = group.filter {
                $0.tier == .high || $0.tier == .medium
            }.count
            return QualityBucket(
                name: name, sessionCount: group.count,
                share: total > 0
                    ? Double(group.count) / Double(total) : nil,
                usableCount: usable,
                lowCount: group.filter { $0.tier == .low }.count,
                unavailableCount: group.filter {
                    $0.tier == .unavailable
                }.count,
                usableShare: group.isEmpty ? nil
                    : Double(usable) / Double(group.count))
        }
        return QualityAgeDistribution(
            buckets: buckets, sessionCount: total,
            latestAgeDays: latestAge, futureExcluded: future)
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
