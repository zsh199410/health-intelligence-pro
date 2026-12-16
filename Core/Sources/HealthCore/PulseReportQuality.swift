import Foundation

/// Report-level quality presentation for one pulse measurement:
/// round-to-round consistency, watch-difference trend, a signal-quality
/// tier that grades how the care plan is presented, and a concrete
/// retest reminder. Pure description of measured values only — no
/// diagnosis, no accuracy claim, no invented score. Missing inputs are
/// named as missing, never treated as good or bad.
public enum PulseReportQuality {

    // MARK: - Signal quality tier

    public enum Tier: String, Equatable, Sendable {
        case high = "信号质量：好"
        case medium = "信号质量：中"
        case low = "信号质量：偏低"
        case unavailable = "信号质量：无有效采集"
    }

    /// Grades presentation only. Thresholds reuse existing report
    /// conventions: precision spread limit 5 次/分, rhythm CV bands
    /// 5%/9%. A single round can never reach `high` because there is
    /// no repeatability evidence.
    public static func tier(roundCount: Int, spread: Double?,
                            intervalCV: Double?, coverage: Double?) -> Tier {
        guard roundCount > 0 else { return .unavailable }
        let cv = intervalCV.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        let cov = coverage.flatMap { $0.isFinite && $0 > 0 && $0 <= 1 ? $0 : nil }
        let spr = spread.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        if let spr, spr > PulsePrecisionSeries.maximumSpread { return .low }
        if let cv, cv > 0.09 { return .low }
        if let cov, cov < 0.85 { return .low }
        if roundCount >= 3, let spr, spr <= 3,
           let cv, cv <= 0.05, let cov, cov >= 0.95 {
            return .high
        }
        return .medium
    }

    /// How the care plan should be read at this tier. Low quality does
    /// not hide the plan; it demotes tendency-specific items behind
    /// general ones and says so.
    public static func carePresentationLine(_ tier: Tier) -> String {
        switch tier {
        case .high:
            return "本次三轮一致、信号干净，保养方案可按倾向正常参考；仍是养生参考，非诊断非治疗。"
        case .medium:
            return "本次信号可用但重复性证据有限，保养方案先看通用项，倾向性内容结合多次把脉再看。"
        case .low:
            return "本次信号质量偏低，倾向推测只作参考；保养先按通用项做，安静状态下复测确认后再看倾向性内容。"
        case .unavailable:
            return "本次没有有效采集，保养为通用养生参考；遮光、两指盖严重测成功后再看倾向方案。"
        }
    }

    // MARK: - Round consistency

    public struct Consistency: Equatable, Sendable {
        public let roundRates: [Double]
        public let median: Double
        public let spread: Double
        /// Each round's signed deviation from the median, same order.
        public let deviations: [Double]
        public let gradeText: String
        public var textLines: [String] {
            var lines = ["三轮一致性：" + gradeText
                + "（中位数 " + num(median) + " 次/分，轮间最大差 "
                + num(spread) + " 次/分）"]
            for (index, rate) in roundRates.enumerated() {
                let dev = deviations[index]
                let devText = abs(dev) < 0.05 ? "与中位数一致"
                    : (dev > 0 ? "高于中位数 " + num(dev) : "低于中位数 " + num(-dev))
                lines.append("第 " + String(index + 1) + " 轮 " + num(rate)
                    + " 次/分，" + devText + "。")
            }
            lines.append("轮间差只说明本次重复测量的一致程度，不证明医学准确性；差异大时以复测为准，不强行平均。")
            return lines
        }
    }

    /// Nil unless at least two valid rounds; a single round has no
    /// consistency to present and must not be dressed up as one.
    public static func consistency(roundRates: [Double]) -> Consistency? {
        let rates = roundRates.filter { $0.isFinite && $0 > 0 }
        guard rates.count >= 2, rates.count == roundRates.count else { return nil }
        let sorted = rates.sorted()
        let mid = sorted.count / 2
        let median = sorted.count % 2 == 0
            ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
        let spread = (sorted.last ?? median) - (sorted.first ?? median)
        let grade: String
        if spread <= 3 {
            grade = "三轮很一致"
        } else if spread <= PulsePrecisionSeries.maximumSpread {
            grade = "三轮基本一致"
        } else {
            grade = "轮间差异较大，建议安静状态下复测"
        }
        return Consistency(roundRates: rates, median: median, spread: spread,
                           deviations: rates.map { $0 - median },
                           gradeText: grade)
    }

    // MARK: - Watch difference trend

    public struct WatchTrend: Equatable, Sendable {
        public let sampleCount: Int
        public let meanAbsoluteDifference: Double
        public let withinFiveCount: Int
        /// Recent-half minus earlier-half mean absolute difference;
        /// nil when fewer than four samples.
        public let trendDelta: Double?
        public var textLines: [String] {
            var lines = ["与手表差值趋势：近 " + String(sampleCount)
                + " 次平均相差 " + num(meanAbsoluteDifference) + " 次/分，其中 "
                + String(withinFiveCount) + "/" + String(sampleCount)
                + " 次在 5 次/分以内。"]
            if let trendDelta {
                if trendDelta <= -1.5 {
                    lines.append("最近几次的差值比较早几次更小，两边读数在靠近；不同时间测量，只作参考，不判断哪边更准。")
                } else if trendDelta >= 1.5 {
                    lines.append("最近几次的差值比更早几次更大，多半是测量时状态不同（活动、紧张、佩戴）；安静时同姿势复测再看，不判断哪边更准。")
                } else {
                    lines.append("最近几次与更早几次的差值相近，没有明显变化。")
                }
            } else {
                lines.append("对照次数还少（满 4 次后给出差值变化方向），先看平均差。")
            }
            return lines
        }
    }

    /// samples in chronological order (pulse rate, watch latest rate
    /// recorded at that report). Keeps the most recent `limit`.
    public static func watchTrend(
        samples: [(pulseRate: Double, watchRate: Double)], limit: Int = 10
    ) -> WatchTrend? {
        let valid = samples.filter {
            $0.pulseRate.isFinite && $0.pulseRate > 0
                && $0.watchRate.isFinite && $0.watchRate > 0
        }
        let recent = Array(valid.suffix(max(2, limit)))
        guard recent.count >= 2 else { return nil }
        let absDiffs = recent.map { abs($0.pulseRate - $0.watchRate) }
        let meanAbs = absDiffs.reduce(0, +) / Double(absDiffs.count)
        var delta: Double?
        if absDiffs.count >= 4 {
            let half = absDiffs.count / 2
            let earlier = Array(absDiffs.prefix(half))
            let later = Array(absDiffs.suffix(absDiffs.count - half))
            delta = later.reduce(0, +) / Double(later.count)
                - earlier.reduce(0, +) / Double(earlier.count)
        }
        return WatchTrend(sampleCount: recent.count,
                          meanAbsoluteDifference: meanAbs,
                          withinFiveCount: absDiffs.filter { $0 <= 5 }.count,
                          trendDelta: delta)
    }

    // MARK: - Retest reminder

    /// One concrete next-measurement suggestion. This is in-report
    /// guidance only; it does not schedule a system notification.
    public static func retestReminder(tier: Tier, historyCount: Int,
                                      daysSincePrevious: Int?) -> String {
        switch tier {
        case .unavailable:
            return "复测提醒：现在就可以重测——遮光、两指盖严、安静坐稳后开始。"
        case .low:
            return "复测提醒：今天安静状态下再测一次（休息 5 分钟、同一只手），两次对照后再看倾向。"
        case .medium:
            if historyCount < 3 {
                return "复测提醒：明天同一时段再测一次，测满 3 次后报告会给出常见倾向。"
            }
            return "复测提醒：保持固定时段测，隔天一次即可，连续记录比单次更可比。"
        case .high:
            if let days = daysSincePrevious, days >= 7 {
                return "复测提醒：距上次把脉已 " + String(days)
                    + " 天，本次质量好；之后保持每周测 2–3 次看趋势。"
            }
            return "复测提醒：本次质量好，不用马上重测；保持每周测 2–3 次、固定时段看趋势。"
        }
    }

    private static func num(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}
