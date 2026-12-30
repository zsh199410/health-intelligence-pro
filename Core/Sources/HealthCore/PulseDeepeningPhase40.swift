import Foundation

/// Build 270 pulse deepening phase 40: rolling comparison
/// of the most recent 175 complete days against the 175
/// complete days immediately before them. Today is not in
/// either segment, so both segments are whole days and the
/// boundary moves with the calendar. This rolling window
/// differs from the phase 15 rolling 30-day, phase 16
/// rolling 7-day, phase 17 rolling 14-day, phase 18
/// rolling 21-day, phase 19 rolling 28-day, phase 20
/// rolling 35-day, phase 21 rolling 42-day, phase 22
/// rolling 49-day, phase 23 rolling 56-day, phase 24
/// rolling 63-day, phase 25 rolling 70-day, phase 26
/// rolling 77-day, phase 27 rolling 84-day, phase 28 rolling 91-day,
/// phase 29 rolling 98-day, phase 30 rolling 105-day, phase 31 rolling 112-day, phase 32 rolling 119-day
/// phase 33 rolling 126-day, phase 34 rolling 133-day, phase 35 rolling 140-day, phase 36 rolling 147-day, phase 37 rolling 154-day and phase 38 rolling 161-day, phase 39 rolling 168-day comparisons and from the weekly calendar (complete
/// natural weeks starting Monday plus this week so far):
/// a 175-day segment is about twenty-five weeks, usually holds
/// more records than a 168-day one and is a little
/// steadier, yet is even less close to the recent past
/// than shorter windows, and a median can still be
/// swayed by twenty-two or twenty-three straight weeks of records, so
/// read it only as a rough picture. Records from today,
/// from the future, and from before the 350-day window
/// are counted separately and excluded; session times
/// are real measurement times and segment by that date.
/// Pure description only: a segment with no record cannot
/// be compared and is never filled with zero, any gap
/// between segments may simply reflect different
/// measurement times, routines and activity, and proves
/// nothing about the body; the rate is a phone optical
/// estimate, not a cun/guan/chi pulse reading, quality
/// reflects coverage, light shielding and measurement
/// state, and no HRV, stress score or composite score
/// is produced.
public enum PulseDeepeningPhase40 {

    public typealias Session = PulseDeepeningPhase3.Session

    /// Segment order is always recent, then prior.
    public static let segmentLabels = ["近175天", "此前175天"]

    private struct Segmented {
        var recent: [Session]
        var prior: [Session]
        var outsideExcluded: Int
        var todayExcluded: Int
        var futureExcluded: Int
    }

    private static func segment(sessions: [Session], now: Date,
                                calendar: Calendar) -> Segmented {
        let todayStart = calendar.startOfDay(for: now)
        let recentStart = calendar.date(
            byAdding: .day, value: -175, to: todayStart)
            ?? todayStart
        let priorStart = calendar.date(
            byAdding: .day, value: -350, to: todayStart)
            ?? todayStart
        var result = Segmented(recent: [], prior: [],
                               outsideExcluded: 0,
                               todayExcluded: 0,
                               futureExcluded: 0)
        for session in sessions {
            if session.date > now {
                result.futureExcluded += 1
            } else if session.date >= todayStart {
                result.todayExcluded += 1
            } else if session.date >= recentStart {
                result.recent.append(session)
            } else if session.date >= priorStart {
                result.prior.append(session)
            } else {
                result.outsideExcluded += 1
            }
        }
        return result
    }

    private static func tailLines(outside: Int, today: Int,
                                  future: Int) -> [String] {
        var parts: [String] = []
        if outside > 0 {
            parts.append("有 " + String(outside)
                + " 条记录在近350天窗口之前")
        }
        if today > 0 {
            parts.append("有 " + String(today)
                + " 条是今天的记录（今天还没过完，不进对照）")
        }
        if future > 0 {
            parts.append("有 " + String(future)
                + " 条记录时间在未来（多半是设备时间问题）")
        }
        return parts.isEmpty ? []
            : [parts.joined(separator: "；") + "，均未计入。"]
    }

    // MARK: - Quality, recent 175 days vs prior 175 days

    public struct QualitySegment: Equatable, Sendable {
        public let label: String
        public let sessionCount: Int
        public let usableCount: Int
        public let highCount: Int
        public let mediumCount: Int
        public let lowCount: Int
        public let unavailableCount: Int
        public let usableShare: Double?
    }

    public struct QualityRolling: Equatable, Sendable {
        public let segments: [QualitySegment]
        public let outsideExcluded: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public var textLines: [String] {
            let recent = segments[0]
            let prior = segments[1]
            guard recent.sessionCount + prior.sessionCount > 0
            else {
                var lines = ["质量近175天对照：近350天还没有把脉记录，"
                    + "没有记录不代表信号质量差；"
                    + "测几次后这里会把近175天和此前175天对照看。"]
                lines += tailLines(outside: outsideExcluded,
                                   today: todayExcluded,
                                   future: futureExcluded)
                return lines
            }
            var lines = ["质量近175天对照（近175个完整日与紧挨着的"
                + "此前175个完整日对照，今天不进窗口，"
                + "可用指信号质量中及以上；175天约二十五周，"
                + "窗口更长，比168天通常记录更多、稍稳一些，"
                + "但更不贴近最近，占比仍可能被连续二十二二十三周的"
                + "记录左右、只看个大概）："]
            for segment in segments {
                if segment.sessionCount == 0 {
                    lines.append(segment.label + "没有记录。")
                } else {
                    var line = segment.label + " "
                        + String(segment.sessionCount) + " 次"
                    if let usable = segment.usableShare {
                        line += "，可用占 " + pct(usable)
                    }
                    line += "，高 " + String(segment.highCount)
                        + " 次、中 " + String(segment.mediumCount)
                        + " 次"
                    if segment.lowCount > 0 {
                        line += "，偏低 "
                            + String(segment.lowCount) + " 次"
                    }
                    if segment.unavailableCount > 0 {
                        line += "，无有效采集 "
                            + String(segment.unavailableCount)
                            + " 次"
                    }
                    lines.append(line + "。")
                }
            }
            if let recentShare = recent.usableShare,
               let priorShare = prior.usableShare {
                let gap = (recentShare - priorShare) * 100
                if gap == 0 {
                    lines.append("近175天与此前175天可用占比相同，"
                        + "只描述这两段记录。")
                } else {
                    lines.append("近175天可用占比比此前175天"
                        + (gap > 0 ? "高 " : "低 ")
                        + num(abs(gap))
                        + " 个百分点，只描述这两段记录。")
                }
                if recent.sessionCount != prior.sessionCount {
                    lines.append("两段记录次数不同，"
                        + "记录越少的一段，"
                        + "占比越容易被单次测量左右。")
                }
            } else {
                let empty = recent.sessionCount == 0
                    ? recent.label : prior.label
                lines.append(empty + "没有记录，"
                    + "两段不能对照，也不报相差；"
                    + "没测过不代表那段质量正常。")
            }
            lines.append("质量只看手法稳定性（覆盖、遮光与测量状态），"
                + "两段差多少不代表身体好坏，"
                + "也不证明医学准确性。")
            lines += tailLines(outside: outsideExcluded,
                               today: todayExcluded,
                               future: futureExcluded)
            return lines
        }
    }

    public static func qualityRolling175(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> QualityRolling {
        let segmented = segment(sessions: sessions, now: now,
                                calendar: calendar)
        let buckets = [segmented.recent, segmented.prior]
        let segments = buckets.enumerated().map { index, bucket in
            let usable = bucket.filter {
                $0.tier == .high || $0.tier == .medium
            }.count
            return QualitySegment(
                label: segmentLabels[index],
                sessionCount: bucket.count,
                usableCount: usable,
                highCount: bucket.filter { $0.tier == .high }.count,
                mediumCount: bucket.filter {
                    $0.tier == .medium
                }.count,
                lowCount: bucket.filter { $0.tier == .low }.count,
                unavailableCount: bucket.filter {
                    $0.tier == .unavailable
                }.count,
                usableShare: bucket.isEmpty ? nil
                    : Double(usable) / Double(bucket.count))
        }
        return QualityRolling(
            segments: segments,
            outsideExcluded: segmented.outsideExcluded,
            todayExcluded: segmented.todayExcluded,
            futureExcluded: segmented.futureExcluded)
    }

    // MARK: - Rate, recent 175 days vs prior 175 days

    public struct RateSegment: Equatable, Sendable {
        public let label: String
        public let ratedCount: Int
        public let ratedDays: Int
        public let medianRate: Double?
        public let minRate: Double?
        public let maxRate: Double?
    }

    public struct RateRolling: Equatable, Sendable {
        /// Recent 175 complete days, then prior 175.
        public let segments: [RateSegment]
        public let unratedCount: Int
        public let outsideExcluded: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public var textLines: [String] {
            let recent = segments[0]
            let prior = segments[1]
            guard recent.ratedCount + prior.ratedCount > 0 else {
                var lines = ["脉率近175天对照：近350天还没有带脉率的"
                    + "把脉记录，没有记录不代表脉率有问题；"
                    + "测几次后这里会把近175天和此前175天对照看。"]
                lines += tailLines(outside: outsideExcluded,
                                   today: todayExcluded,
                                   future: futureExcluded)
                return lines
            }
            var lines = ["脉率近175天对照（近175个完整日与紧挨着的"
                + "此前175个完整日对照，今天不进窗口；"
                + "这是滚动窗口，和按自然周分的周历、"
                + "十五期近30天、十六期近7天、十七期近14天、"
                + "十八期近21天、十九期近28天、二十期近35天、"
                + "二十一期近42天、二十二期近49天、"
                + "二十三期近56天、二十四期近63天、"
                + "二十五期近70天、二十六期近77天、"
                + "二十七期近84天、二十八期近91天、二十九期近98天、三十期近105天、三十一期近112天、三十二期近119天、三十三期近126天、三十四期近133天、三十五期近140天、三十六期近147天、三十七期近154天、三十八期近161天、三十九期近168天对照口径不同；"
                + "175天约二十五周，窗口更长，比168天通常记录更多、"
                + "稍稳一些，但更不贴近最近，"
                + "中位数仍可能被连续二十二二十三周的记录左右、"
                + "只看个大概）："]
            for segment in segments {
                if segment.ratedCount == 0 {
                    lines.append(segment.label
                        + "没有带脉率的记录。")
                } else {
                    var line = segment.label + " "
                        + String(segment.ratedCount) + " 次（"
                        + String(segment.ratedDays) + " 天有记录）"
                    if let medianRate = segment.medianRate {
                        line += "，脉率中位数 " + num(medianRate)
                            + " 次/分"
                    }
                    if let minRate = segment.minRate,
                       let maxRate = segment.maxRate {
                        line += "，范围 " + num(minRate) + " 至 "
                            + num(maxRate) + " 次/分"
                    }
                    lines.append(line + "。")
                }
            }
            if let recentMedian = recent.medianRate,
               let priorMedian = prior.medianRate {
                let gap = recentMedian - priorMedian
                if gap == 0 {
                    lines.append("近175天与此前175天中位数相同，"
                        + "只描述这两段记录，不判断好坏。")
                } else {
                    lines.append("近175天中位数比此前175天"
                        + (gap > 0 ? "高 " : "低 ")
                        + num(abs(gap))
                        + " 次/分，只描述这两段记录，"
                        + "不判断哪段更好。")
                }
                if recent.ratedCount != prior.ratedCount {
                    lines.append("两段记录次数不同，"
                        + "记录越少的一段，"
                        + "中位数越容易被单次测量左右。")
                }
            } else {
                let empty = recent.ratedCount == 0
                    ? recent.label : prior.label
                lines.append(empty + "没有带脉率的记录，"
                    + "两段不能对照，也不报相差；"
                    + "没测过不代表那段脉率正常。")
            }
            if unratedCount > 0 {
                lines.append("另有 " + String(unratedCount)
                    + " 次记录没有有效脉率，未计入对照。")
            }
            lines.append("脉率是手机光学估算，不是中医寸、关、尺"
                + "脉诊；两段的气温、作息、活动量和测量时段"
                + "本就可能不同，差多少只描述记录构成，"
                + "不证明身体变化，也不判断好坏；"
                + "对照时尽量看相近时段。")
            lines += tailLines(outside: outsideExcluded,
                               today: todayExcluded,
                               future: futureExcluded)
            return lines
        }
    }

    public static func rateRolling175(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> RateRolling {
        let segmented = segment(sessions: sessions, now: now,
                                calendar: calendar)
        let buckets = [segmented.recent, segmented.prior]
        let ratedBuckets = buckets.map { bucket in
            bucket.filter {
                ($0.rate ?? 0) > 0 && ($0.rate ?? 0).isFinite
            }
        }
        let segments = ratedBuckets.enumerated().map {
            index, rated in
            let rates = rated.compactMap(\.rate)
            return RateSegment(
                label: segmentLabels[index],
                ratedCount: rated.count,
                ratedDays: Set(rated.map {
                    calendar.startOfDay(for: $0.date)
                }).count,
                medianRate: rates.isEmpty ? nil : median(rates),
                minRate: rates.min(),
                maxRate: rates.max())
        }
        let windowCount = buckets.reduce(0) { $0 + $1.count }
        let ratedCount = ratedBuckets.reduce(0) { $0 + $1.count }
        return RateRolling(
            segments: segments,
            unratedCount: windowCount - ratedCount,
            outsideExcluded: segmented.outsideExcluded,
            todayExcluded: segmented.todayExcluded,
            futureExcluded: segmented.futureExcluded)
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
