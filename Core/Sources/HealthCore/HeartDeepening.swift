import Foundation

// Build 77 线A：心脏页深化（日均落区停留、静息心率趋势、血氧呼吸趋势）。
// 口径：输入均为按自然日汇总的日值（trend 日均），不是日内逐时采样，
// 因此「停留」按天数计、明示不是运动区间时长；无记录不填零、不冒充
// 正常；只和自己的历史比，不套外部阈值判好坏，不作诊断。

private func heartDeepMedian(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 同一天多个点时取最后一个（日值本应一天一个，防御重复）。
private func heartDeepDaily(_ points: [TrendPoint], now: Date,
                            calendar: Calendar) -> [(day: Date, value: Double)] {
    var byDay: [Date: Double] = [:]
    for point in points where point.value.isFinite && point.value > 0 && point.recordedAt <= now {
        byDay[calendar.startOfDay(for: point.recordedAt)] = point.value
    }
    return byDay.map { (day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
}

// MARK: - 日均心率落区停留

/// 近窗口日均心率落在各区间的天数、最长连续停留与最近一周对照。
/// 这是「日均值落在哪一区」的天数分布，看不出一天内在各区间的时长。
public struct HeartRateZoneDwell: Sendable {
    public struct Zone: Equatable, Sendable, Identifiable {
        public let label: String
        public let dayCount: Int
        public let share: Double
        /// 该区最长连续停留天数（自然日连续且都有记录才算连续）。
        public let longestRunDays: Int
        public var id: String { label }
        public var lineText: String {
            "\(dayCount) 天 · 占 \(Int((share * 100).rounded()))%"
                + (longestRunDays > 1 ? " · 最长连续 \(longestRunDays) 天" : "")
        }
    }

    public let windowDays: Int
    public let recordedDays: Int
    public let zones: [Zone]
    /// 最近 7 天有记录天数与其中日均 ≥100 的天数；无记录为 nil 不填零。
    public let recentWeekRecordedDays: Int
    public let recentWeekElevatedDays: Int?

    public var summaryLine: String {
        guard recordedDays > 0 else {
            return "最近 \(windowDays) 天没有可读取的日均心率，落区停留无从统计。没有记录不代表心率正常，只是没数据。"
        }
        var text = "最近 \(windowDays) 天共 \(recordedDays) 天有记录，按每天的平均值落区计天数，"
            + "不是一天内在各区间的停留时长，也不是运动心率区间。"
        if let elevated = recentWeekElevatedDays {
            text += "最近 7 天 \(recentWeekRecordedDays) 天有记录，其中日均 100 及以上 \(elevated) 天；"
                + "日均偏高可能与活动多、没戴稳或身体状态有关，单看这个数不下结论。"
        }
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current,
                                 windowDays: Int = 30) -> HeartRateZoneDwell {
        let days = max(7, windowDays)
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        let daily = heartDeepDaily(points, now: now, calendar: calendar)
            .filter { $0.day >= start }
        let definitions: [(label: String, lower: Double, upper: Double)] = [
            ("低于 60", 0, 60), ("60–79", 60, 80),
            ("80–99", 80, 100), ("100 及以上", 100, .infinity)
        ]
        func zoneIndex(_ value: Double) -> Int {
            definitions.firstIndex { value >= $0.lower && value < $0.upper } ?? definitions.count - 1
        }
        var counts = [Int](repeating: 0, count: definitions.count)
        var longest = [Int](repeating: 0, count: definitions.count)
        var runZone: Int?
        var runLength = 0
        var previousDay: Date?
        for entry in daily {
            let zone = zoneIndex(entry.value)
            counts[zone] += 1
            let consecutive = previousDay.map {
                calendar.dateComponents([.day], from: $0, to: entry.day).day == 1
            } ?? false
            if consecutive && runZone == zone {
                runLength += 1
            } else {
                runZone = zone
                runLength = 1
            }
            longest[zone] = max(longest[zone], runLength)
            previousDay = entry.day
        }
        let total = daily.count
        let zones = definitions.enumerated().map { index, definition in
            Zone(label: definition.label, dayCount: counts[index],
                 share: total > 0 ? Double(counts[index]) / Double(total) : 0,
                 longestRunDays: longest[index])
        }
        let weekStart = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let week = daily.filter { $0.day >= weekStart }
        return HeartRateZoneDwell(
            windowDays: days, recordedDays: total, zones: zones,
            recentWeekRecordedDays: week.count,
            recentWeekElevatedDays: week.isEmpty ? nil
                : week.filter { $0.value >= 100 }.count)
    }
}

// MARK: - 静息心率趋势

/// 静息心率日值趋势：近 7 天与此前 7 天中位数对照、30 天个人常见范围、
/// 每周变化斜率（最小二乘，至少 10 天才给）。只描述走向，不判好坏。
public struct RestingHeartRateTrend: Sendable {
    public let recordedDays: Int
    public let latestValue: Double?
    public let latestDay: Date?
    public let recentWeekMedian: Double?
    public let recentWeekDays: Int
    public let priorWeekMedian: Double?
    public let priorWeekDays: Int
    /// 个人常见范围 P25–P75（至少 7 天才给）。
    public let typicalLow: Double?
    public let typicalHigh: Double?
    /// 每周变化（次/分/周）；至少 10 天且跨度至少 14 天才给。
    public let slopePerWeek: Double?

    public var weekDelta: Double? {
        guard let recentWeekMedian, let priorWeekMedian,
              recentWeekDays >= 3, priorWeekDays >= 3 else { return nil }
        return recentWeekMedian - priorWeekMedian
    }

    public var lineText: String {
        guard let latestValue else {
            return "最近没有可读取的静息心率。手表通常在佩戴静息时才估算，没有记录不代表异常。"
        }
        var text = String(format: "最新 %.0f 次/分（共 %d 天有记录）",
                          latestValue.rounded(), recordedDays)
        if let typicalLow, let typicalHigh {
            text += String(format: "，个人常见范围 %.0f–%.0f 次/分",
                           typicalLow.rounded(), typicalHigh.rounded())
        }
        if let delta = weekDelta, let recentWeekMedian {
            let rounded = Int(delta.rounded())
            text += String(format: "。近 7 天中位数 %.0f 次/分", recentWeekMedian.rounded())
            if rounded == 0 {
                text += "，与此前 7 天基本持平"
            } else if rounded > 0 {
                text += "，比此前 7 天高 \(rounded) 次/分"
            } else {
                text += "，比此前 7 天低 \(-rounded) 次/分"
            }
        } else {
            text += "。近两周记录不足（近 7 天 \(recentWeekDays) 天、此前 7 天 \(priorWeekDays) 天，各需至少 3 天），暂不比较周变化"
        }
        if let slopePerWeek {
            let rounded = (slopePerWeek * 10).rounded() / 10
            if abs(rounded) < 0.5 {
                text += "；近 30 天整体走势平稳"
            } else {
                text += String(format: "；近 30 天平均每周%@ %.1f 次/分",
                               rounded > 0 ? "升" : "降", abs(rounded))
            }
        }
        text += "。静息心率受睡眠、活动、咖啡因、身体状态等多因素影响，只和自己的历史比，不套外部标准判好坏。"
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current) -> RestingHeartRateTrend {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        let daily = heartDeepDaily(points, now: now, calendar: calendar)
            .filter { $0.day >= start }
        let weekStart = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let priorStart = calendar.date(byAdding: .day, value: -13, to: today) ?? today
        let recentWeek = daily.filter { $0.day >= weekStart }
        let priorWeek = daily.filter { $0.day >= priorStart && $0.day < weekStart }
        let values = daily.map(\.value).sorted()
        func percentile(_ fraction: Double) -> Double? {
            guard values.count >= 7 else { return nil }
            let rank = fraction * Double(values.count - 1)
            let lower = Int(rank.rounded(.down))
            let upper = min(lower + 1, values.count - 1)
            return values[lower] + (values[upper] - values[lower]) * (rank - Double(lower))
        }
        var slope: Double?
        if daily.count >= 10, let first = daily.first, let last = daily.last,
           last.day.timeIntervalSince(first.day) >= 14 * 86400 {
            let xs = daily.map { $0.day.timeIntervalSince(first.day) / 86400 }
            let ys = daily.map(\.value)
            let meanX = xs.reduce(0, +) / Double(xs.count)
            let meanY = ys.reduce(0, +) / Double(ys.count)
            var numerator = 0.0
            var denominator = 0.0
            for index in xs.indices {
                numerator += (xs[index] - meanX) * (ys[index] - meanY)
                denominator += (xs[index] - meanX) * (xs[index] - meanX)
            }
            if denominator > 0 { slope = numerator / denominator * 7 }
        }
        return RestingHeartRateTrend(
            recordedDays: daily.count,
            latestValue: daily.last?.value, latestDay: daily.last?.day,
            recentWeekMedian: heartDeepMedian(recentWeek.map(\.value)),
            recentWeekDays: recentWeek.count,
            priorWeekMedian: heartDeepMedian(priorWeek.map(\.value)),
            priorWeekDays: priorWeek.count,
            typicalLow: percentile(0.25), typicalHigh: percentile(0.75),
            slopePerWeek: slope)
    }
}

// MARK: - 血氧与呼吸趋势

/// 血氧、呼吸的日均趋势与最近一夜读数对照。
/// 日值是全天采样平均，不等于夜间水平；最近一夜为睡眠窗内最新样本，
/// 由调用方传入（无则明说）。不设阈值判正常与否。
public struct NightVitalsTrend: Sendable {
    public struct Metric: Sendable {
        public let name: String
        public let unit: String
        public let recordedDays: Int
        public let latestDaily: Double?
        public let medianDaily: Double?
        public let minDaily: Double?
        public let recentWeekMedian: Double?
        public let priorWeekMedian: Double?
        /// 最近一夜睡眠窗内最新样本；无睡眠窗或窗内无样本为 nil。
        public let latestNight: Double?

        public var lineText: String {
            guard let medianDaily else {
                return "\(name)：最近 30 天没有可读取的日均记录。没有记录不代表正常，只是没测或没同步。"
            }
            var text = "\(name)：30 天日均中位数 \(format(medianDaily)) \(unit)"
            if let minDaily {
                text += "，最低日均 \(format(minDaily)) \(unit)"
            }
            text += "（\(recordedDays) 天有记录）"
            if let recentWeekMedian, let priorWeekMedian {
                let delta = recentWeekMedian - priorWeekMedian
                if abs(delta) < 0.5 {
                    text += "；近 7 天与此前 7 天基本持平"
                } else {
                    text += "；近 7 天中位数比此前 7 天\(delta > 0 ? "高" : "低") \(format(abs(delta))) \(unit)"
                }
            }
            if let latestNight {
                text += "；最近一夜睡眠中最新样本 \(format(latestNight)) \(unit)"
            } else {
                text += "；最近一夜没有睡眠窗内样本"
            }
            text += "。日均是全天采样平均，不等于夜间水平；单次样本受佩戴与姿势影响，不据此判断是否缺氧或呼吸异常。"
            return text
        }

        private func format(_ value: Double) -> String {
            unit == "%" ? String(format: "%.0f", value.rounded())
                        : String(format: "%.1f", value)
        }
    }

    public let oxygen: Metric
    public let respiratory: Metric

    public static func summarize(oxygenPoints: [TrendPoint],
                                 respiratoryPoints: [TrendPoint],
                                 latestNightOxygen: Double?,
                                 latestNightRespiratory: Double?,
                                 now: Date = Date(),
                                 calendar: Calendar = .current) -> NightVitalsTrend {
        func metric(name: String, unit: String, points: [TrendPoint],
                    night: Double?) -> Metric {
            let today = calendar.startOfDay(for: now)
            let start = calendar.date(byAdding: .day, value: -29, to: today) ?? today
            let daily = heartDeepDaily(points, now: now, calendar: calendar)
                .filter { $0.day >= start }
                // 血氧在目录里可能是 0–1 小数或百分比，统一成百分比再展示。
                .map { entry -> (day: Date, value: Double) in
                    (day: entry.day,
                     value: unit == "%" && entry.value <= 1.5 ? entry.value * 100 : entry.value)
                }
            let weekStart = calendar.date(byAdding: .day, value: -6, to: today) ?? today
            let priorStart = calendar.date(byAdding: .day, value: -13, to: today) ?? today
            let recentWeek = daily.filter { $0.day >= weekStart }
            let priorWeek = daily.filter { $0.day >= priorStart && $0.day < weekStart }
            return Metric(
                name: name, unit: unit, recordedDays: daily.count,
                latestDaily: daily.last?.value,
                medianDaily: heartDeepMedian(daily.map(\.value)),
                minDaily: daily.map(\.value).min(),
                recentWeekMedian: recentWeek.count >= 3
                    ? heartDeepMedian(recentWeek.map(\.value)) : nil,
                priorWeekMedian: priorWeek.count >= 3
                    ? heartDeepMedian(priorWeek.map(\.value)) : nil,
                latestNight: night.flatMap { value -> Double? in
                    guard value.isFinite && value > 0 else { return nil }
                    return unit == "%" && value <= 1.5 ? value * 100 : value
                })
        }
        return NightVitalsTrend(
            oxygen: metric(name: "血氧", unit: "%", points: oxygenPoints,
                           night: latestNightOxygen),
            respiratory: metric(name: "呼吸频率", unit: "次/分",
                                points: respiratoryPoints,
                                night: latestNightRespiratory))
    }
}
