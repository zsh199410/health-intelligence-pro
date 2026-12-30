import Foundation

// Build 82 线B：心脏深化二期（恢复心率趋势、静息心率周历）。
// 口径：输入为日值趋势点；同日多点取中位数代表该日，不把点数冒充天数；
// 无记录不填零、不冒充正常；只和自己的历史比，不套外部阈值判好坏，
// 不作诊断。恢复心率受训练强度影响大，走向只描述、不评价。

private func heartPhase2Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 按自然日分组、每天取中位数；未来点与非有限值剔除。
/// allowNonPositive 为真时保留零与负值（恢复心率落差可为负）。
private func heartPhase2Daily(_ points: [TrendPoint], now: Date,
                              calendar: Calendar,
                              allowNonPositive: Bool) -> [(day: Date, value: Double)] {
    var byDay: [Date: [Double]] = [:]
    for point in points where point.value.isFinite && point.recordedAt <= now
        && (allowNonPositive || point.value > 0) {
        byDay[calendar.startOfDay(for: point.recordedAt), default: []].append(point.value)
    }
    return byDay.compactMap { day, values in
        heartPhase2Median(values).map { (day: day, value: $0) }
    }.sorted { $0.day < $1.day }
}

// MARK: - 恢复心率趋势

/// 运动后 1 分钟恢复心率的 90 天趋势：最新值与距今天数、
/// 近 30 天与此前 30 天中位数对照、个人常见范围。
/// 恢复心率只在完成体能训练后由系统记录，没训练就没数据，
/// 记录稀疏是常态；两段各至少 3 天才比较，不足明说。
public struct RecoveryHeartRateTrend: Sendable {
    public let recordedDays: Int
    public let latestValue: Double?
    /// 最新记录距今的自然日数（0 为今天）；无记录为 nil。
    public let latestAgeDays: Int?
    public let recentMedian: Double?
    public let recentDays: Int
    public let priorMedian: Double?
    public let priorDays: Int
    /// 个人常见范围 P25–P75（至少 7 天才给）。
    public let typicalLow: Double?
    public let typicalHigh: Double?

    public var delta: Double? {
        guard let recentMedian, let priorMedian,
              recentDays >= 3, priorDays >= 3 else { return nil }
        return recentMedian - priorMedian
    }

    public var lineText: String {
        guard let latestValue else {
            return "最近 90 天没有可读取的恢复心率。通常要在手表上完成体能训练后系统才会记录，没有记录不代表恢复不好。"
        }
        var text = String(format: "最新 %.0f 次/分", latestValue.rounded())
        if let latestAgeDays {
            text += latestAgeDays == 0 ? "（今天）" : "（\(latestAgeDays) 天前）"
        }
        text += "，90 天共 \(recordedDays) 天有记录"
        if let typicalLow, let typicalHigh {
            text += String(format: "，个人常见范围 %.0f–%.0f 次/分",
                           typicalLow.rounded(), typicalHigh.rounded())
        }
        if let delta, let recentMedian {
            let rounded = Int(delta.rounded())
            text += String(format: "。近 30 天中位数 %.0f 次/分", recentMedian.rounded())
            if rounded == 0 {
                text += "，与此前 30 天基本持平"
            } else if rounded > 0 {
                text += "，比此前 30 天高 \(rounded) 次/分"
            } else {
                text += "，比此前 30 天低 \(-rounded) 次/分"
            }
        } else {
            text += "。近 60 天记录不足（近 30 天 \(recentDays) 天、此前 30 天 \(priorDays) 天，各需至少 3 天），暂不比较走向"
        }
        text += "。恢复心率随训练强度与类型变化很大，只和自己的历史比，不套外部标准判好坏。"
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current) -> RecoveryHeartRateTrend {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -89, to: today) ?? today
        let daily = heartPhase2Daily(points, now: now, calendar: calendar,
                                     allowNonPositive: true)
            .filter { $0.day >= start }
        let recentStart = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        let priorStart = calendar.date(byAdding: .day, value: -59, to: today) ?? today
        let recent = daily.filter { $0.day >= recentStart }
        let prior = daily.filter { $0.day >= priorStart && $0.day < recentStart }
        let values = daily.map(\.value).sorted()
        func percentile(_ fraction: Double) -> Double? {
            guard values.count >= 7 else { return nil }
            let rank = fraction * Double(values.count - 1)
            let lower = Int(rank.rounded(.down))
            let upper = min(lower + 1, values.count - 1)
            return values[lower] + (values[upper] - values[lower]) * (rank - Double(lower))
        }
        return RecoveryHeartRateTrend(
            recordedDays: daily.count,
            latestValue: daily.last?.value,
            latestAgeDays: daily.last.map {
                calendar.dateComponents([.day], from: $0.day, to: today).day ?? 0
            },
            recentMedian: heartPhase2Median(recent.map(\.value)),
            recentDays: recent.count,
            priorMedian: heartPhase2Median(prior.map(\.value)),
            priorDays: prior.count,
            typicalLow: percentile(0.25), typicalHigh: percentile(0.75))
    }
}

// MARK: - 静息心率周历

/// 静息心率最近若干个自然周的逐周中位数与有记录天数。
/// 本周尚未过完，单独标注「本周至今」，不与整周直接比；
/// 整周之间只比中位数走向，不判好坏。
public struct RestingHeartRateWeeklyCalendar: Sendable {
    public struct Week: Equatable, Sendable, Identifiable {
        public let weekStart: Date
        /// 该周日值中位数；无记录为 nil，不填零。
        public let median: Double?
        public let recordedDays: Int
        public let isCurrentWeek: Bool
        public var id: Date { weekStart }

        public func lineText(calendar: Calendar) -> String {
            let month = calendar.component(.month, from: weekStart)
            let day = calendar.component(.day, from: weekStart)
            let label = isCurrentWeek ? "本周至今（\(month)月\(day)日起）"
                                      : "\(month)月\(day)日起一周"
            guard let median else { return "\(label)：没有记录" }
            return String(format: "%@：中位数 %.0f 次/分 · 有记录 %d 天",
                          label, median.rounded(), recordedDays)
        }
    }

    /// 由旧到新排列，最后一周是本周。
    public let weeks: [Week]
    public let weeksWithData: Int
    /// 最早与最近整周（各至少 3 天）中位数之差；不足为 nil。
    public let fullWeekDelta: Double?

    public var summaryLine: String {
        guard weeksWithData > 0 else {
            return "最近 \(weeks.count) 周没有可读取的静息心率。手表通常在佩戴静息时才估算，没有记录不代表异常。"
        }
        var text = "最近 \(weeks.count) 周有 \(weeksWithData) 周有记录，逐周看中位数走向，本周未过完不与整周直接比。"
        if let fullWeekDelta {
            let rounded = Int(fullWeekDelta.rounded())
            if rounded == 0 {
                text += "最近整周与窗口内最早整周基本持平。"
            } else if rounded > 0 {
                text += "最近整周中位数比窗口内最早整周高 \(rounded) 次/分。"
            } else {
                text += "最近整周中位数比窗口内最早整周低 \(-rounded) 次/分。"
            }
        } else {
            text += "有足够记录的整周不足两周，暂不比较周间走向。"
        }
        text += "静息心率受睡眠、活动与身体状态影响，只和自己的历史比，不套外部标准判好坏。"
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current,
                                 weekCount: Int = 8) -> RestingHeartRateWeeklyCalendar {
        let count = max(1, weekCount)
        let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start
            ?? calendar.startOfDay(for: now)
        var starts: [Date] = []
        for offset in stride(from: count - 1, through: 0, by: -1) {
            if let start = calendar.date(byAdding: .day, value: -7 * offset,
                                         to: currentWeekStart) {
                starts.append(start)
            }
        }
        let windowStart = starts.first ?? currentWeekStart
        let daily = heartPhase2Daily(points, now: now, calendar: calendar,
                                     allowNonPositive: false)
            .filter { $0.day >= windowStart }
        var weeks: [Week] = []
        for (index, start) in starts.enumerated() {
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let inWeek = daily.filter { $0.day >= start && $0.day < end }
            weeks.append(Week(weekStart: start,
                              median: heartPhase2Median(inWeek.map(\.value)),
                              recordedDays: inWeek.count,
                              isCurrentWeek: index == starts.count - 1))
        }
        let fullWeeks = weeks.dropLast().filter { $0.recordedDays >= 3 }
        var delta: Double?
        if fullWeeks.count >= 2,
           let first = fullWeeks.first?.median,
           let last = fullWeeks.last?.median {
            delta = last - first
        }
        return RestingHeartRateWeeklyCalendar(
            weeks: weeks,
            weeksWithData: weeks.filter { $0.recordedDays > 0 }.count,
            fullWeekDelta: delta)
    }
}
