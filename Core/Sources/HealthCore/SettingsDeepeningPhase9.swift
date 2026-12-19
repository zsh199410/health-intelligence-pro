import Foundation

/// Build 119 线B：设置页九期纯逻辑。
/// 导出季度 / 覆盖季度。
/// 口径：3 个完整自然季度 + 本季度至今，本季度未过完
/// 不与整季直接比，逐季拆季内首月/次月/末月。
/// 导出只统计本机 PDF 报告导出记录时间，本机只保留
/// 最近 20 次导出记录，季度窗口更长、更早导出更可能
/// 已被挤掉，没有记录不等于当时没导出过；生成过文件
/// 不等于已分享、已保存到别处，更不等于完整备份。
/// 覆盖季度只看当前快照里各指标「最近一条记录」落在
/// 哪个自然季度，不能倒推过去各季当时的覆盖情况：
/// 某季落的指标少，只说明很少有指标的最近记录停在
/// 那一季，不说明那一季没数据；「暂无记录」可能是
/// 未授权也可能是手表未产生数据，HealthKit 不允许
/// App 区分，不是授权开关清单；没有记录不等于测量
/// 正常，读取失败与无记录严格分开。
public enum SettingsDeepeningPhase9 {

    // MARK: - 季窗口（自然季度）

    private static func quarterStarts(now: Date,
                                      calendar: Calendar) -> [Date] {
        let parts = calendar.dateComponents([.year, .month], from: now)
        let quarterFirstMonth = ((parts.month ?? 1) - 1) / 3 * 3 + 1
        let currentStart = calendar.date(
            from: DateComponents(year: parts.year,
                                 month: quarterFirstMonth, day: 1))
            ?? calendar.startOfDay(for: now)
        return (0...3).compactMap {
            calendar.date(byAdding: .month, value: ($0 - 3) * 3,
                          to: currentStart)
        }
    }

    private static func quarterLabel(start: Date, isCurrent: Bool,
                                     calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month], from: start)
        let quarter = ((parts.month ?? 1) - 1) / 3 + 1
        let base = "\(parts.year ?? 0)年第\(quarter)季度"
        return isCurrent ? "本季度至今（\(base)）" : base
    }

    /// 季内首月/次月/末月落点计数（offset 0/1/2）。
    private static func monthSplit(dates: [Date], start: Date,
                                   calendar: Calendar) -> [Int] {
        var split = [0, 0, 0]
        for date in dates {
            let offset = calendar.dateComponents(
                [.month], from: start,
                to: calendar.startOfDay(for: date)).month ?? 0
            if (0..<3).contains(offset) { split[offset] += 1 }
        }
        return split
    }

    private static func totalDays(quarterStart: Date,
                                  calendar: Calendar) -> Int {
        (0..<3).reduce(0) { sum, offset in
            guard let monthStart = calendar.date(
                byAdding: .month, value: offset, to: quarterStart)
            else { return sum }
            return sum + (calendar.range(of: .day, in: .month,
                                         for: monthStart)?.count ?? 30)
        }
    }

    // MARK: - 导出季度（本机报告导出记录）

    public struct ExportQuarterRow: Equatable, Sendable {
        public let quarterStart: Date
        public let label: String
        public let isCurrentQuarter: Bool
        public let exportCount: Int
        /// 有导出的天数（同日多次只算一天）。
        public let exportDays: Int
        /// 季内首月/次月/末月有导出的天数。
        public let monthExportDays: [Int]
        public let lineText: String
    }

    public struct ExportQuarterlyCalendar: Equatable, Sendable {
        /// 3 个完整自然季度 + 本季度至今（旧到新）。
        public let quarters: [ExportQuarterRow]
        public let futureExcluded: Int
        /// 4 个季度窗口之外的有效导出记录条数。
        public let outsideWindow: Int
        public let summaryLine: String
    }

    /// 把本机导出记录按自然季度看次数与导出天数，
    /// 最近一个完整季度与上一个完整季度比导出天数占
    /// 该季总天数比例（两边导出天数各满 2 天才比，
    /// 导出本就稀疏且本机只保留最近 20 次）。
    /// 只陈述导出节奏，不判断备份是否完整，
    /// 也不说明文件是否已分享保存。
    public static func exportQuarterlyCalendar(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportQuarterlyCalendar {
        let valid = exportDates.filter { $0 <= now }
        let futureExcluded = exportDates.count - valid.count
        let starts = quarterStarts(now: now, calendar: calendar)
        let windowStart = starts.first ?? calendar.startOfDay(for: now)
        let outsideWindow = valid.filter { $0 < windowStart }.count

        let quarters: [ExportQuarterRow] = starts.enumerated().map {
            index, start in
            let end = calendar.date(byAdding: .month, value: 3,
                                    to: start) ?? start
            let isCurrent = index == starts.count - 1
            let inQuarter = valid.filter { $0 >= start && $0 < end }
            let days = Set(inQuarter.map { calendar.startOfDay(for: $0) })
            let monthDays = monthSplit(dates: Array(days), start: start,
                                       calendar: calendar)
            let label = quarterLabel(start: start, isCurrent: isCurrent,
                                     calendar: calendar)
            let line = inQuarter.isEmpty
                ? "\(label)：没有导出记录"
                : "\(label)：导出 \(inQuarter.count) 次、记了 \(days.count) 天（首月 \(monthDays[0]) 天、次月 \(monthDays[1]) 天、末月 \(monthDays[2]) 天）"
            return ExportQuarterRow(quarterStart: start, label: label,
                                    isCurrentQuarter: isCurrent,
                                    exportCount: inQuarter.count,
                                    exportDays: days.count,
                                    monthExportDays: monthDays,
                                    lineText: line)
        }

        let complete = Array(quarters.dropLast())
        let recent = complete.last
        let prior = complete.dropLast().last
        var summary = "导出按季度看："
        if valid.isEmpty {
            summary += "本机还没有可用的导出记录。没有记录不等于没导出过。"
        } else if let recent, let prior,
                  recent.exportDays >= 2, prior.exportDays >= 2 {
            let recentShare = Double(recent.exportDays)
                / Double(totalDays(quarterStart: recent.quarterStart,
                                   calendar: calendar)) * 100
            let priorShare = Double(prior.exportDays)
                / Double(totalDays(quarterStart: prior.quarterStart,
                                   calendar: calendar)) * 100
            let diffPoints = recentShare - priorShare
            if abs(diffPoints) < 5 {
                summary += "最近一个完整季度与上一个完整季度比，导出天数占比基本接近。"
            } else {
                let direction = diffPoints > 0 ? "高" : "低"
                summary += "最近一个完整季度与上一个完整季度比，导出天数占比\(direction)约 \(Int(abs(diffPoints).rounded())) 个百分点。"
            }
        } else {
            summary += "完整季度里导出天数还少，先不比较。"
        }
        summary += "本季度还没过完，不能与整季直接比；本机只保留最近 20 次导出记录，季度窗口更长、更早导出更可能已被挤掉，没有记录不等于当时没导出过；生成过文件不说明已分享或已保存到别处，也不等于完整备份"
        if outsideWindow > 0 {
            summary += "；\(outsideWindow) 次更早的导出不在这 4 个季度内"
        }
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        summary += "。"

        return ExportQuarterlyCalendar(quarters: quarters,
                                       futureExcluded: futureExcluded,
                                       outsideWindow: outsideWindow,
                                       summaryLine: summary)
    }

    // MARK: - 覆盖季度（指标最近记录落季）

    public struct CoverageQuarterRow: Equatable, Sendable {
        public let quarterStart: Date
        public let label: String
        public let isCurrentQuarter: Bool
        /// 最近一条记录落在这一季的指标数。
        public let metricCount: Int
        /// 季内首月/次月/末月落点的指标数。
        public let monthMetricCounts: [Int]
        /// 占全部有记录指标比例（0–1）；无有记录指标为 nil。
        public let shareOfRecorded: Double?
        public let lineText: String
    }

    public struct CoverageQuarterlyCalendar: Equatable, Sendable {
        /// 3 个完整自然季度 + 本季度至今（旧到新）。
        public let quarters: [CoverageQuarterRow]
        public let totalCount: Int
        public let recordedCount: Int
        /// 最近记录早于 4 个季度窗口或时间在未来的有记录指标数。
        public let outsideWindowCount: Int
        public let noRecordCount: Int
        public let readFailedCount: Int
        public let summaryLine: String
    }

    /// 各指标最近一条记录分别落在哪个自然季度。
    /// 这是当前快照的落季分布，不能倒推过去各季当时的
    /// 覆盖情况；本季度未过完，落季数还会随新记录增加，
    /// 不能与整季直接比。
    public static func coverageQuarterlyCalendar(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageQuarterlyCalendar {
        let starts = quarterStarts(now: now, calendar: calendar)
        let recordedDates: [Date] = coverage.entries.compactMap { entry in
            guard case .recorded = entry.status else { return nil }
            return entry.recordedAt
        }
        let recordedCount = recordedDates.count

        var countedInWindow = 0
        let quarters: [CoverageQuarterRow] = starts.enumerated().map {
            index, start in
            let end = calendar.date(byAdding: .month, value: 3,
                                    to: start) ?? start
            let isCurrent = index == starts.count - 1
            let inQuarter = recordedDates.filter {
                $0 >= start && $0 < end && $0 <= now
            }
            countedInWindow += inQuarter.count
            let monthCounts = monthSplit(dates: inQuarter, start: start,
                                         calendar: calendar)
            let share = recordedCount > 0
                ? Double(inQuarter.count) / Double(recordedCount) : nil
            let label = quarterLabel(start: start, isCurrent: isCurrent,
                                     calendar: calendar)
            let line: String
            if inQuarter.isEmpty {
                line = "\(label)：没有指标的最近记录停在这一季"
            } else {
                let percentValue = Int(((share ?? 0) * 100).rounded())
                line = "\(label)：\(inQuarter.count) 项指标的最近记录停在这一季，占有记录指标的 \(percentValue)%（首月 \(monthCounts[0]) 项、次月 \(monthCounts[1]) 项、末月 \(monthCounts[2]) 项）"
            }
            return CoverageQuarterRow(quarterStart: start, label: label,
                                      isCurrentQuarter: isCurrent,
                                      metricCount: inQuarter.count,
                                      monthMetricCounts: monthCounts,
                                      shareOfRecorded: share,
                                      lineText: line)
        }
        let outsideWindowCount = recordedCount - countedInWindow

        var summary: String
        if coverage.totalCount == 0 {
            summary = "指标目录为空，暂时没有可统计的覆盖季度。"
        } else if recordedCount == 0 {
            summary = "\(coverage.totalCount) 项指标目前都没有可用的最近记录，看不了落季分布。没有记录不等于测量正常。"
        } else {
            let recentComplete = quarters.dropLast().last?.metricCount ?? 0
            summary = "\(coverage.totalCount) 项指标里 \(recordedCount) 项有记录"
            if let current = quarters.last {
                summary += "，其中 \(current.metricCount) 项的最近记录停在本季度"
            }
            summary += "，\(recentComplete) 项停在最近一个完整季度"
            if outsideWindowCount > 0 {
                summary += "，\(outsideWindowCount) 项的最近记录早于这 4 个季度窗口"
            }
            if coverage.noRecordCount > 0 {
                summary += "，另有 \(coverage.noRecordCount) 项暂无记录"
            }
            if coverage.readFailedCount > 0 {
                summary += "，\(coverage.readFailedCount) 项本轮读取失败"
            }
            summary += "。这里看的是当前快照里最近记录落在哪个自然季度，不能倒推过去各季当时的覆盖情况；本季度还没过完，落季数还会随新记录增加，不能与整季直接比；「暂无记录」可能是未授权读取，也可能是手表未产生该项数据，系统不允许 App 区分，所以这里不是授权开关清单；没有记录不等于测量正常。"
        }

        return CoverageQuarterlyCalendar(
            quarters: quarters,
            totalCount: coverage.totalCount,
            recordedCount: recordedCount,
            outsideWindowCount: outsideWindowCount,
            noRecordCount: coverage.noRecordCount,
            readFailedCount: coverage.readFailedCount,
            summaryLine: summary)
    }
}
