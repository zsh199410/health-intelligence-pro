import Foundation

/// Build 124 线B：设置页十期纯逻辑。
/// 导出年度 / 覆盖年度。
/// 口径：上一个完整自然年 + 本年至今（单列、不与整年比），
/// 逐年拆年内第 1–4 季度；两年不直接比多少。
/// 导出只统计本机 PDF 报告导出记录时间，本机只保留
/// 最近 20 次导出记录，年度窗口更长、更早导出更可能
/// 已被挤掉，没有记录不等于当时没导出过；生成过文件
/// 不等于已分享、已保存到别处，更不等于完整备份。
/// 覆盖年度只看当前快照里各指标「最近一条记录」落在
/// 哪个自然年，不能倒推过去各年当时的覆盖情况：
/// 某年落的指标少，只说明很少有指标的最近记录停在
/// 那一年，不说明那一年没数据；「暂无记录」可能是
/// 未授权也可能是手表未产生数据，HealthKit 不允许
/// App 区分，不是授权开关清单；没有记录不等于测量
/// 正常，读取失败与无记录严格分开。
public enum SettingsDeepeningPhase10 {

    // MARK: - 年窗口（自然年）

    private static func yearStarts(now: Date,
                                   calendar: Calendar) -> [Date] {
        let currentStart = calendar.dateInterval(of: .year, for: now)?.start
            ?? calendar.startOfDay(for: now)
        return [-1, 0].compactMap {
            calendar.date(byAdding: .year, value: $0, to: currentStart)
        }
    }

    private static func yearLabel(start: Date, isCurrent: Bool,
                                  calendar: Calendar) -> String {
        let year = calendar.component(.year, from: start)
        return isCurrent ? "本年至今（\(year)年）" : "\(year)年"
    }

    /// 年内第 1–4 季度落点计数（offset 0/1/2/3）。
    private static func quarterSplit(dates: [Date], start: Date,
                                     calendar: Calendar) -> [Int] {
        var split = [0, 0, 0, 0]
        for date in dates {
            let months = calendar.dateComponents(
                [.month], from: start,
                to: calendar.startOfDay(for: date)).month ?? 0
            let offset = months / 3
            if (0..<4).contains(offset) { split[offset] += 1 }
        }
        return split
    }

    // MARK: - 导出年度（本机报告导出记录）

    public struct ExportYearRow: Equatable, Sendable {
        public let yearStart: Date
        public let label: String
        public let isCurrentYear: Bool
        public let exportCount: Int
        /// 有导出的天数（同日多次只算一天）。
        public let exportDays: Int
        /// 年内第 1–4 季度有导出的天数。
        public let quarterExportDays: [Int]
        public let lineText: String
    }

    public struct ExportAnnualCalendar: Equatable, Sendable {
        /// 上一个完整自然年 + 本年至今（旧到新）。
        public let years: [ExportYearRow]
        public let futureExcluded: Int
        /// 两年窗口之外的有效导出记录条数。
        public let outsideWindow: Int
        public let summaryLine: String
    }

    /// 把本机导出记录按自然年看次数与导出天数。
    /// 本年未过完不与整年比，两年不直接比多少；
    /// 只陈述导出节奏，不判断备份是否完整，
    /// 也不说明文件是否已分享保存。
    public static func exportAnnualCalendar(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportAnnualCalendar {
        let valid = exportDates.filter { $0 <= now }
        let futureExcluded = exportDates.count - valid.count
        let starts = yearStarts(now: now, calendar: calendar)
        let windowStart = starts.first ?? calendar.startOfDay(for: now)
        let outsideWindow = valid.filter { $0 < windowStart }.count

        let years: [ExportYearRow] = starts.enumerated().map {
            index, start in
            let end = calendar.date(byAdding: .year, value: 1,
                                    to: start) ?? start
            let isCurrent = index == starts.count - 1
            let inYear = valid.filter { $0 >= start && $0 < end }
            let days = Set(inYear.map { calendar.startOfDay(for: $0) })
            let quarterDays = quarterSplit(dates: Array(days),
                                           start: start,
                                           calendar: calendar)
            let label = yearLabel(start: start, isCurrent: isCurrent,
                                  calendar: calendar)
            let line = inYear.isEmpty
                ? "\(label)：没有导出记录"
                : "\(label)：导出 \(inYear.count) 次、记了 \(days.count) 天（第1季度 \(quarterDays[0]) 天、第2季度 \(quarterDays[1]) 天、第3季度 \(quarterDays[2]) 天、第4季度 \(quarterDays[3]) 天）"
            return ExportYearRow(yearStart: start, label: label,
                                 isCurrentYear: isCurrent,
                                 exportCount: inYear.count,
                                 exportDays: days.count,
                                 quarterExportDays: quarterDays,
                                 lineText: line)
        }

        var summary = "导出按年度看："
        if valid.isEmpty {
            summary += "本机还没有可用的导出记录。没有记录不等于没导出过。"
        } else if let previous = years.first, let current = years.last {
            summary += "上一年 \(previous.exportCount) 次、记了 \(previous.exportDays) 天；"
                + "本年至今 \(current.exportCount) 次、记了 \(current.exportDays) 天。"
        }
        summary += "本年还没过完，不能与整年直接比；本机只保留最近 20 次导出记录，年度窗口更长、更早导出更可能已被挤掉，没有记录不等于当时没导出过；生成过文件不说明已分享或已保存到别处，也不等于完整备份"
        if outsideWindow > 0 {
            summary += "；\(outsideWindow) 次更早的导出不在这两年内"
        }
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        summary += "。"

        return ExportAnnualCalendar(years: years,
                                    futureExcluded: futureExcluded,
                                    outsideWindow: outsideWindow,
                                    summaryLine: summary)
    }

    // MARK: - 覆盖年度（指标最近记录落年）

    public struct CoverageYearRow: Equatable, Sendable {
        public let yearStart: Date
        public let label: String
        public let isCurrentYear: Bool
        /// 最近一条记录落在这一年的指标数。
        public let metricCount: Int
        /// 年内第 1–4 季度落点的指标数。
        public let quarterMetricCounts: [Int]
        /// 占全部有记录指标比例（0–1）；无有记录指标为 nil。
        public let shareOfRecorded: Double?
        public let lineText: String
    }

    public struct CoverageAnnualCalendar: Equatable, Sendable {
        /// 上一个完整自然年 + 本年至今（旧到新）。
        public let years: [CoverageYearRow]
        public let totalCount: Int
        public let recordedCount: Int
        /// 最近记录早于两年窗口或时间在未来的有记录指标数。
        public let outsideWindowCount: Int
        public let noRecordCount: Int
        public let readFailedCount: Int
        public let summaryLine: String
    }

    /// 各指标最近一条记录分别落在哪个自然年。
    /// 这是当前快照的落年分布，不能倒推过去各年当时的
    /// 覆盖情况；本年未过完，落年数还会随新记录增加，
    /// 不能与整年直接比。
    public static func coverageAnnualCalendar(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageAnnualCalendar {
        let starts = yearStarts(now: now, calendar: calendar)
        let recordedDates: [Date] = coverage.entries.compactMap { entry in
            guard case .recorded = entry.status else { return nil }
            return entry.recordedAt
        }
        let recordedCount = recordedDates.count

        var countedInWindow = 0
        let years: [CoverageYearRow] = starts.enumerated().map {
            index, start in
            let end = calendar.date(byAdding: .year, value: 1,
                                    to: start) ?? start
            let isCurrent = index == starts.count - 1
            let inYear = recordedDates.filter {
                $0 >= start && $0 < end && $0 <= now
            }
            countedInWindow += inYear.count
            let quarterCounts = quarterSplit(dates: inYear, start: start,
                                             calendar: calendar)
            let share = recordedCount > 0
                ? Double(inYear.count) / Double(recordedCount) : nil
            let label = yearLabel(start: start, isCurrent: isCurrent,
                                  calendar: calendar)
            let line: String
            if inYear.isEmpty {
                line = "\(label)：没有指标的最近记录停在这一年"
            } else {
                let percentValue = Int(((share ?? 0) * 100).rounded())
                line = "\(label)：\(inYear.count) 项指标的最近记录停在这一年，占有记录指标的 \(percentValue)%（第1季度 \(quarterCounts[0]) 项、第2季度 \(quarterCounts[1]) 项、第3季度 \(quarterCounts[2]) 项、第4季度 \(quarterCounts[3]) 项）"
            }
            return CoverageYearRow(yearStart: start, label: label,
                                   isCurrentYear: isCurrent,
                                   metricCount: inYear.count,
                                   quarterMetricCounts: quarterCounts,
                                   shareOfRecorded: share,
                                   lineText: line)
        }
        let outsideWindowCount = recordedCount - countedInWindow

        var summary: String
        if coverage.totalCount == 0 {
            summary = "指标目录为空，暂时没有可统计的覆盖年度。"
        } else if recordedCount == 0 {
            summary = "\(coverage.totalCount) 项指标目前都没有可用的最近记录，看不了落年分布。没有记录不等于测量正常。"
        } else {
            let previous = years.first?.metricCount ?? 0
            summary = "\(coverage.totalCount) 项指标里 \(recordedCount) 项有记录"
            if let current = years.last {
                summary += "，其中 \(current.metricCount) 项的最近记录停在本年"
            }
            summary += "，\(previous) 项停在上一年"
            if outsideWindowCount > 0 {
                summary += "，\(outsideWindowCount) 项的最近记录早于这两年窗口"
            }
            if coverage.noRecordCount > 0 {
                summary += "，另有 \(coverage.noRecordCount) 项暂无记录"
            }
            if coverage.readFailedCount > 0 {
                summary += "，\(coverage.readFailedCount) 项本轮读取失败"
            }
            summary += "。这里看的是当前快照里最近记录落在哪个自然年，不能倒推过去各年当时的覆盖情况；本年还没过完，落年数还会随新记录增加，不能与整年直接比；「暂无记录」可能是未授权读取，也可能是手表未产生该项数据，系统不允许 App 区分，所以这里不是授权开关清单；没有记录不等于测量正常。"
        }

        return CoverageAnnualCalendar(
            years: years,
            totalCount: coverage.totalCount,
            recordedCount: recordedCount,
            outsideWindowCount: outsideWindowCount,
            noRecordCount: coverage.noRecordCount,
            readFailedCount: coverage.readFailedCount,
            summaryLine: summary)
    }
}
