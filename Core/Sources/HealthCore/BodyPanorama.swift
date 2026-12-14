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
        formatter.minimumFractionDigits = decimals
        formatter.maximumFractionDigits = decimals
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}
