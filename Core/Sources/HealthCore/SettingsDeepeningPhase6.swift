import Foundation

/// Build 104 线B：设置页六期纯逻辑。
/// 导出年龄分布 / 覆盖季节趋势。
/// 口径：导出只统计本机 PDF 报告导出记录时间，本机只保留最近
/// 20 次导出记录，更早导出可能已被挤掉，没有记录不等于当时
/// 没导出过；生成过文件不等于已分享、已保存到别处，更不等于
/// 完整备份。覆盖季节只看当前快照里各指标「最近一条记录」
/// 落在哪个自然季，不能倒推过去各季当时的覆盖情况：某季
/// 落的指标少，只说明很少有指标的最近记录停在那一季，不说明
/// 那一季没数据；「暂无记录」可能是未授权也可能是手表未产生
/// 数据，HealthKit 不允许 App 区分，不是授权开关清单；
/// 没有记录不等于测量正常，读取失败与无记录严格分开。
public enum SettingsDeepeningPhase6 {

    // MARK: - 导出年龄分布（本机报告导出记录）

    public struct ExportAgeDistribution: Equatable, Sendable {
        public let totalCount: Int
        /// 年龄四档次数：近 7 天（0–6）/ 7–29 天 / 30–89 天 / 90 天及以上。
        public let bucketCounts: [Int]
        /// 各档占全部导出记录比例（0–1）；无记录为全 nil。
        public let bucketShares: [Double?]
        /// 导出记录年龄中位数（天）；无记录为 nil。
        public let medianAgeDays: Double?
        /// 最近一次导出距今天数；无记录为 nil。
        public let latestAgeDays: Int?
        /// 近 30 天导出占全部比例（0–1）；无记录为 nil。
        public let recent30Share: Double?
        public let futureExcluded: Int
        public let detailLine: String
    }

    /// 把本机导出记录按距今天数细分成四档看分布：
    /// 近 7 天 / 7–29 天 / 30–89 天 / 90 天及以上，
    /// 未来记录排除单列。只陈述导出记录新不新，
    /// 不判断备份是否完整，也不说明文件是否已分享保存。
    public static func exportAgeDistribution(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportAgeDistribution {
        let valid = exportDates.filter { $0 <= now }
        let futureExcluded = exportDates.count - valid.count
        let today = calendar.startOfDay(for: now)
        let ages = valid.map {
            max(0, calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: $0),
                to: today).day ?? 0)
        }
        var buckets = [0, 0, 0, 0]
        for age in ages {
            switch age {
            case ..<7: buckets[0] += 1
            case ..<30: buckets[1] += 1
            case ..<90: buckets[2] += 1
            default: buckets[3] += 1
            }
        }
        let total = ages.count
        let shares: [Double?] = buckets.map {
            total > 0 ? Double($0) / Double(total) : nil
        }
        let medianAge = ages.isEmpty ? nil : median(ages.map(Double.init))
        let latestAge = ages.min()
        let recent30 = ages.filter { $0 < 30 }.count
        let recent30Share = total > 0
            ? Double(recent30) / Double(total) : nil

        let detail: String
        if total == 0 {
            var text = "本机还没有可用的导出记录，暂时看不了导出年龄分布。没有记录不等于没导出过"
            if futureExcluded > 0 {
                text += "；\(futureExcluded) 条记录时间在未来，未计入"
            }
            detail = text + "。"
        } else {
            var text = "本机保留的 \(total) 次导出记录里：近 7 天 \(buckets[0]) 次、7–29 天前 \(buckets[1]) 次、30–89 天前 \(buckets[2]) 次、90 天及以上前 \(buckets[3]) 次。"
            if let medianAge {
                text += "导出记录年龄中位数约 \(numberText(medianAge)) 天"
                if let recent30Share {
                    text += "，近 30 天导出的占 \(Int((recent30Share * 100).rounded()))%"
                }
                text += "。"
            }
            if let latestAge {
                text += latestAge == 0
                    ? "最近一次导出是今天。"
                    : "最近一次导出是 \(latestAge) 天前。"
            }
            text += "本机只保留最近 20 次导出记录，更早导出可能已被挤掉，没有记录不等于当时没导出过；生成过文件不说明已分享或已保存到别处，也不等于完整备份"
            if futureExcluded > 0 {
                text += "；\(futureExcluded) 条记录时间在未来，未计入"
            }
            detail = text + "。"
        }

        return ExportAgeDistribution(
            totalCount: total,
            bucketCounts: buckets,
            bucketShares: shares,
            medianAgeDays: medianAge,
            latestAgeDays: latestAge,
            recent30Share: recent30Share,
            futureExcluded: futureExcluded,
            detailLine: detail)
    }

    // MARK: - 覆盖季节趋势（指标最近记录落季）

    public struct CoverageSeason: Equatable, Sendable {
        public let label: String
        public let isCurrentSeason: Bool
        /// 最近一条记录落在本季的指标数。
        public let metricCount: Int
        /// 占全部有记录指标比例（0–1）；无有记录指标为 nil。
        public let shareOfRecorded: Double?
        public let lineText: String
    }

    public struct CoverageSeasonalTrend: Equatable, Sendable {
        /// 最近五个自然季（旧到新）。
        public let seasons: [CoverageSeason]
        public let totalCount: Int
        public let recordedCount: Int
        /// 最近记录早于五季窗口或时间在未来的有记录指标数。
        public let outsideWindowCount: Int
        public let noRecordCount: Int
        public let readFailedCount: Int
        public let summaryLine: String
    }

    /// 最近五个自然季（春 3–5 / 夏 6–8 / 秋 9–11 / 冬 12–2 月，
    /// 冬季以起始 12 月年份命名，与五期同口径）里，
    /// 各指标最近一条记录分别落在哪一季。
    /// 这是当前快照的落季分布，不能倒推过去各季当时的覆盖情况；
    /// 本季未过完，落季数还会随新记录增加，不能与整季直接比。
    public static func coverageSeasonalTrend(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageSeasonalTrend {
        let today = calendar.startOfDay(for: now)
        let month = calendar.component(.month, from: today)
        let year = calendar.component(.year, from: today)
        let seasonStartMonth: Int
        let seasonStartYear: Int
        switch month {
        case 12: seasonStartMonth = 12; seasonStartYear = year
        case 1, 2: seasonStartMonth = 12; seasonStartYear = year - 1
        case 3, 4, 5: seasonStartMonth = 3; seasonStartYear = year
        case 6, 7, 8: seasonStartMonth = 6; seasonStartYear = year
        default: seasonStartMonth = 9; seasonStartYear = year
        }
        guard let currentStart = calendar.date(from: DateComponents(
            year: seasonStartYear, month: seasonStartMonth, day: 1)) else {
            return CoverageSeasonalTrend(
                seasons: [], totalCount: coverage.totalCount,
                recordedCount: coverage.recordedCount,
                outsideWindowCount: 0,
                noRecordCount: coverage.noRecordCount,
                readFailedCount: coverage.readFailedCount,
                summaryLine: "季节窗口计算失败，先不判断")
        }

        func seasonName(startMonth: Int) -> String {
            switch startMonth {
            case 12: return "冬（12–2月）"
            case 3: return "春（3–5月）"
            case 6: return "夏（6–8月）"
            default: return "秋（9–11月）"
            }
        }

        let recordedDates: [Date] = coverage.entries.compactMap { entry in
            guard case .recorded = entry.status else { return nil }
            return entry.recordedAt
        }
        let recordedCount = recordedDates.count

        var countedInWindow = 0
        let seasons: [CoverageSeason] = (0...4).reversed().map { seasonsAgo in
            let start = calendar.date(byAdding: .month, value: -3 * seasonsAgo,
                                      to: currentStart) ?? currentStart
            let end = calendar.date(byAdding: .month, value: 3, to: start) ?? start
            let isCurrent = seasonsAgo == 0
            let count = recordedDates.filter {
                $0 >= start && $0 < end && $0 <= now
            }.count
            countedInWindow += count
            let share = recordedCount > 0
                ? Double(count) / Double(recordedCount) : nil
            let startYear = calendar.component(.year, from: start)
            let startMonth = calendar.component(.month, from: start)
            let label = "\(startYear)年\(seasonName(startMonth: startMonth))"
            let line: String
            if count == 0 {
                line = "\(label)\(isCurrent ? "（本季至今）" : "")：没有指标的最近记录停在这一季"
            } else {
                let percent = Int(((share ?? 0) * 100).rounded())
                line = "\(label)\(isCurrent ? "（本季至今）" : "")：\(count) 项指标的最近记录停在这一季，占有记录指标的 \(percent)%"
            }
            return CoverageSeason(label: label, isCurrentSeason: isCurrent,
                                  metricCount: count,
                                  shareOfRecorded: share,
                                  lineText: line)
        }
        let outsideWindowCount = recordedCount - countedInWindow

        var summary: String
        if coverage.totalCount == 0 {
            summary = "指标目录为空，暂时没有可统计的覆盖季节分布。"
        } else if recordedCount == 0 {
            summary = "\(coverage.totalCount) 项指标目前都没有可用的最近记录，看不了落季分布。没有记录不等于测量正常。"
        } else {
            summary = "\(coverage.totalCount) 项指标里 \(recordedCount) 项有记录"
            if let current = seasons.last {
                summary += "，其中 \(current.metricCount) 项的最近记录停在本季"
            }
            if outsideWindowCount > 0 {
                summary += "，\(outsideWindowCount) 项的最近记录早于这五季窗口"
            }
            if coverage.noRecordCount > 0 {
                summary += "，另有 \(coverage.noRecordCount) 项暂无记录"
            }
            if coverage.readFailedCount > 0 {
                summary += "，\(coverage.readFailedCount) 项本轮读取失败"
            }
            summary += "。这里看的是当前快照里最近记录落在哪一季，不能倒推过去各季当时的覆盖情况；本季未过完，落季数还会随新记录增加，不能与整季直接比；「暂无记录」可能是未授权读取，也可能是手表未产生该项数据，系统不允许 App 区分，所以这里不是授权开关清单；没有记录不等于测量正常。"
        }

        return CoverageSeasonalTrend(
            seasons: seasons,
            totalCount: coverage.totalCount,
            recordedCount: recordedCount,
            outsideWindowCount: outsideWindowCount,
            noRecordCount: coverage.noRecordCount,
            readFailedCount: coverage.readFailedCount,
            summaryLine: summary)
    }

    // MARK: - 工具

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    /// 整数不带小数点，非整数保留一位小数。
    private static func numberText(_ value: Double) -> String {
        if value == value.rounded() { return "\(Int(value))" }
        return String(format: "%.1f", value)
    }
}
