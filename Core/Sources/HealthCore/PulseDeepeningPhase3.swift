import Foundation

/// Build 85 pulse deepening phase 3: when measurements happen
/// (time-of-day pattern) and whether signal quality is holding up
/// week over week. Pure description of recorded sessions only — no
/// diagnosis, no accuracy claim, no composite score. Sessions are
/// counted once each (the caller groups rounds within three hours);
/// missing weeks and missing buckets are named as missing, never
/// filled with zero-quality or zero-rate stand-ins.
public enum PulseDeepeningPhase3 {

    public struct Session: Equatable, Sendable {
        public let date: Date
        public let tier: PulseReportQuality.Tier
        public let rate: Double?
        public init(date: Date, tier: PulseReportQuality.Tier,
                    rate: Double?) {
            self.date = date
            self.tier = tier
            self.rate = rate
        }
    }

    // MARK: - Time-of-day pattern

    public struct TimeBucket: Equatable, Sendable {
        public let name: String
        public let sessionCount: Int
        /// Median rate in this bucket; nil below three rated sessions.
        public let medianRate: Double?
    }

    public struct TimeOfDay: Equatable, Sendable {
        public let buckets: [TimeBucket]
        public let totalSessions: Int
        public let futureExcluded: Int
        public let dominantName: String?
        public let dominantShare: Double?
        public var textLines: [String] {
            guard totalSessions > 0 else {
                return ["测量时段规律：近 90 天还没有把脉记录，"
                    + "没有记录不等于身体有问题；测几次后这里会看你通常在什么时段测。"]
            }
            var lines = ["测量时段规律（近 90 天共 "
                + String(totalSessions) + " 次）："]
            for bucket in buckets where bucket.sessionCount > 0 {
                var line = bucket.name + " " + String(bucket.sessionCount)
                    + " 次"
                if let medianRate = bucket.medianRate {
                    line += "，脉率中位数 " + num(medianRate) + " 次/分"
                }
                lines.append(line + "。")
            }
            if totalSessions < 6 {
                lines.append("记录还不足 6 次，先不判断时段是否固定；"
                    + "尽量在相近时段测，前后对照才更可比。")
            } else if let dominantName, let dominantShare,
                      dominantShare >= 0.5 {
                lines.append("多半在" + dominantName + "测（占 "
                    + pct(dominantShare)
                    + "），时段较固定，前后对照的可比性较好。")
            } else {
                lines.append("测量时段比较分散，没有哪个时段占一半以上；"
                    + "不同时段脉率本就有差别，对照时记得看测量时间。")
            }
            if futureExcluded > 0 {
                lines.append("有 " + String(futureExcluded)
                    + " 条记录时间在未来，未计入（多半是设备时间问题）。")
            }
            return lines
        }
    }

    private static let bucketRanges: [(name: String, hours: Range<Int>)] = [
        ("凌晨（0–6 点）", 0..<6),
        ("清晨（6–9 点）", 6..<9),
        ("上午（9–12 点）", 9..<12),
        ("下午（12–18 点）", 12..<18),
        ("晚上（18–22 点）", 18..<22),
        ("深夜（22–24 点）", 22..<24)
    ]

    /// Last 90 days up to `now`; future-dated sessions are excluded
    /// and counted, never silently dropped.
    public static func timeOfDay(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> TimeOfDay {
        let cutoff = now.addingTimeInterval(-90 * 24 * 3600)
        var counts = [Int](repeating: 0, count: bucketRanges.count)
        var rates = [[Double]](repeating: [], count: bucketRanges.count)
        var future = 0
        var total = 0
        for session in sessions {
            if session.date > now { future += 1; continue }
            guard session.date >= cutoff else { continue }
            let hour = calendar.component(.hour, from: session.date)
            guard let index = bucketRanges.firstIndex(
                where: { $0.hours.contains(hour) }) else { continue }
            counts[index] += 1
            total += 1
            if let rate = session.rate, rate.isFinite, rate > 0 {
                rates[index].append(rate)
            }
        }
        let buckets = bucketRanges.indices.map { index in
            TimeBucket(name: bucketRanges[index].name,
                       sessionCount: counts[index],
                       medianRate: rates[index].count >= 3
                           ? median(rates[index]) : nil)
        }
        var dominantName: String?
        var dominantShare: Double?
        if total > 0, let best = counts.indices.max(by: {
            counts[$0] < counts[$1]
        }), counts[best] > 0 {
            dominantName = bucketRanges[best].name
            dominantShare = Double(counts[best]) / Double(total)
        }
        return TimeOfDay(buckets: buckets, totalSessions: total,
                         futureExcluded: future,
                         dominantName: dominantName,
                         dominantShare: dominantShare)
    }

    /// Morning (6–12) versus evening (18–24) median rate, only when
    /// both sides have at least three rated sessions. Descriptive:
    /// a difference is expected across the day and is not judged.
    public static func morningEveningLine(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> String? {
        let cutoff = now.addingTimeInterval(-90 * 24 * 3600)
        var morning: [Double] = []
        var evening: [Double] = []
        for session in sessions
        where session.date >= cutoff && session.date <= now {
            guard let rate = session.rate, rate.isFinite, rate > 0
            else { continue }
            let hour = calendar.component(.hour, from: session.date)
            if (6..<12).contains(hour) { morning.append(rate) }
            if hour >= 18 { evening.append(rate) }
        }
        guard morning.count >= 3, evening.count >= 3 else { return nil }
        let morningMedian = median(morning)
        let eveningMedian = median(evening)
        let diff = eveningMedian - morningMedian
        let diffText: String
        if abs(diff) < 0.05 {
            diffText = "两边基本相同"
        } else if diff > 0 {
            diffText = "晚上高 " + num(diff) + " 次/分"
        } else {
            diffText = "晚上低 " + num(-diff) + " 次/分"
        }
        return "晨晚对照：上午脉率中位数 " + num(morningMedian)
            + " 次/分（" + String(morning.count) + " 次），晚上 "
            + num(eveningMedian) + " 次/分（" + String(evening.count)
            + " 次），" + diffText
            + "；一天内脉率起伏是常态，只描述不判断好坏。"
    }

    // MARK: - Weekly quality trend

    public struct WeekQuality: Equatable, Sendable {
        public let weekStart: Date
        public let isCurrentWeek: Bool
        public let sessionCount: Int
        /// Share of sessions graded medium or better; nil when the
        /// week has no sessions (missing, not zero quality).
        public let usableShare: Double?
    }

    public struct QualityTrend: Equatable, Sendable {
        public let weeks: [WeekQuality]
        public var textLines: [String] {
            let recorded = weeks.filter { $0.sessionCount > 0 }
            guard !recorded.isEmpty else {
                return ["质量周趋势：近 8 周还没有把脉记录，"
                    + "没有记录不代表信号质量差。"]
            }
            var lines = ["质量周趋势（近 8 周，可用指信号质量中及以上）："]
            for week in weeks.reversed() where week.sessionCount > 0 {
                var line = (week.isCurrentWeek ? "本周至今 " : "一周 ")
                    + String(week.sessionCount) + " 次"
                if let share = week.usableShare {
                    line += "，可用占 " + pct(share)
                }
                lines.append(line + "。")
            }
            let complete = weeks.filter { !$0.isCurrentWeek }
            let recent = Array(complete.suffix(4))
            let prior = Array(complete.prefix(4))
            let recentCount = recent.reduce(0) { $0 + $1.sessionCount }
            let priorCount = prior.reduce(0) { $0 + $1.sessionCount }
            if recentCount >= 3, priorCount >= 3,
               let recentShare = pooledShare(recent),
               let priorShare = pooledShare(prior) {
                let deltaPoints = (recentShare - priorShare) * 100
                if abs(deltaPoints) < 5 {
                    lines.append("最近 4 个整周可用占比与此前 4 周接近（"
                        + pct(priorShare) + " → " + pct(recentShare)
                        + "），测量手法保持得不错。")
                } else if deltaPoints > 0 {
                    lines.append("最近 4 个整周可用占比比此前 4 周提高 "
                        + num(deltaPoints) + " 个百分点（"
                        + pct(priorShare) + " → " + pct(recentShare)
                        + "），手法在进步。")
                } else {
                    lines.append("最近 4 个整周可用占比比此前 4 周降低 "
                        + num(-deltaPoints) + " 个百分点（"
                        + pct(priorShare) + " → " + pct(recentShare)
                        + "）；看看是不是覆盖、遮光或测量状态变了。")
                }
            } else {
                lines.append("整周记录还不够（最近 4 周 "
                    + String(recentCount) + " 次、此前 4 周 "
                    + String(priorCount)
                    + " 次，各满 3 次后才比较），先不下结论。")
            }
            return lines
        }

        private func pooledShare(_ weeks: [WeekQuality]) -> Double? {
            let total = weeks.reduce(0) { $0 + $1.sessionCount }
            guard total > 0 else { return nil }
            let usable = weeks.reduce(0.0) {
                $0 + ($1.usableShare ?? 0) * Double($1.sessionCount)
            }
            return usable / Double(total)
        }
    }

    /// Eight natural weeks ending with the current (partial) week.
    /// Week start follows the calendar's firstWeekday.
    public static func qualityTrend(
        sessions: [Session], now: Date,
        calendar: Calendar = .current
    ) -> QualityTrend {
        let currentWeekStart = weekStart(of: now, calendar: calendar)
        var weeks: [WeekQuality] = []
        for offset in stride(from: 7, through: 0, by: -1) {
            guard let start = calendar.date(
                byAdding: .day, value: -7 * offset,
                to: currentWeekStart),
                  let end = calendar.date(byAdding: .day, value: 7,
                                          to: start) else { continue }
            let inWeek = sessions.filter {
                $0.date >= start && $0.date < end && $0.date <= now
            }
            let usable = inWeek.filter {
                $0.tier == .high || $0.tier == .medium
            }.count
            weeks.append(WeekQuality(
                weekStart: start, isCurrentWeek: offset == 0,
                sessionCount: inWeek.count,
                usableShare: inWeek.isEmpty ? nil
                    : Double(usable) / Double(inWeek.count)))
        }
        return QualityTrend(weeks: weeks)
    }

    private static func weekStart(of date: Date,
                                  calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: day)
        let delta = (weekday - calendar.firstWeekday + 7) % 7
        return calendar.date(byAdding: .day, value: -delta, to: day)
            ?? day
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
