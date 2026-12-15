import Foundation

/// Build 63 身体全景与把脉对照的纯汇总逻辑。
/// 只整理已有实测（日中位数、与个人基线偏离、把脉与手表差值、
/// 近 7 天常见倾向），不编数、不生成合成总分、不作诊断。
public enum BodyPanorama {

    /// 近 30 天每日中位数序列（按日升序）。非有限或非正值不纳入，
    /// 缺测的日子不补零、不插值，迷你趋势只画有记录的日子。
    public static func dailySeries(points: [TrendPoint], now: Date,
                                   calendar: Calendar = .current,
                                   windowDays: Int = 30) -> [TrendPoint] {
        let start = calendar.date(byAdding: .day, value: -windowDays, to: now) ?? now
        let eligible = points.filter {
            $0.value.isFinite && $0.value > 0 && $0.recordedAt <= now && $0.recordedAt >= start
        }
        let grouped = Dictionary(grouping: eligible, by: { calendar.startOfDay(for: $0.recordedAt) })
        return grouped.compactMap { day, dayPoints -> TrendPoint? in
            guard let value = median(dayPoints.map(\.value)) else { return nil }
            return TrendPoint(recordedAt: day, value: value)
        }.sorted { $0.recordedAt < $1.recordedAt }
    }

    /// 把一组日值归一化到 0...1 供迷你趋势绘制。
    /// 只有一个值或全部相等时返回中线 0.5，不夸大波动。
    public static func sparklineFractions(values: [Double]) -> [Double] {
        let finite = values.filter(\.isFinite)
        guard finite.count == values.count, !finite.isEmpty else { return [] }
        guard let low = finite.min(), let high = finite.max(), high > low else {
            return finite.map { _ in 0.5 }
        }
        return finite.map { ($0 - low) / (high - low) }
    }

    /// 与个人基线偏离的大白话一行。数据不足时明说缺什么，不给方向。
    public static func deviationLine(summary: BaselineSummary, unit: String,
                                     decimals: Int = 0) -> String {
        guard summary.direction != .insufficient,
              let current = summary.current, let baseline = summary.baseline,
              let change = summary.percentageChange else {
            return "数据不足：需至少 7 天记录才能和自己的基线比（现有 \(summary.uniqueDays) 天）"
        }
        let percent = Int((change * 100).rounded())
        let signed = percent > 0 ? "+\(percent)%" : "\(percent)%"
        return "最近 \(format(current, decimals: decimals)) \(unit) · 个人基线 \(format(baseline, decimals: decimals)) \(unit) · \(signed)，\(summary.direction.rawValue)"
    }

    /// 恢复结论的依据明细：逐项说哪项把结论往哪边推，带实测数值。
    /// HRV 低于基线、静息心率高于基线 = 往「负荷偏高」推；
    /// 反之往「相对轻松」推。基线不足时明说，不下方向。
    public static func recoveryDriverLines(day: AutonomicRecoveryDay) -> [String] {
        var lines: [String] = []
        if let sdnn = day.dailySDNN {
            lines.append(driverLine(name: "HRV SDNN", observation: sdnn, unit: "毫秒",
                                    lowerIsStrain: true))
        } else {
            lines.append("HRV SDNN：今天暂无静息采样，这一项没有参与判断。")
        }
        if let bpm = day.dailyRestingBPM {
            lines.append(driverLine(name: "静息心率", observation: bpm, unit: "次/分",
                                    lowerIsStrain: false))
        } else {
            lines.append("静息心率：今天暂无记录，这一项没有参与判断。")
        }
        return lines
    }

    private static func driverLine(name: String,
                                   observation: AutonomicRecoveryDay.Observation,
                                   unit: String, lowerIsStrain: Bool) -> String {
        let value = format(observation.value, decimals: 0)
        guard let median = observation.baselineMedian, median > 0,
              observation.direction != .insufficient else {
            return "\(name)：今日 \(value) \(unit)，基线参考不足 7 天，暂不判断方向。"
        }
        let percent = Int((((observation.value - median) / median) * 100).rounded())
        let signed = percent > 0 ? "+\(percent)%" : "\(percent)%"
        let base = "\(name)：今日 \(value) \(unit)，个人基线 \(format(median, decimals: 0)) \(unit)（\(signed)）"
        switch observation.direction {
        case .stable:
            return base + "，在自己平常范围内，不推高也不拉低结论。"
        case .lower:
            return base + (lowerIsStrain
                ? "，低于平常，把结论往负荷偏高推。"
                : "，低于平常，把结论往相对轻松推。")
        case .higher:
            return base + (lowerIsStrain
                ? "，高于平常，把结论往相对轻松推。"
                : "，高于平常，把结论往负荷偏高推。")
        case .insufficient:
            return base + "，暂不判断方向。"
        }
    }

    /// 把脉脉率与手表最近心率的对照一行。两者不同时间测量，
    /// 差值只作参考，不据此判定哪边不准。
    public static func watchComparisonLine(pulseRate: Double?, watchRate: Double?,
                                           watchDetail: String?) -> String? {
        guard let pulseRate, pulseRate.isFinite, pulseRate > 0 else { return nil }
        guard let watchRate, watchRate.isFinite, watchRate > 0 else {
            return "与手表对照：暂无手表最近心率，戴表同步后可对照差值。"
        }
        let diff = Int((pulseRate - watchRate).rounded())
        let diffText: String
        if diff == 0 {
            diffText = "与把脉一致"
        } else if diff > 0 {
            diffText = "把脉比手表高 \(diff) 次/分"
        } else {
            diffText = "把脉比手表低 \(-diff) 次/分"
        }
        var line = "与手表对照：手表最近心率 \(format(watchRate, decimals: 0)) 次/分，\(diffText)（不同时间测量，差值只作参考）"
        if let watchDetail, !watchDetail.isEmpty {
            line += " · " + watchDetail
        }
        return line
    }

    /// 近 N 次把脉与手表最近心率差值的历史统计。samples 按时间
    /// 升序传入（把脉脉率, 当时手表最近心率）；不足 2 次不生成，
    /// 单次差值已由 watchComparisonLine 展示。只展示不诊断，
    /// 两者不同时间测量，平均差不代表哪边更准。
    public static func watchDifferenceHistoryLine(
        samples: [(pulseRate: Double, watchRate: Double)], limit: Int = 10
    ) -> String? {
        let valid = samples.filter {
            $0.pulseRate.isFinite && $0.pulseRate > 0
                && $0.watchRate.isFinite && $0.watchRate > 0
        }
        let recent = Array(valid.suffix(max(2, limit)))
        guard recent.count >= 2 else { return nil }
        let diffs = recent.map { $0.pulseRate - $0.watchRate }
        let mean = diffs.reduce(0, +) / Double(diffs.count)
        let meanAbs = diffs.map { abs($0) }.reduce(0, +) / Double(diffs.count)
        let meanText: String
        if abs(mean) < 0.5 {
            meanText = "平均基本一致"
        } else if mean > 0 {
            meanText = "把脉平均比手表高 " + format(mean, decimals: 0) + " 次/分"
        } else {
            meanText = "把脉平均比手表低 " + format(-mean, decimals: 0) + " 次/分"
        }
        return "近 " + String(recent.count) + " 次与手表对照：" + meanText
            + "，平均相差 " + format(meanAbs, decimals: 0)
            + " 次/分（不同时间测量，只作参考，不判断哪边更准）"
    }

    /// 近 7 天把脉常见倾向与本次变化一句话。
    /// history 为近 7 天（含本次以前）每次把脉的主倾向名与时间。
    public static func sevenDayTendencyLine(history: [(date: Date, primary: String)],
                                            currentPrimary: String?, now: Date,
                                            calendar: Calendar = .current) -> String? {
        let start = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let recent = history.filter { $0.date >= start && $0.date <= now && !$0.primary.isEmpty }
        guard !recent.isEmpty else { return nil }
        var counts: [String: Int] = [:]
        for item in recent { counts[item.primary, default: 0] += 1 }
        guard let top = counts.max(by: { $0.value < $1.value }) else { return nil }
        var line = "近 7 天把脉 \(recent.count) 次，常见倾向 \(top.key)（\(top.value)/\(recent.count) 次）"
        if let currentPrimary, !currentPrimary.isEmpty {
            line += currentPrimary == top.key
                ? "，本次与常见倾向一致。"
                : "，本次是 \(currentPrimary)，与常见倾向不同，多测几次看哪边更稳。"
        } else {
            line += "。"
        }
        return line
    }

    /// 可信度低/中低时，保养方案前的一条优先补测提示。
    /// 按缺口优先级只给一条最要紧的，不堆清单。
    public static func priorityRetestHint(confidenceText: String?,
                                          hasWatchData: Bool,
                                          questionnaireDone: Bool,
                                          historyCount: Int) -> String? {
        guard let confidenceText,
              confidenceText.contains("可信度：低") || confidenceText.contains("可信度：中低")
        else { return nil }
        if !hasWatchData {
            return "先补这一项最要紧：戴手表同步静息心率、HRV、血氧后重测，倾向会明显更准。"
        }
        if !questionnaireDone {
            return "先补这一项最要紧：答一次体质问卷校准，之后每次把脉都会更贴合你。"
        }
        if historyCount < 3 {
            return "先补这一项最要紧：固定时段同手再测满 3 次，取常见倾向比单次可靠。"
        }
        return "本次依据偏少，固定时段同手复测一次再看保养方案更稳妥。"
    }

    private static func median(_ values: [Double]) -> Double? {
        let numbers = values.filter(\.isFinite).sorted()
        guard !numbers.isEmpty else { return nil }
        let middle = numbers.count / 2
        return numbers.count.isMultiple(of: 2)
            ? (numbers[middle - 1] + numbers[middle]) / 2
            : numbers[middle]
    }

    private static func format(_ value: Double, decimals: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.minimumFractionDigits = decimals
        formatter.maximumFractionDigits = decimals
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}

// MARK: - 身体全景深化：周/月切换、连续偏离提醒、睡眠-活动-恢复关联

extension BodyPanorama {

    /// 全景查看范围。周视图看近 7 天中位数与此前基线比，
    /// 月视图看最近一天与此前基线比，口径在文案中明示。
    public enum PanoramaRange: Int, CaseIterable, Sendable {
        case week = 7
        case month = 30

        public var title: String { self == .week ? "近7天" : "近30天" }
    }

    /// 指定范围内的每日中位数序列（缺测不补零）。
    public static func rangeSeries(points: [TrendPoint], range: PanoramaRange,
                                   now: Date, calendar: Calendar = .current) -> [TrendPoint] {
        dailySeries(points: points, now: now, calendar: calendar, windowDays: range.rawValue)
    }

    /// 随范围切换的偏离文案。
    /// - week：近 7 天日中位数再取中位数，与 8~30 天前基线（需至少 7 天）比。
    /// - month：最近一天与此前 30 天内基线（需至少 7 天）比，沿用 BaselineAnalyzer。
    /// 数据不足明说缺什么，不给方向。formatValue 供睡眠等特殊单位格式化。
    public static func rangeDeviationLine(points: [TrendPoint], range: PanoramaRange,
                                          unit: String, decimals: Int = 0,
                                          now: Date, calendar: Calendar = .current,
                                          formatValue: ((Double) -> String)? = nil) -> String {
        let render: (Double) -> String = formatValue ?? { format($0, decimals: decimals) + " " + unit }
        switch range {
        case .month:
            let summary = BaselineAnalyzer.summarize(points: points, now: now, calendar: calendar)
            guard summary.direction != .insufficient,
                  let current = summary.current, let baseline = summary.baseline,
                  let change = summary.percentageChange else {
                return "数据不足：需至少 7 天记录才能和自己的基线比（现有 \(summary.uniqueDays) 天）"
            }
            return "最近 \(render(current)) · 个人基线 \(render(baseline)) · \(signedPercent(change))，\(summary.direction.rawValue)"
        case .week:
            let recent = rangeSeries(points: points, range: .week, now: now, calendar: calendar)
            let weekStart = calendar.date(byAdding: .day, value: -7, to: now) ?? now
            let baselinePoints = points.filter { $0.recordedAt < weekStart }
            let baselineDays = dailySeries(points: baselinePoints, now: weekStart,
                                           calendar: calendar, windowDays: 23)
            guard let recentMedian = median(recent.map(\.value)) else {
                return "数据不足：近7天暂无记录，戴表同步后这里会给出与基线的偏离。"
            }
            guard baselineDays.count >= 7, let baseline = median(baselineDays.map(\.value)),
                  baseline > 0 else {
                return "数据不足：近7天有 \(recent.count) 天记录，此前基线需至少 7 天（现有 \(baselineDays.count) 天）才能比偏离。"
            }
            let change = (recentMedian - baseline) / baseline
            let direction = change > 0.12 ? "高于个人基线"
                : (change < -0.12 ? "低于个人基线" : "接近个人基线")
            return "近7天中位数 \(render(recentMedian)) · 此前基线 \(render(baseline)) · \(signedPercent(change))，\(direction)"
        }
    }

    /// 一类指标的连续偏离输入（名称与格式化由调用方给）。
    public struct DeviationCategory {
        public let name: String
        public let points: [TrendPoint]
        public let formatValue: (Double) -> String

        public init(name: String, points: [TrendPoint],
                    formatValue: @escaping (Double) -> String) {
            self.name = name
            self.points = points
            self.formatValue = formatValue
        }
    }

    /// 连续 3 个自然日同向偏离个人基线超过阈值（默认 12%，与
    /// BaselineAnalyzer 一致）时给一条大白话提醒，带依据数值；
    /// 只提示变化不诊断。多类同时触发时取偏离幅度最大的一类。
    /// 基线取这 3 天之前 30 天内日中位数，需至少 7 天；不足不提醒。
    public static func sustainedDeviationAlert(categories: [DeviationCategory],
                                               now: Date, calendar: Calendar = .current,
                                               threshold: Double = 0.12) -> String? {
        var best: (line: String, magnitude: Double)?
        for category in categories {
            guard let hit = sustainedDeviation(category: category, now: now,
                                               calendar: calendar, threshold: threshold)
            else { continue }
            if best == nil || hit.magnitude > best!.magnitude { best = hit }
        }
        return best?.line
    }

    private static func sustainedDeviation(category: DeviationCategory, now: Date,
                                           calendar: Calendar,
                                           threshold: Double) -> (line: String, magnitude: Double)? {
        let series = dailySeries(points: category.points, now: now,
                                 calendar: calendar, windowDays: 33)
        guard series.count >= 10 else { return nil }
        let lastThree = Array(series.suffix(3))
        // 必须是连续 3 个自然日，且最近一天不早于 2 天前（过期不提醒）。
        for index in 1..<3 {
            let gap = calendar.dateComponents([.day], from: lastThree[index - 1].recordedAt,
                                              to: lastThree[index].recordedAt).day ?? 0
            guard gap == 1 else { return nil }
        }
        let today = calendar.startOfDay(for: now)
        let age = calendar.dateComponents([.day], from: lastThree[2].recordedAt, to: today).day ?? 99
        guard age >= 0, age <= 2 else { return nil }
        let baselineDays = Array(series.dropLast(3))
        guard baselineDays.count >= 7,
              let baseline = median(baselineDays.map(\.value)), baseline > 0 else { return nil }
        let changes = lastThree.map { ($0.value - baseline) / baseline }
        let allHigher = changes.allSatisfy { $0 > threshold }
        let allLower = changes.allSatisfy { $0 < -threshold }
        guard allHigher || allLower else { return nil }
        let values = lastThree.map { category.formatValue($0.value) }.joined(separator: "、")
        let direction = allHigher ? "高于" : "低于"
        let magnitude = changes.map { abs($0) }.min() ?? 0
        let line = "提醒：\(category.name)已连续 3 天\(direction)自己的基线（\(values)，基线 \(category.formatValue(baseline))，偏离 \(signedPercent(changes[2])) 起）。这只是变化提示，不是诊断；留意睡眠、活动与身体感受，若伴随胸痛、呼吸困难、明显不适请及时就医。"
        return (line, magnitude)
    }

    /// 睡眠规律性与活动-恢复关联一句话。
    /// 规律性用入睡/醒来时刻变动中位数；关联用「当晚主睡眠时长 →
    /// 次日静息心率」配对做简单相关，样本少于 7 对明示不足；
    /// 只说伴随关系，不作因果断言。步数仅在有记录时附带提及。
    public static func sleepRecoveryAssociationLine(
        sleepMinutes: [TrendPoint], nextDayRestingHeartRate: [TrendPoint],
        steps: [TrendPoint], regularity: SleepTimingVariation?,
        now: Date, calendar: Calendar = .current) -> String {
        var parts: [String] = []
        if let regularity, regularity.adjacentPairs > 0,
           let onset = regularity.medianOnsetChange,
           let wake = regularity.medianWakeChange {
            parts.append("近7天入睡时刻变动中位数 \(Int(onset.rounded())) 分钟、醒来 \(Int(wake.rounded())) 分钟（\(regularity.adjacentPairs) 对相邻日）")
        } else {
            parts.append("睡眠规律性数据不足（需相邻两晚都有记录）")
        }
        let pairs = sleepNextDayPairs(sleepMinutes: sleepMinutes,
                                      nextDay: nextDayRestingHeartRate,
                                      now: now, calendar: calendar)
        if pairs.count < 7 {
            parts.append("睡眠与次日静息心率的关联样本不足（现有 \(pairs.count) 对，需至少 7 对），暂不判断")
        } else if let coefficient = correlation(pairs) {
            if coefficient <= -0.3 {
                parts.append("这段时间睡得较长的夜晚，次日静息心率往往较低（\(pairs.count) 对记录的伴随关系，不代表因果）")
            } else if coefficient >= 0.3 {
                parts.append("这段时间睡得较长的夜晚，次日静息心率反而偏高（\(pairs.count) 对记录的伴随关系，不代表因果）")
            } else {
                parts.append("这段时间没看出睡眠时长与次日静息心率的明显关联（\(pairs.count) 对记录）")
            }
        } else {
            parts.append("睡眠时长几乎不变，算不出与次日静息心率的关联")
        }
        let stepDays = rangeSeries(points: steps, range: .week, now: now, calendar: calendar)
        if let stepMedian = median(stepDays.map(\.value)), stepDays.count >= 3 {
            parts.append("近7天步数日中位数约 \(format(stepMedian, decimals: 0)) 步")
        }
        return parts.joined(separator: "；") + "。"
    }

    /// 当晚睡眠（按醒来日归组）与次日指标配对。
    private static func sleepNextDayPairs(sleepMinutes: [TrendPoint],
                                          nextDay: [TrendPoint], now: Date,
                                          calendar: Calendar) -> [(Double, Double)] {
        let sleepByDay = Dictionary(
            uniqueKeysWithValues: dailySeries(points: sleepMinutes, now: now,
                                              calendar: calendar, windowDays: 30)
                .map { ($0.recordedAt, $0.value) })
        let nextByDay = Dictionary(
            uniqueKeysWithValues: dailySeries(points: nextDay, now: now,
                                              calendar: calendar, windowDays: 30)
                .map { ($0.recordedAt, $0.value) })
        var pairs: [(Double, Double)] = []
        for (day, minutes) in sleepByDay {
            guard let following = calendar.date(byAdding: .day, value: 1, to: day),
                  let value = nextByDay[following] else { continue }
            pairs.append((minutes, value))
        }
        return pairs
    }

    private static func correlation(_ pairs: [(Double, Double)]) -> Double? {
        guard pairs.count >= 2 else { return nil }
        let meanX = pairs.map(\.0).reduce(0, +) / Double(pairs.count)
        let meanY = pairs.map(\.1).reduce(0, +) / Double(pairs.count)
        var numerator = 0.0, sumX = 0.0, sumY = 0.0
        for (x, y) in pairs {
            numerator += (x - meanX) * (y - meanY)
            sumX += (x - meanX) * (x - meanX)
            sumY += (y - meanY) * (y - meanY)
        }
        guard sumX > 0, sumY > 0 else { return nil }
        return numerator / (sumX.squareRoot() * sumY.squareRoot())
    }

    private static func signedPercent(_ change: Double) -> String {
        let percent = Int((change * 100).rounded())
        return percent > 0 ? "+\(percent)%" : "\(percent)%"
    }
}
