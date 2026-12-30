import Foundation

/// Build 78 线B：报告页深化纯逻辑。
/// 月报趋势对比（近 30 个完整日 vs 再往前 30 个完整日）/ 报告完整度清单 /
/// 导出前检查。口径：今天未走完不进对比窗；无记录日不按零进分母；
/// 每段记录天数不足只明说、不下结论；缺失不等于正常，读取失败不等于
/// 没有记录；只提示变化方向，不判断好坏、不作诊断、无合成总分。
public enum ReportDeepening {

    // MARK: - 月报趋势对比

    public struct TrendComparison: Identifiable, Equatable, Sendable {
        public let title: String
        /// 近 30 个完整日有记录天数（把脉为次数）。
        public let recentDays: Int
        /// 再往前 30 个完整日有记录天数（把脉为次数）。
        public let previousDays: Int
        public let recentValue: Double?
        public let previousValue: Double?
        /// 前段为零或记录不足时为 nil，不硬算增幅。
        public let percentChange: Double?
        public let sufficient: Bool
        public let detailLine: String
        public var id: String { title }
    }

    public static let monthlyTrendNote =
        "对比窗为完整日（不含今天）；无记录日不按零计算。只提示变化，不判断好坏。"

    /// 每段至少需要的有记录天数，少于此不下对比结论。
    public static let minimumDaysPerWindow = 7

    private enum DailyAggregation { case maximum, median }
    private enum SummaryStatistic { case mean, median }

    public static func monthlyComparisons(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> [TrendComparison] {
        let todayStart = calendar.startOfDay(for: now)
        let recentStart = calendar.date(byAdding: .day, value: -30, to: todayStart) ?? todayStart
        let previousStart = calendar.date(byAdding: .day, value: -60, to: todayStart) ?? recentStart

        func dailyValues(_ values: [WeeklyHealthSummary.DayValue],
                         aggregation: DailyAggregation)
            -> (recent: [Double], previous: [Double]) {
            var byDay: [Date: [Double]] = [:]
            for value in values where value.value.isFinite && value.value > 0 {
                let day = calendar.startOfDay(for: value.date)
                guard day >= previousStart && day < todayStart else { continue }
                byDay[day, default: []].append(value.value)
            }
            var recent: [Double] = []
            var previous: [Double] = []
            for (day, dayValues) in byDay {
                let daily: Double?
                switch aggregation {
                case .maximum: daily = dayValues.max()
                case .median: daily = median(dayValues)
                }
                guard let daily else { continue }
                if day >= recentStart { recent.append(daily) } else { previous.append(daily) }
            }
            return (recent, previous)
        }

        func compare(title: String, unit: String, digits: Int,
                     values: [WeeklyHealthSummary.DayValue],
                     aggregation: DailyAggregation,
                     statistic: SummaryStatistic) -> TrendComparison {
            let windows = dailyValues(values, aggregation: aggregation)
            let recentDays = windows.recent.count
            let previousDays = windows.previous.count
            guard recentDays >= minimumDaysPerWindow,
                  previousDays >= minimumDaysPerWindow else {
                return TrendComparison(
                    title: title, recentDays: recentDays, previousDays: previousDays,
                    recentValue: nil, previousValue: nil, percentChange: nil,
                    sufficient: false,
                    detailLine: "近30天有记录 \(recentDays) 天、前30天 \(previousDays) 天，"
                        + "每段至少 \(minimumDaysPerWindow) 天才对比，先不下结论。")
            }
            let recent = summarize(windows.recent, statistic)
            let previous = summarize(windows.previous, statistic)
            guard let recent, let previous, previous > 0 else {
                return TrendComparison(
                    title: title, recentDays: recentDays, previousDays: previousDays,
                    recentValue: recent, previousValue: previous, percentChange: nil,
                    sufficient: false,
                    detailLine: "记录不可用，暂不对比。")
            }
            let percent = (recent - previous) / previous * 100
            let direction: String
            if percent >= 3 {
                direction = "较前30天上升"
            } else if percent <= -3 {
                direction = "较前30天下降"
            } else {
                direction = "与前30天基本平稳"
            }
            let signed = (percent > 0 ? "+" : "") + fmt(percent, 1) + "%"
            return TrendComparison(
                title: title, recentDays: recentDays, previousDays: previousDays,
                recentValue: recent, previousValue: previous,
                percentChange: percent, sufficient: true,
                detailLine: "近30天约 \(fmt(recent, digits)) \(unit)（\(recentDays) 天），"
                    + "前30天约 \(fmt(previous, digits)) \(unit)（\(previousDays) 天），"
                    + "\(signed)，\(direction)；只提示变化，不判断好坏。")
        }

        var comparisons = [
            compare(title: "主睡眠", unit: "小时", digits: 1,
                    values: inputs.sleepHours, aggregation: .median, statistic: .mean),
            compare(title: "步数", unit: "步", digits: 0,
                    values: inputs.steps, aggregation: .maximum, statistic: .mean),
            compare(title: "静息心率", unit: "次/分", digits: 0,
                    values: inputs.restingHeartRate, aggregation: .median, statistic: .median),
            compare(title: "HRV SDNN", unit: "毫秒", digits: 0,
                    values: inputs.hrvSDNN, aggregation: .median, statistic: .median),
        ]

        // 把脉次数：前段为零时不算增幅，只报次数。
        let recentSessions = inputs.pulseSessions.filter {
            $0.date >= recentStart && $0.date < todayStart
        }.count
        let previousSessions = inputs.pulseSessions.filter {
            $0.date >= previousStart && $0.date < recentStart
        }.count
        let pulseDetail: String
        let pulsePercent: Double?
        let pulseSufficient: Bool
        if recentSessions == 0 && previousSessions == 0 {
            pulseDetail = "近60天还没有把脉记录，测几次后这里会对比次数。"
            pulsePercent = nil
            pulseSufficient = false
        } else if previousSessions == 0 {
            pulseDetail = "近30天把脉 \(recentSessions) 次，前30天无记录，不算增幅。"
            pulsePercent = nil
            pulseSufficient = true
        } else {
            let percent = Double(recentSessions - previousSessions)
                / Double(previousSessions) * 100
            let signed = (percent > 0 ? "+" : "") + fmt(percent, 1) + "%"
            pulseDetail = "近30天把脉 \(recentSessions) 次，前30天 \(previousSessions) 次（\(signed)）。"
            pulsePercent = percent
            pulseSufficient = true
        }
        comparisons.append(TrendComparison(
            title: "把脉次数", recentDays: recentSessions,
            previousDays: previousSessions,
            recentValue: Double(recentSessions),
            previousValue: Double(previousSessions),
            percentChange: pulsePercent, sufficient: pulseSufficient,
            detailLine: pulseDetail))
        return comparisons
    }

    // MARK: - 报告完整度清单

    public enum SectionStatus: Equatable, Sendable {
        case ready, partial, missing, failed
        public var label: String {
            switch self {
            case .ready: return "已齐"
            case .partial: return "部分缺失"
            case .missing: return "暂无"
            case .failed: return "读取失败"
            }
        }
    }

    public struct CompletenessItem: Identifiable, Equatable, Sendable {
        public let title: String
        public let status: SectionStatus
        public let detail: String
        public var id: String { title }
        public var line: String { "\(title)：\(status.label) · \(detail)" }
    }

    public struct CompletenessInputs: Equatable, Sendable {
        public var periodReady: Bool
        public var periodRowsTotal: Int
        public var periodRowsWithData: Int
        public var weeklyMissing: [String]
        public var monthlyMissing: [String]
        public var trendSufficient: Int
        public var trendTotal: Int
        public var snapshotWithData: Int
        public var snapshotTotal: Int
        public var failedMetricCount: Int
        public var insightCount: Int
        public var pulseSessions30: Int

        public init(periodReady: Bool, periodRowsTotal: Int, periodRowsWithData: Int,
                    weeklyMissing: [String], monthlyMissing: [String],
                    trendSufficient: Int, trendTotal: Int,
                    snapshotWithData: Int, snapshotTotal: Int,
                    failedMetricCount: Int, insightCount: Int,
                    pulseSessions30: Int) {
            self.periodReady = periodReady
            self.periodRowsTotal = periodRowsTotal
            self.periodRowsWithData = periodRowsWithData
            self.weeklyMissing = weeklyMissing
            self.monthlyMissing = monthlyMissing
            self.trendSufficient = trendSufficient
            self.trendTotal = trendTotal
            self.snapshotWithData = snapshotWithData
            self.snapshotTotal = snapshotTotal
            self.failedMetricCount = failedMetricCount
            self.insightCount = insightCount
            self.pulseSessions30 = pulseSessions30
        }
    }

    public static func completeness(_ inputs: CompletenessInputs) -> [CompletenessItem] {
        var items: [CompletenessItem] = []

        if !inputs.periodReady {
            items.append(.init(title: "时段报告", status: .missing,
                               detail: "读取中，读完才能导出"))
        } else if inputs.periodRowsWithData >= inputs.periodRowsTotal,
                  inputs.periodRowsTotal > 0 {
            items.append(.init(title: "时段报告", status: .ready,
                               detail: "\(inputs.periodRowsTotal) 项均有记录"))
        } else if inputs.periodRowsWithData > 0 {
            items.append(.init(title: "时段报告", status: .partial,
                               detail: "\(inputs.periodRowsTotal) 项中 "
                                   + "\(inputs.periodRowsWithData) 项有记录，缺失逐项列明"))
        } else {
            items.append(.init(title: "时段报告", status: .missing,
                               detail: "\(inputs.periodRowsTotal) 项均暂无可读取记录"))
        }

        items.append(summaryItem(title: "周报小结（近7天）", missing: inputs.weeklyMissing))
        items.append(summaryItem(title: "月报小结（近30天）", missing: inputs.monthlyMissing))

        if inputs.trendTotal > 0 && inputs.trendSufficient >= inputs.trendTotal {
            items.append(.init(title: "月报趋势对比", status: .ready,
                               detail: "\(inputs.trendTotal) 项均可对比"))
        } else if inputs.trendSufficient > 0 {
            items.append(.init(title: "月报趋势对比", status: .partial,
                               detail: "\(inputs.trendTotal) 项中 "
                                   + "\(inputs.trendSufficient) 项记录够对比，其余先不下结论"))
        } else {
            items.append(.init(title: "月报趋势对比", status: .missing,
                               detail: "记录天数还不够对比，先不下结论"))
        }

        if inputs.failedMetricCount > 0 {
            items.append(.init(title: "最近记录快照", status: .failed,
                               detail: "\(inputs.snapshotTotal) 项指标中 "
                                   + "\(inputs.snapshotWithData) 项有记录，"
                                   + "\(inputs.failedMetricCount) 项读取失败（不等于没有记录）"))
        } else if inputs.snapshotTotal > 0,
                  inputs.snapshotWithData >= inputs.snapshotTotal {
            items.append(.init(title: "最近记录快照", status: .ready,
                               detail: "\(inputs.snapshotTotal) 项指标均有记录"))
        } else if inputs.snapshotWithData > 0 {
            items.append(.init(title: "最近记录快照", status: .partial,
                               detail: "\(inputs.snapshotTotal) 项指标中 "
                                   + "\(inputs.snapshotWithData) 项有记录"))
        } else {
            items.append(.init(title: "最近记录快照", status: .missing,
                               detail: "暂无可读取记录"))
        }

        items.append(.init(
            title: "本地规则解读",
            status: inputs.insightCount > 0 ? .ready : .missing,
            detail: inputs.insightCount > 0
                ? "\(inputs.insightCount) 条" : "暂无观察，不输出健康分数"))
        items.append(.init(
            title: "把脉记录（近30天）",
            status: inputs.pulseSessions30 > 0 ? .ready : .missing,
            detail: inputs.pulseSessions30 > 0
                ? "\(inputs.pulseSessions30) 次" : "暂无把脉记录"))
        return items
    }

    private static func summaryItem(title: String, missing: [String]) -> CompletenessItem {
        if missing.isEmpty {
            return .init(title: title, status: .ready, detail: "各项均有记录")
        }
        return .init(title: title, status: .partial,
                     detail: "数据不足未纳入：" + missing.joined(separator: "、"))
    }

    public static func completenessSummary(_ items: [CompletenessItem]) -> String {
        let ready = items.filter { $0.status == .ready }.count
        let partial = items.filter { $0.status == .partial }.count
        let missing = items.filter { $0.status == .missing }.count
        let failed = items.filter { $0.status == .failed }.count
        var parts = ["\(items.count) 个部分：\(ready) 已齐"]
        if partial > 0 { parts.append("\(partial) 部分缺失") }
        if missing > 0 { parts.append("\(missing) 暂无") }
        if failed > 0 { parts.append("\(failed) 读取失败") }
        return parts.joined(separator: "、") + "。缺失不等于正常。"
    }

    // MARK: - 导出前检查

    public struct PreExportInputs: Equatable, Sendable {
        public var periodReady: Bool
        public var periodMatchesSelection: Bool
        public var failedMetricCount: Int
        /// 周报与月报去重后的数据不足项目数。
        public var missingItemCount: Int
        public var lastRefreshedAt: Date?
        public var now: Date

        public init(periodReady: Bool, periodMatchesSelection: Bool,
                    failedMetricCount: Int, missingItemCount: Int,
                    lastRefreshedAt: Date?, now: Date) {
            self.periodReady = periodReady
            self.periodMatchesSelection = periodMatchesSelection
            self.failedMetricCount = failedMetricCount
            self.missingItemCount = missingItemCount
            self.lastRefreshedAt = lastRefreshedAt
            self.now = now
        }
    }

    public struct PreExportCheck: Equatable, Sendable {
        public let canExport: Bool
        public let blockingReasons: [String]
        public let warnings: [String]
        public var lines: [String] {
            var lines: [String] = []
            if canExport {
                lines.append("通过：时段报告已就绪，可以生成本地 PDF。")
            }
            lines += blockingReasons.map { "暂不能导出：" + $0 }
            lines += warnings.map { "需注意：" + $0 }
            if canExport && warnings.isEmpty {
                lines.append("无缺失与读取失败提醒。")
            }
            return lines
        }
    }

    /// 数据超过此时长未刷新，导出前提醒先刷新（不阻塞）。
    public static let staleRefreshHours: Double = 24

    public static func preExportCheck(_ inputs: PreExportInputs) -> PreExportCheck {
        var blocking: [String] = []
        var warnings: [String] = []
        if !inputs.periodReady {
            blocking.append("时段报告还在读取，读完才能导出。")
        } else if !inputs.periodMatchesSelection {
            blocking.append("时段报告与当前所选时段不一致，请等新时段读完。")
        }
        if inputs.failedMetricCount > 0 {
            warnings.append("\(inputs.failedMetricCount) 项指标读取失败，"
                + "PDF 中会如实标注，不等于没有记录。")
        }
        if inputs.missingItemCount > 0 {
            warnings.append("周报/月报有 \(inputs.missingItemCount) 项数据不足未纳入，"
                + "缺失不等于正常。")
        }
        if let refreshed = inputs.lastRefreshedAt {
            let ageHours = inputs.now.timeIntervalSince(refreshed) / 3600
            if ageHours < 0 {
                warnings.append("读取时间晚于当前时间，请刷新后再导出核对。")
            } else if ageHours > staleRefreshHours {
                warnings.append("数据已超过 \(Int(staleRefreshHours)) 小时未刷新，"
                    + "建议先刷新再导出。")
            }
        } else {
            warnings.append("还没有成功刷新记录，建议先刷新再导出。")
        }
        return PreExportCheck(canExport: blocking.isEmpty,
                              blockingReasons: blocking, warnings: warnings)
    }

    // MARK: - 工具

    private static func summarize(_ values: [Double],
                                  _ statistic: SummaryStatistic) -> Double? {
        guard !values.isEmpty else { return nil }
        switch statistic {
        case .mean: return values.reduce(0, +) / Double(values.count)
        case .median: return median(values)
        }
    }

    private static func median(_ values: [Double]) -> Double? {
        let sorted = values.filter(\.isFinite).sorted()
        guard !sorted.isEmpty else { return nil }
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[mid] }
        return (sorted[mid - 1] + sorted[mid]) / 2
    }

    private static func fmt(_ value: Double, _ digits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}
