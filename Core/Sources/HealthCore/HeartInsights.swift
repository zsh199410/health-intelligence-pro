import Foundation

// Build 74 线A：心电与心脏页深化。
// 口径：苹果系统分类只计数、只比构成，不作医学解释、不生成诊断；
// 无记录不填零、不冒充正常；日均心率分布不是运动心率区间。

private func heartMedian(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 心电系统分类构成变化：最近一个窗口与紧邻的前一个等长窗口对照。
/// 只报条数与占比的增减，不解释分类含义。
public struct ECGClassificationChange: Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public let classification: String
        public let recentCount: Int
        public let priorCount: Int
        /// 该窗口无记录时为 nil，不填零占比。
        public let recentShare: Double?
        public let priorShare: Double?
        public var id: String { classification }
        /// 占比变化（百分点）；任一窗口无记录时为 nil，无从比较。
        public var shareDeltaPoints: Double? {
            guard let recentShare, let priorShare else { return nil }
            return (recentShare - priorShare) * 100
        }
        public var lineText: String {
            var text = "近窗口 \(recentCount) 条 · 前窗口 \(priorCount) 条"
            if let delta = shareDeltaPoints {
                let rounded = Int(delta.rounded())
                if rounded == 0 {
                    text += " · 占比基本持平"
                } else if rounded > 0 {
                    text += " · 占比升 \(rounded) 个百分点"
                } else {
                    text += " · 占比降 \(-rounded) 个百分点"
                }
            }
            return text
        }
    }

    public let windowDays: Int
    public let recentTotal: Int
    public let priorTotal: Int
    public let rows: [Row]

    public var isComparable: Bool { recentTotal > 0 && priorTotal > 0 }

    public var summaryLine: String {
        if recentTotal == 0 && priorTotal == 0 {
            return "最近 \(windowDays * 2) 天没有可读取的心电记录，构成无从比较。没有记录不代表心脏正常，只是没测或没同步。"
        }
        if priorTotal == 0 {
            return "最近 \(windowDays) 天有 \(recentTotal) 条，前 \(windowDays) 天没有记录，构成变化无从比较。"
        }
        if recentTotal == 0 {
            return "最近 \(windowDays) 天没有记录，前 \(windowDays) 天有 \(priorTotal) 条。没测不等于变好或变差。"
        }
        return "最近 \(windowDays) 天 \(recentTotal) 条，对照前 \(windowDays) 天 \(priorTotal) 条。分类是苹果系统对单次测量的标注，这里只比构成，不作诊断；条数少时占比波动大，别单看百分比。"
    }

    public static func compare(records: [ECGSummary],
                               now: Date = Date(),
                               calendar: Calendar = .current,
                               windowDays: Int = 30) -> ECGClassificationChange {
        let days = max(1, windowDays)
        let today = calendar.startOfDay(for: now)
        let recentStart = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        let priorStart = calendar.date(byAdding: .day, value: -days, to: recentStart) ?? recentStart
        var recent: [String: Int] = [:]
        var prior: [String: Int] = [:]
        for record in records where record.recordedAt <= now {
            if record.recordedAt >= recentStart {
                recent[record.classification, default: 0] += 1
            } else if record.recordedAt >= priorStart {
                prior[record.classification, default: 0] += 1
            }
        }
        let recentTotal = recent.values.reduce(0, +)
        let priorTotal = prior.values.reduce(0, +)
        let names = Set(recent.keys).union(prior.keys)
        let rows = names.map { name in
            Row(classification: name,
                recentCount: recent[name] ?? 0,
                priorCount: prior[name] ?? 0,
                recentShare: recentTotal > 0 ? Double(recent[name] ?? 0) / Double(recentTotal) : nil,
                priorShare: priorTotal > 0 ? Double(prior[name] ?? 0) / Double(priorTotal) : nil)
        }.sorted {
            if $0.recentCount != $1.recentCount { return $0.recentCount > $1.recentCount }
            if $0.priorCount != $1.priorCount { return $0.priorCount > $1.priorCount }
            return $0.classification < $1.classification
        }
        return ECGClassificationChange(windowDays: days, recentTotal: recentTotal,
                                       priorTotal: priorTotal, rows: rows)
    }
}

/// 心电测量节奏：窗口内测了几次、间隔中位数、最长空档。
/// 只描述测量行为，不评价测得够不够。
public struct ECGMeasurementCadence: Sendable {
    public let windowDays: Int
    public let count: Int
    /// 相邻两次间隔的中位数（天）；不足两条为 nil。
    public let medianIntervalDays: Double?
    public let longestGapDays: Double?
    public let daysSinceLatest: Double?

    public var lineText: String {
        guard count > 0 else {
            return "最近 \(windowDays) 天没有心电记录。"
        }
        var parts = ["最近 \(windowDays) 天测了 \(count) 次"]
        if let medianIntervalDays {
            parts.append(String(format: "间隔中位数 %.1f 天", medianIntervalDays))
        }
        if let longestGapDays, count > 1 {
            parts.append(String(format: "最长空档 %.0f 天", longestGapDays.rounded()))
        }
        if let daysSinceLatest {
            parts.append(daysSinceLatest < 1 ? "最近一次在今天"
                         : String(format: "最近一次在 %.0f 天前", daysSinceLatest.rounded()))
        }
        return parts.joined(separator: " · ") + "。"
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current,
                                 windowDays: Int = 90) -> ECGMeasurementCadence {
        let days = max(1, windowDays)
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        let dates = records.map(\.recordedAt)
            .filter { $0 >= start && $0 <= now }
            .sorted()
        var gaps: [Double] = []
        if dates.count > 1 {
            for index in 1..<dates.count {
                gaps.append(dates[index].timeIntervalSince(dates[index - 1]) / 86400)
            }
        }
        return ECGMeasurementCadence(
            windowDays: days,
            count: dates.count,
            medianIntervalDays: heartMedian(gaps),
            longestGapDays: gaps.max(),
            daysSinceLatest: dates.last.map { max(0, now.timeIntervalSince($0) / 86400) })
    }
}

/// 心电记录自带平均心率的历史：最新、中位数、范围。
/// 这是每次 30 秒测量期间的平均，只展示不解释。
public struct ECGHeartRateHistory: Sendable {
    public let windowDays: Int
    /// 窗口内带可用平均心率的条数。
    public let ratedCount: Int
    /// 窗口内缺平均心率的条数，明说不补。
    public let unratedCount: Int
    public let latestRate: Double?
    public let latestAt: Date?
    public let medianRate: Double?
    public let minRate: Double?
    public let maxRate: Double?

    public var lineText: String {
        guard let latestRate, let medianRate else {
            return "最近 \(windowDays) 天的心电记录没有可用的平均心率。"
        }
        var text = String(format: "最近一次 %.0f 次/分，窗口中位数 %.0f 次/分",
                          latestRate.rounded(), medianRate.rounded())
        if let minRate, let maxRate, ratedCount > 1 {
            text += String(format: "，范围 %.0f–%.0f 次/分", minRate.rounded(), maxRate.rounded())
        }
        text += "（共 \(ratedCount) 条带心率"
        if unratedCount > 0 { text += "，\(unratedCount) 条未提供" }
        text += "）。这是测量当下的平均，不代表全天水平。"
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current,
                                 windowDays: Int = 90) -> ECGHeartRateHistory {
        let days = max(1, windowDays)
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        let inWindow = records
            .filter { $0.recordedAt >= start && $0.recordedAt <= now }
            .sorted { $0.recordedAt > $1.recordedAt }
        let rated = inWindow.filter {
            guard let rate = $0.averageHeartRate else { return false }
            return rate.isFinite && rate > 0
        }
        let rates = rated.compactMap(\.averageHeartRate)
        return ECGHeartRateHistory(
            windowDays: days,
            ratedCount: rated.count,
            unratedCount: inWindow.count - rated.count,
            latestRate: rated.first?.averageHeartRate,
            latestAt: rated.first?.recordedAt,
            medianRate: heartMedian(rates),
            minRate: rates.min(),
            maxRate: rates.max())
    }
}

/// 日均心率分布带：按「每天的平均心率」落带数天数。
/// 明示这不是运动心率区间，也不是全天逐时分布。
public struct DailyHeartRateBands: Sendable {
    public struct Band: Equatable, Sendable, Identifiable {
        public let label: String
        public let lowerBound: Double
        public let dayCount: Int
        public let share: Double
        public var id: String { label }
        public var lineText: String {
            "\(dayCount) 天 · 占 \(Int((share * 100).rounded()))%"
        }
    }

    public let recordedDays: Int
    public let bands: [Band]
    public let medianDailyRate: Double?
    public let minDailyRate: Double?
    public let maxDailyRate: Double?
    public let latestDailyRate: Double?
    public let latestDay: Date?

    public var summaryLine: String {
        guard recordedDays > 0, let medianDailyRate else {
            return "最近没有可读取的日均心率。没有记录不代表心率正常，只是没数据。"
        }
        return String(format: "共 %d 天有记录，日均心率中位数 %.0f 次/分。按每天的平均值落带，不是运动区间，也看不出一天内的高低。",
                      recordedDays, medianDailyRate.rounded())
    }

    public static func summarize(points: [TrendPoint], now: Date = Date()) -> DailyHeartRateBands {
        let valid = points
            .filter { $0.value.isFinite && $0.value > 0 && $0.recordedAt <= now }
            .sorted { $0.recordedAt < $1.recordedAt }
        let definitions: [(label: String, lower: Double, upper: Double)] = [
            ("低于 60", 0, 60), ("60–79", 60, 80),
            ("80–99", 80, 100), ("100 及以上", 100, .infinity)
        ]
        let total = valid.count
        let bands = definitions.map { definition in
            let count = valid.filter { $0.value >= definition.lower && $0.value < definition.upper }.count
            return Band(label: definition.label, lowerBound: definition.lower,
                        dayCount: count,
                        share: total > 0 ? Double(count) / Double(total) : 0)
        }
        let values = valid.map(\.value)
        return DailyHeartRateBands(
            recordedDays: total,
            bands: bands,
            medianDailyRate: heartMedian(values),
            minDailyRate: values.min(),
            maxDailyRate: values.max(),
            latestDailyRate: valid.last?.value,
            latestDay: valid.last?.recordedAt)
    }
}

/// 运动后 1 分钟恢复心率（苹果系统记录的日值）汇总。
/// 只报最新与个人中位数对照，不套用外部阈值判好坏。
public struct HeartRateRecoverySummary: Sendable {
    public let recordedDays: Int
    public let latestValue: Double?
    public let latestDay: Date?
    public let medianValue: Double?
    public let minValue: Double?
    public let maxValue: Double?

    /// 最新值减个人中位数，带符号；数据不足为 nil。
    public var latestVsMedian: Double? {
        guard let latestValue, let medianValue, recordedDays > 1 else { return nil }
        return latestValue - medianValue
    }

    public var lineText: String {
        guard let latestValue, let medianValue else {
            return "最近没有可读取的恢复心率记录。通常要在手表上完成体能训练后系统才会记录，没有不代表恢复不好。"
        }
        var text = String(format: "最新 %.0f 次/分，个人中位数 %.0f 次/分（共 %d 天有记录）",
                          latestValue.rounded(), medianValue.rounded(), recordedDays)
        if let delta = latestVsMedian {
            let rounded = Int(delta.rounded())
            if rounded == 0 {
                text += "，与平常持平"
            } else if rounded > 0 {
                text += "，比平常高 \(rounded) 次/分"
            } else {
                text += "，比平常低 \(-rounded) 次/分"
            }
        }
        text += "。只和自己的历史比，不套外部标准判好坏；训练强度不同，数值本就会变。"
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date()) -> HeartRateRecoverySummary {
        // 恢复心率可为负（系统记录的落差），只剔非有限值与未来点，不填零。
        let valid = points
            .filter { $0.value.isFinite && $0.recordedAt <= now }
            .sorted { $0.recordedAt < $1.recordedAt }
        let values = valid.map(\.value)
        return HeartRateRecoverySummary(
            recordedDays: valid.count,
            latestValue: valid.last?.value,
            latestDay: valid.last?.recordedAt,
            medianValue: heartMedian(values),
            minValue: values.min(),
            maxValue: values.max())
    }
}
