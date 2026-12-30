import Foundation

// Build 87 线B：心电三期（心电心率分布、测量间隔规律）。
// 口径：心率是每次测量当下的平均，只数分布、不判断快慢好坏、不作诊断；
// 间隔只描述测量节奏，不评价该不该测；无记录/缺心率明说，不填零、不冒充正常。

private func ecgPhase3Percentile(_ sorted: [Double], _ fraction: Double) -> Double? {
    guard !sorted.isEmpty else { return nil }
    if sorted.count == 1 { return sorted[0] }
    let position = fraction * Double(sorted.count - 1)
    let lower = Int(position.rounded(.down))
    let upper = min(lower + 1, sorted.count - 1)
    let weight = position - Double(lower)
    return sorted[lower] * (1 - weight) + sorted[upper] * weight
}

/// 心电心率分布：窗口内每次测量的平均心率落带计数。
/// 带宽只是计数刻度，不代表正常/异常区间。
public struct ECGHeartRateDistribution: Sendable {
    public struct Band: Equatable, Sendable, Identifiable {
        public let label: String
        public let count: Int
        /// 带心率条数为零时为 nil，不填零占比。
        public let share: Double?
        public var id: String { label }

        public var lineText: String {
            guard count > 0, let share else { return "0 条" }
            return String(format: "%d 条 · 占 %.0f%%", count, share * 100)
        }
    }

    public let windowDays: Int
    public let ratedCount: Int
    public let unratedCount: Int
    public let bands: [Band]
    public let medianRate: Double?
    /// 中间一半范围（P25–P75）；带心率不足 5 条时为 nil，不硬算。
    public let p25Rate: Double?
    public let p75Rate: Double?
    public let modalBand: Band?

    public var summaryLine: String {
        guard ratedCount > 0, let medianRate else {
            if unratedCount > 0 {
                return "最近 \(windowDays) 天的心电记录没有可用的平均心率，分布无从统计。没有心率不代表心脏正常，只是记录未提供。"
            }
            return "最近 \(windowDays) 天没有心电记录，分布无从统计。没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = [String(format: "共 %d 条带心率，中位数 %.0f 次/分",
                            ratedCount, medianRate.rounded())]
        if let p25Rate, let p75Rate {
            parts.append(String(format: "中间一半落在 %.0f–%.0f 次/分",
                                p25Rate.rounded(), p75Rate.rounded()))
        } else {
            parts.append("带心率的还不到 5 条，先只数分布、不给中间范围")
        }
        if let modalBand, let share = modalBand.share {
            parts.append(String(format: "最集中在 %@ 次/分（%d 条，占 %.0f%%）",
                                modalBand.label, modalBand.count, share * 100))
        }
        if unratedCount > 0 {
            parts.append("\(unratedCount) 条未提供心率，未计入")
        }
        return parts.joined(separator: " · ")
            + "。这是每次测量当下的平均，只数分布、不判断快慢好坏。"
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current,
                                 windowDays: Int = 90) -> ECGHeartRateDistribution {
        let days = max(1, windowDays)
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        let inWindow = records.filter { $0.recordedAt >= start && $0.recordedAt <= now }
        let rates = inWindow.compactMap { record -> Double? in
            guard let rate = record.averageHeartRate,
                  rate.isFinite, rate > 0 else { return nil }
            return rate
        }.sorted()
        let edges: [(label: String, lower: Double, upper: Double)] = [
            ("50 以下", 0, 50),
            ("50–59", 50, 60),
            ("60–69", 60, 70),
            ("70–79", 70, 80),
            ("80–89", 80, 90),
            ("90–99", 90, 100),
            ("100 及以上", 100, .infinity),
        ]
        let bands = edges.map { edge in
            let count = rates.filter { $0 >= edge.lower && $0 < edge.upper }.count
            return Band(label: edge.label,
                        count: count,
                        share: rates.isEmpty ? nil
                            : Double(count) / Double(rates.count))
        }
        let enough = rates.count >= 5
        return ECGHeartRateDistribution(
            windowDays: days,
            ratedCount: rates.count,
            unratedCount: inWindow.count - rates.count,
            bands: bands,
            medianRate: ecgPhase3Percentile(rates, 0.5),
            p25Rate: enough ? ecgPhase3Percentile(rates, 0.25) : nil,
            p75Rate: enough ? ecgPhase3Percentile(rates, 0.75) : nil,
            modalBand: bands.filter { $0.count > 0 }
                .max { $0.count < $1.count })
    }
}

/// 测量间隔规律：相邻两次测量的间隔分布与规整程度。
/// 只描述节奏；有不适请及时就医，不要等测量节奏。
public struct ECGIntervalRegularity: Sendable {
    public struct Bucket: Equatable, Sendable, Identifiable {
        public let label: String
        public let count: Int
        public var id: String { label }
        public var lineText: String { "\(count) 个" }
    }

    public let windowDays: Int
    public let count: Int
    public let gapCount: Int
    public let medianGapDays: Double?
    public let buckets: [Bucket]
    /// 较规律 / 有波动 / 较分散；间隔不足 4 个或中位数不足 1 天时为 nil。
    public let regularityText: String?
    /// 距最近一次测量的天数；无记录为 nil。
    public let currentGapDays: Double?

    public var summaryLine: String {
        guard count > 0 else {
            return "最近 \(windowDays) 天没有心电记录，间隔无从统计。没有记录不代表心脏正常，只是没测或没同步。"
        }
        guard gapCount > 0, let medianGapDays else {
            return "最近 \(windowDays) 天只有 \(count) 条记录，还没有间隔可看。"
        }
        var parts: [String] = []
        if medianGapDays < 1 {
            parts.append("间隔中位数不足 1 天，多为同日或隔日测量")
        } else {
            parts.append(String(format: "间隔中位数 %.1f 天", medianGapDays))
        }
        if let regularityText {
            parts.append("节奏\(regularityText)")
        } else if gapCount < 4 {
            parts.append("间隔还太少（\(gapCount) 个），先不判断规不规律")
        }
        if let currentGapDays {
            if currentGapDays < 1 {
                parts.append("最近一次在今天")
            } else if gapCount >= 4, medianGapDays >= 1 {
                let ratio = currentGapDays / medianGapDays
                if ratio < 0.8 {
                    parts.append(String(format: "距上次 %.0f 天，还没到平时间隔",
                                        currentGapDays.rounded()))
                } else if ratio <= 1.5 {
                    parts.append(String(format: "距上次 %.0f 天，接近平时间隔",
                                        currentGapDays.rounded()))
                } else {
                    parts.append(String(format: "距上次 %.0f 天，已超过平时间隔约 %.1f 倍",
                                        currentGapDays.rounded(), ratio))
                }
            } else {
                parts.append(String(format: "距上次 %.0f 天", currentGapDays.rounded()))
            }
        }
        return parts.joined(separator: " · ")
            + "。间隔只描述测量节奏，不评价该不该测；有不适请及时就医，不要等测量节奏。"
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current,
                                 windowDays: Int = 90) -> ECGIntervalRegularity {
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
        let sortedGaps = gaps.sorted()
        let median = ecgPhase3Percentile(sortedGaps, 0.5)
        var regularity: String?
        if gaps.count >= 4, let median, median >= 1,
           let p25 = ecgPhase3Percentile(sortedGaps, 0.25),
           let p75 = ecgPhase3Percentile(sortedGaps, 0.75) {
            let ratio = (p75 - p25) / median
            regularity = ratio <= 0.5 ? "较规律" : (ratio <= 1.0 ? "有波动" : "较分散")
        }
        let edges: [(label: String, lower: Double, upper: Double)] = [
            ("同日（不足 1 天）", 0, 1),
            ("1–3 天", 1, 4),
            ("4–7 天", 4, 8),
            ("8–14 天", 8, 15),
            ("15 天及以上", 15, .infinity),
        ]
        let buckets = edges.map { edge in
            Bucket(label: edge.label,
                   count: gaps.filter { $0 >= edge.lower && $0 < edge.upper }.count)
        }
        return ECGIntervalRegularity(
            windowDays: days,
            count: dates.count,
            gapCount: gaps.count,
            medianGapDays: median,
            buckets: buckets,
            regularityText: regularity,
            currentGapDays: dates.last.map { max(0, now.timeIntervalSince($0) / 86400) })
    }
}
