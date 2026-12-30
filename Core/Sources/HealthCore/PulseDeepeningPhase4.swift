import Foundation

/// Build 90 pulse deepening phase 4: pulse rate across natural
/// seasons and how regular the retest rhythm is. Pure description
/// of recorded sessions only — no diagnosis, no recommended
/// measurement frequency, no composite score. Sessions are counted
/// once each (the caller groups rounds within three hours, same as
/// phase 3); seasons and intervals without records are named as
/// missing, never filled with zero-rate stand-ins.
public enum PulseDeepeningPhase4 {

    public typealias Session = PulseDeepeningPhase3.Session

    // MARK: - Seasonal rate trend

    public struct SeasonRate: Equatable, Sendable {
        /// e.g. "2026年秋（9–11月）"; the current season is marked.
        public let label: String
        public let isCurrentSeason: Bool
        public let sessionCount: Int
        public let ratedCount: Int
        /// Median rate; nil below three rated sessions.
        public let medianRate: Double?
    }

    public struct SeasonalTrend: Equatable, Sendable {
        /// Five season instances, oldest first: the same season last
        /// year through the current (partial) season.
        public let seasons: [SeasonRate]
        public let futureExcluded: Int
        public var textLines: [String] {
            let recorded = seasons.filter { $0.sessionCount > 0 }
            guard !recorded.isEmpty else {
                return ["脉率季节趋势：最近五个季节还没有把脉记录，"
                    + "没有记录不等于身体有问题；跨季测几次后这里会看脉率随季节的变化。"]
            }
            var lines = ["脉率季节趋势（自然季：春 3–5 月、夏 6–8 月、"
                + "秋 9–11 月、冬 12–2 月）："]
            for season in seasons.reversed() {
                let prefix = season.isCurrentSeason ? "本季 " : ""
                if season.sessionCount == 0 {
                    lines.append(prefix + season.label + "没有记录。")
                } else if let medianRate = season.medianRate {
                    lines.append(prefix + season.label + " "
                        + String(season.sessionCount) + " 次，脉率中位数 "
                        + num(medianRate) + " 次/分。")
                } else {
                    lines.append(prefix + season.label + " "
                        + String(season.sessionCount)
                        + " 次，带脉率的只有 " + String(season.ratedCount)
                        + " 次（不足 3 次），先不给中位数。")
                }
            }
            if let current = seasons.last, let previous = seasons.dropLast().last {
                lines.append(comparisonLine(
                    current: current, other: previous, otherName: "上一季"))
            }
            if let current = seasons.last, let lastYear = seasons.first,
               seasons.count == 5 {
                lines.append(comparisonLine(
                    current: current, other: lastYear, otherName: "去年同季"))
            }
            lines.append("季节之间脉率有差别是常态，还受测量时段、活动和"
                + "环境温度影响；这里只描述不判断好坏。")
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private func comparisonLine(current: SeasonRate, other: SeasonRate,
                                    otherName: String) -> String {
            guard let currentMedian = current.medianRate,
                  let otherMedian = other.medianRate else {
                return "本季与" + otherName
                    + "还不能比（两边都要满 3 次带脉率的记录），先不下结论。"
            }
            let diff = currentMedian - otherMedian
            let diffText: String
            if abs(diff) < 0.05 {
                diffText = "两边基本相同"
            } else if diff > 0 {
                diffText = "本季高 " + num(diff) + " 次/分"
            } else {
                diffText = "本季低 " + num(-diff) + " 次/分"
            }
            return "本季与" + otherName + "比：中位数 " + num(otherMedian)
                + " → " + num(currentMedian) + " 次/分，" + diffText + "。"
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
    public static func seasonalTrend(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> SeasonalTrend {
        let current = seasonStart(of: now, calendar: calendar)
        guard let currentStart = calendar.date(from: DateComponents(
            year: current.year, month: current.month, day: 1)) else {
            return SeasonalTrend(seasons: [], futureExcluded: 0)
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
            let rates = inSeason.compactMap { session -> Double? in
                guard let rate = session.rate, rate.isFinite, rate > 0
                else { return nil }
                return rate
            }
            return SeasonRate(
                label: entry.info.label,
                isCurrentSeason: index == starts.count - 1,
                sessionCount: inSeason.count,
                ratedCount: rates.count,
                medianRate: rates.count >= 3 ? median(rates) : nil)
        }
        return SeasonalTrend(seasons: seasons, futureExcluded: future)
    }

    // MARK: - Retest interval regularity

    public struct RetestRhythm: Equatable, Sendable {
        public let sessionCount: Int
        /// Day gaps between consecutive sessions, oldest first.
        public let intervals: [Int]
        public let medianInterval: Double?
        /// 较规律 / 有波动 / 较分散; nil when intervals are too few
        /// or the median is under a day (same-day retests dominate).
        public let regularity: String?
        public let daysSinceLast: Int?
        public let futureExcluded: Int
        public var textLines: [String] {
            guard sessionCount > 0 else {
                return ["复测间隔规律：近 180 天还没有把脉记录，"
                    + "没有记录不等于身体有问题。"]
            }
            guard let medianInterval, intervals.count >= 2 else {
                return ["复测间隔规律：近 180 天共 " + String(sessionCount)
                    + " 次，间隔还太少，先不判断规律；"
                    + "间隔只描述记录习惯，不代表应该多久测一次。"]
            }
            var lines = ["复测间隔规律（近 180 天共 "
                + String(sessionCount) + " 次，间隔中位数 "
                + num(medianInterval) + " 天）："]
            let buckets = intervalBuckets(intervals)
            let bucketText = buckets.filter { $0.count > 0 }
                .map { $0.name + " " + String($0.count) + " 次" }
                .joined(separator: "、")
            if !bucketText.isEmpty {
                lines.append("间隔分布：" + bucketText + "。")
            }
            if let regularity {
                lines.append("复测节奏" + regularity + "。")
            } else if medianInterval < 1 {
                lines.append("同日连测较多，间隔中位数不足 1 天，"
                    + "先不按天判断规律。")
            } else {
                lines.append("间隔还不足 4 个，先不判断规律。")
            }
            if let daysSinceLast {
                lines.append(sinceLastLine(daysSinceLast: daysSinceLast,
                                           medianInterval: medianInterval))
            }
            lines.append("间隔只描述记录习惯，不代表应该多久测一次；"
                + "有不适及时就医，不要等复测节奏。")
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }

        private func sinceLastLine(daysSinceLast: Int,
                                   medianInterval: Double) -> String {
            let base = "距上次把脉 " + String(daysSinceLast) + " 天"
            guard medianInterval >= 1 else { return base + "。" }
            let ratio = Double(daysSinceLast) / medianInterval
            if ratio < 0.8 {
                return base + "，还没到你平时的复测间隔。"
            } else if ratio <= 1.25 {
                return base + "，接近你平时的复测间隔。"
            }
            return base + "，已超过平时复测间隔约 " + num(ratio) + " 倍。"
        }
    }

    private static func intervalBuckets(
        _ intervals: [Int]
    ) -> [(name: String, count: Int)] {
        let ranges: [(name: String, range: ClosedRange<Int>)] = [
            ("同日", 0...0), ("1–3 天", 1...3), ("4–7 天", 4...7),
            ("8–14 天", 8...14), ("15 天及以上", 15...Int.max)
        ]
        return ranges.map { entry in
            (entry.name, intervals.filter { entry.range.contains($0) }.count)
        }
    }

    /// Sessions in the last 180 days up to `now`. Gaps are calendar
    /// days between session dates; future-dated sessions are excluded
    /// and counted.
    public static func retestRhythm(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> RetestRhythm {
        let cutoff = now.addingTimeInterval(-180 * 24 * 3600)
        var future = 0
        var dates: [Date] = []
        for session in sessions {
            if session.date > now { future += 1; continue }
            guard session.date >= cutoff else { continue }
            dates.append(session.date)
        }
        dates.sort()
        var intervals: [Int] = []
        for (earlier, later) in zip(dates, dates.dropFirst()) {
            let gap = calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: earlier),
                to: calendar.startOfDay(for: later)).day ?? 0
            intervals.append(max(0, gap))
        }
        let medianInterval = intervals.isEmpty ? nil
            : median(intervals.map(Double.init))
        var regularity: String?
        if intervals.count >= 4, let medianInterval, medianInterval >= 1 {
            let sorted = intervals.map(Double.init).sorted()
            let iqr = percentile(sorted, 0.75) - percentile(sorted, 0.25)
            let ratio = iqr / medianInterval
            regularity = ratio <= 0.5 ? "较规律"
                : (ratio <= 1.0 ? "有波动" : "较分散")
        }
        let daysSinceLast = dates.last.map {
            max(0, calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: $0),
                to: calendar.startOfDay(for: now)).day ?? 0)
        }
        return RetestRhythm(sessionCount: dates.count,
                            intervals: intervals,
                            medianInterval: medianInterval,
                            regularity: regularity,
                            daysSinceLast: daysSinceLast,
                            futureExcluded: future)
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count % 2 == 0
            ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    private static func percentile(_ sorted: [Double],
                                   _ fraction: Double) -> Double {
        guard let first = sorted.first else { return 0 }
        if sorted.count == 1 { return first }
        let position = fraction * Double(sorted.count - 1)
        let lower = Int(position.rounded(.down))
        let upper = min(lower + 1, sorted.count - 1)
        let weight = position - Double(lower)
        return sorted[lower] * (1 - weight) + sorted[upper] * weight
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
}
