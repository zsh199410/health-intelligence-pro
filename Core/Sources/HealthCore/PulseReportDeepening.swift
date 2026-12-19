import Foundation

/// Build 76 report deepening: transparent evidence grading, a personal
/// pulse-rate baseline band from prior days, contradiction prompts that
/// ask for a retest instead of averaging disagreement away, and a
/// retest quality comparison against the previous session. Pure
/// description of measured values only — no diagnosis, no accuracy
/// claim, no composite health score. Missing inputs are named as
/// missing and never counted as support.
public enum PulseReportDeepening {

    // MARK: - Evidence grade

    public enum EvidenceGrade: String, Equatable, Sendable {
        case strong = "证据等级：强"
        case moderate = "证据等级：中"
        case weak = "证据等级：弱"
        case insufficient = "证据等级：不足"
    }

    public struct Evidence: Equatable, Sendable {
        public let grade: EvidenceGrade
        /// Transparent per-factor account, in evaluation order.
        public let factorLines: [String]
        /// Inputs that were absent and therefore not counted.
        public let missingLines: [String]
        public var textLines: [String] {
            var lines = [grade.rawValue
                + "（只说明本次结论有多少实测依据支撑，不证明医学准确性）"]
            lines += factorLines
            lines += missingLines
            return lines
        }
    }

    /// Points are presentation bookkeeping, shown factor by factor so
    /// the grade can be audited: three consistent rounds +2, clean
    /// coverage +1, regular rhythm +1, watch within 5 次/分 +1,
    /// history of 5+ prior sessions +1, questionnaire calibration +1.
    /// A contradicting factor scores 0 and is named, never hidden.
    public static func evidence(
        roundCount: Int, spread: Double?, coverage: Double?,
        intervalCV: Double?, watchDifference: Double?,
        priorSessionCount: Int, questionnaireDone: Bool
    ) -> Evidence {
        guard roundCount > 0 else {
            return Evidence(grade: .insufficient,
                factorLines: ["本次没有有效采集轮次，倾向结论没有实测依据。"],
                missingLines: [])
        }
        var points = 0
        var factors: [String] = []
        var missing: [String] = []

        if roundCount >= 3 {
            if let spread, spread.isFinite, spread >= 0 {
                if spread <= PulsePrecisionSeries.maximumSpread {
                    points += 2
                    factors.append("三轮重复测量且轮间差 " + num(spread)
                        + " 次/分，在一致范围内（+2）。")
                } else {
                    factors.append("三轮轮间差 " + num(spread)
                        + " 次/分，超出一致范围，不加分，先复测。")
                }
            } else {
                missing.append("轮间差未记录，重复性未纳入证据等级。")
            }
        } else {
            factors.append("只有 " + String(roundCount)
                + " 轮，没有重复性证据，不加分。")
        }

        if let coverage, coverage.isFinite, coverage > 0, coverage <= 1 {
            if coverage >= 0.95 {
                points += 1
                factors.append("指尖覆盖 " + pct(coverage) + "，信号完整（+1）。")
            } else if coverage < 0.85 {
                factors.append("指尖覆盖 " + pct(coverage)
                    + " 偏低，信号完整性不加分。")
            } else {
                factors.append("指尖覆盖 " + pct(coverage) + "，可用但不加分。")
            }
        } else {
            missing.append("覆盖率未记录，信号完整性未纳入证据等级。")
        }

        if let intervalCV, intervalCV.isFinite, intervalCV >= 0 {
            if intervalCV <= 0.05 {
                points += 1
                factors.append("节律变异 " + pct(intervalCV) + "，规整（+1）。")
            } else if intervalCV > 0.09 {
                factors.append("节律变异 " + pct(intervalCV)
                    + " 偏大，节律规整性不加分。")
            } else {
                factors.append("节律变异 " + pct(intervalCV) + "，基本规整但不加分。")
            }
        } else {
            missing.append("节律变异未记录，未纳入证据等级。")
        }

        if let watchDifference, watchDifference.isFinite {
            let diff = abs(watchDifference)
            if diff <= 5 {
                points += 1
                factors.append("与手表最近心率相差 " + num(diff)
                    + " 次/分，两边接近（+1；不同时间测量，只作旁证）。")
            } else {
                factors.append("与手表最近心率相差 " + num(diff)
                    + " 次/分，旁证不加分，不判断哪边更准。")
            }
        } else {
            missing.append("没有手表对照读数，旁证未纳入证据等级。")
        }

        if priorSessionCount >= 5 {
            points += 1
            factors.append("此前已有 " + String(priorSessionCount)
                + " 次把脉记录，可与个人基线对照（+1）。")
        } else {
            factors.append("此前把脉记录 " + String(max(0, priorSessionCount))
                + " 次，个人基线对照不加分（满 5 次后计入）。")
        }

        if questionnaireDone {
            points += 1
            factors.append("已完成体质问卷校准（+1；问卷与把脉是两种依据）。")
        } else {
            missing.append("未做体质问卷校准，未纳入证据等级。")
        }

        let grade: EvidenceGrade
        switch points {
        case 5...: grade = .strong
        case 3...4: grade = .moderate
        case 1...2: grade = .weak
        default: grade = .insufficient
        }
        return Evidence(grade: grade, factorLines: factors,
                        missingLines: missing)
    }

    // MARK: - Personal pulse baseline band

    public struct BaselineBand: Equatable, Sendable {
        public let dayCount: Int
        public let median: Double
        public let typicalLow: Double
        public let typicalHigh: Double
        /// Current rate minus band median; nil without a current rate.
        public let deviationFromMedian: Double?
        public var textLines: [String] {
            var lines = ["个人脉率基线带：此前 " + String(dayCount)
                + " 天把脉日中位数构成，常见范围 " + num(typicalLow)
                + "–" + num(typicalHigh) + " 次/分（中位数 "
                + num(median) + " 次/分）。"]
            if let deviationFromMedian {
                if abs(deviationFromMedian) < 0.05 {
                    lines.append("本次脉率与个人基线中位数一致。")
                } else if deviationFromMedian > 0 {
                    lines.append("本次脉率高于个人基线中位数 "
                        + num(deviationFromMedian)
                        + " 次/分；活动、睡眠、情绪与测量时段都会影响，单次偏离不作判断。")
                } else {
                    lines.append("本次脉率低于个人基线中位数 "
                        + num(-deviationFromMedian)
                        + " 次/分；活动、睡眠、情绪与测量时段都会影响，单次偏离不作判断。")
                }
            }
            lines.append("基线带只来自你自己的历史把脉，不是人群正常范围。")
            return lines
        }
    }

    /// Prior measurements grouped by calendar day (day median, so a
    /// three-round session counts once), most recent 90 days before
    /// `now`, current day excluded by the caller passing prior entries.
    /// Needs at least 5 distinct days; otherwise nil and the caller
    /// shows `baselineShortfallLine`.
    public static func baselineBand(
        prior: [(date: Date, rate: Double)], currentRate: Double?,
        now: Date, calendar: Calendar = .current
    ) -> BaselineBand? {
        let dayMedians = dayMedians(prior: prior, now: now,
                                    calendar: calendar)
        guard dayMedians.count >= 5 else { return nil }
        let sorted = dayMedians.sorted()
        let current = currentRate.flatMap {
            $0.isFinite && $0 > 0 ? $0 : nil
        }
        let median = percentile(sorted, 0.5)
        return BaselineBand(
            dayCount: sorted.count, median: median,
            typicalLow: percentile(sorted, 0.25),
            typicalHigh: percentile(sorted, 0.75),
            deviationFromMedian: current.map { $0 - median })
    }

    public static func baselineShortfallLine(
        prior: [(date: Date, rate: Double)], now: Date,
        calendar: Calendar = .current
    ) -> String? {
        let days = dayMedians(prior: prior, now: now,
                              calendar: calendar).count
        guard days < 5 else { return nil }
        return "个人脉率基线带：此前把脉 " + String(days)
            + " 天，还差 " + String(5 - days)
            + " 天（不同日期）后给出你的常见范围；记录不足时不拿人群范围代替。"
    }

    private static func dayMedians(
        prior: [(date: Date, rate: Double)], now: Date,
        calendar: Calendar
    ) -> [Double] {
        let cutoff = now.addingTimeInterval(-90 * 24 * 3600)
        var byDay: [Date: [Double]] = [:]
        for item in prior where item.rate.isFinite && item.rate > 0
            && item.date >= cutoff && item.date < now {
            byDay[calendar.startOfDay(for: item.date), default: []]
                .append(item.rate)
        }
        return byDay.values.map { rates in
            let sorted = rates.sorted()
            let mid = sorted.count / 2
            return sorted.count % 2 == 0
                ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
        }
    }

    private static func percentile(_ sorted: [Double],
                                   _ fraction: Double) -> Double {
        guard let first = sorted.first else { return 0 }
        guard sorted.count > 1 else { return first }
        let rank = fraction * Double(sorted.count - 1)
        let lower = Int(rank.rounded(.down))
        let upper = min(lower + 1, sorted.count - 1)
        let weight = rank - Double(lower)
        return sorted[lower] * (1 - weight) + sorted[upper] * weight
    }

    // MARK: - Contradiction prompts

    /// Checks that disagreeing readings are surfaced, not averaged
    /// away. Each prompt ends in a retest or a named uncertainty;
    /// none of them decides which side is right.
    public static func contradictionLines(
        spread: Double?, watchDifference: Double?,
        deviationFromBaselineMedian: Double?,
        tendencyPrimary: String?, questionnairePrimary: String?
    ) -> [String] {
        var lines: [String] = []
        var checked = 0

        if let spread, spread.isFinite, spread >= 0 {
            checked += 1
            if spread > PulsePrecisionSeries.maximumSpread {
                lines.append("矛盾提示：三轮轮间差 " + num(spread)
                    + " 次/分超出一致范围，本次中位数只作参考；安静休息后同手复测，不强行平均。")
            }
        }
        if let watchDifference, watchDifference.isFinite {
            checked += 1
            if abs(watchDifference) > 10 {
                lines.append("矛盾提示：与手表最近心率相差 "
                    + num(abs(watchDifference))
                    + " 次/分，两边明显不一致；多半是测量时间与状态不同，安静时同姿势复测再对照，不判断哪边更准。")
            }
        }
        if let deviation = deviationFromBaselineMedian,
           deviation.isFinite {
            checked += 1
            if abs(deviation) > 10 {
                lines.append("矛盾提示：本次脉率偏离个人基线中位数 "
                    + num(abs(deviation))
                    + " 次/分；先回想测量前活动、睡眠与情绪，明天同一时段复测确认，不凭单次下结论。")
            }
        }
        if let tendencyPrimary, let questionnairePrimary {
            checked += 1
            if tendencyPrimary != questionnairePrimary {
                lines.append("矛盾提示：把脉倾向「" + tendencyPrimary
                    + "」与问卷结果「" + questionnairePrimary
                    + "」不一致；两者是不同依据，保养先看通用项，积累多次把脉后再看哪边更稳定。")
            }
        }

        if lines.isEmpty {
            if checked >= 2 {
                lines.append("互相矛盾检查：已核对 " + String(checked)
                    + " 项，未见明显互相矛盾的读数；这不等于结果已被医学证实。")
            } else {
                lines.append("互相矛盾检查：可核对的对照项不足（"
                    + String(checked)
                    + " 项），暂不能判断读数之间是否一致；缺失不等于一致。")
            }
        }
        return lines
    }

    // MARK: - Retest quality comparison

    public struct SessionQuality: Equatable, Sendable {
        public let tier: PulseReportQuality.Tier
        public let spread: Double?
        public let coverage: Double?
        public let intervalCV: Double?
        public init(tier: PulseReportQuality.Tier, spread: Double?,
                    coverage: Double?, intervalCV: Double?) {
            self.tier = tier
            self.spread = spread
            self.coverage = coverage
            self.intervalCV = intervalCV
        }
    }

    private static func tierRank(_ tier: PulseReportQuality.Tier) -> Int {
        switch tier {
        case .high: return 3
        case .medium: return 2
        case .low: return 1
        case .unavailable: return 0
        }
    }

    /// Compares this session's signal quality with the previous one so
    /// a retest shows whether technique actually improved. Quality
    /// only — rates themselves are compared by the baseline band.
    public static func qualityComparisonLines(
        current: SessionQuality, previous: SessionQuality?
    ) -> [String] {
        guard let previous else {
            return ["复测质量对比：这是可对照的第一次记录，本次"
                + current.tier.rawValue
                + "；下次把脉后这里会对比信号质量有没有变好。"]
        }
        var lines: [String] = []
        let rankDelta = tierRank(current.tier) - tierRank(previous.tier)
        if rankDelta > 0 {
            lines.append("复测质量对比：本次" + current.tier.rawValue
                + "，比上次（" + previous.tier.rawValue
                + "）更好，测量手法在进步。")
        } else if rankDelta < 0 {
            lines.append("复测质量对比：本次" + current.tier.rawValue
                + "，不如上次（" + previous.tier.rawValue
                + "）；多半是覆盖、遮光或状态问题，按提示调整后复测。")
        } else {
            lines.append("复测质量对比：本次与上次同为"
                + current.tier.rawValue + "，质量水平相近。")
        }
        if let now = current.spread, let before = previous.spread,
           now.isFinite, before.isFinite {
            let delta = now - before
            if abs(delta) < 0.05 {
                lines.append("轮间差与上次相同（" + num(now) + " 次/分）。")
            } else if delta < 0 {
                lines.append("轮间差由 " + num(before) + " 降到 "
                    + num(now) + " 次/分，三轮更一致。")
            } else {
                lines.append("轮间差由 " + num(before) + " 升到 "
                    + num(now) + " 次/分，三轮一致性下降。")
            }
        }
        if let now = current.coverage, let before = previous.coverage,
           now.isFinite, before.isFinite {
            let deltaPoints = (now - before) * 100
            if abs(deltaPoints) >= 1 {
                lines.append("指尖覆盖" + (deltaPoints > 0 ? "提高 " : "降低 ")
                    + num(abs(deltaPoints)) + " 个百分点（"
                    + pct(before) + " → " + pct(now) + "）。")
            }
        }
        if let now = current.intervalCV, let before = previous.intervalCV,
           now.isFinite, before.isFinite {
            let deltaPoints = (now - before) * 100
            if abs(deltaPoints) >= 1 {
                lines.append("节律变异" + (deltaPoints < 0 ? "减小 " : "增大 ")
                    + num(abs(deltaPoints)) + " 个百分点（"
                    + pct(before) + " → " + pct(now) + "）。")
            }
        }
        return lines
    }

    private static func num(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    private static func pct(_ fraction: Double) -> String {
        num(fraction * 100) + "%"
    }
}
