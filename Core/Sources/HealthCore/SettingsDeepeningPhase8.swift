import Foundation

/// Build 114 线B：设置页八期纯逻辑。
/// 导出月历 / 覆盖月历。
/// 口径：6 个完整自然月 + 本月至今，本月未过完
/// 不与整月直接比。导出只统计本机 PDF 报告导出记录时间，
/// 本机只保留最近 20 次导出记录，更早导出可能已被挤掉，
/// 没有记录不等于当时没导出过；生成过文件不等于已分享、
/// 已保存到别处，更不等于完整备份。覆盖月历只看当前快照里
/// 各指标「最近一条记录」落在哪个自然月，不能倒推过去各月
/// 当时的覆盖情况：某月落的指标少，只说明很少有指标的最近
/// 记录停在那一月，不说明那一月没数据；「暂无记录」可能是
/// 未授权也可能是手表未产生数据，HealthKit 不允许 App 区分，
/// 不是授权开关清单；没有记录不等于测量正常，读取失败与
/// 无记录严格分开。
public enum SettingsDeepeningPhase8 {

    // MARK: - 月窗口（自然月）

    private static func monthStarts(now: Date,
                                    calendar: Calendar) -> [Date] {
        let currentStart = calendar.dateInterval(of: .month, for: now)?.start
            ?? calendar.startOfDay(for: now)
        return (0...6).compactMap {
            calendar.date(byAdding: .month, value: $0 - 6, to: currentStart)
        }
    }

    private static func monthLabel(start: Date, isCurrent: Bool,
                                   calendar: Calendar) -> String {
        let year = calendar.component(.year, from: start)
        let month = calendar.component(.month, from: start)
        let base = "\(year)年\(month)月"
        return isCurrent ? "本月至今（\(base)）" : base
    }

    // MARK: - 导出月历（本机报告导出记录）

    public struct ExportMonthRow: Equatable, Sendable {
        public let monthStart: Date
        public let label: String
        public let isCurrentMonth: Bool
        public let exportCount: Int
        /// 有导出的天数（同日多次只算一天）。
        public let exportDays: Int
        /// 上半月（1–15 日）有导出的天数。
        public let firstHalfDays: Int
        /// 下半月（16 日至月末）有导出的天数。
        public let secondHalfDays: Int
        public let lineText: String
    }

    public struct ExportMonthlyCalendar: Equatable, Sendable {
        /// 6 个完整自然月 + 本月至今（旧到新）。
        public let months: [ExportMonthRow]
        public let futureExcluded: Int
        /// 7 个月窗口之外的有效导出记录条数。
        public let outsideWindow: Int
        public let summaryLine: String
    }

    /// 把本机导出记录按自然月看次数与导出天数，
    /// 最近 3 个完整月与此前 3 个月比导出天数占该段
    /// 总天数比例（两边导出天数各满 2 天才比，
    /// 导出本就稀疏且本机只保留最近 20 次）。
    /// 只陈述导出节奏，不判断备份是否完整，
    /// 也不说明文件是否已分享保存。
    public static func exportMonthlyCalendar(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportMonthlyCalendar {
        let valid = exportDates.filter { $0 <= now }
        let futureExcluded = exportDates.count - valid.count
        let starts = monthStarts(now: now, calendar: calendar)
        let windowStart = starts.first ?? calendar.startOfDay(for: now)
        let outsideWindow = valid.filter { $0 < windowStart }.count

        let months: [ExportMonthRow] = starts.enumerated().map { index, start in
            let end = calendar.date(byAdding: .month, value: 1, to: start) ?? start
            let isCurrent = index == starts.count - 1
            let inMonth = valid.filter { $0 >= start && $0 < end }
            let days = Set(inMonth.map { calendar.startOfDay(for: $0) })
            let firstHalf = days.filter {
                calendar.component(.day, from: $0) <= 15
            }.count
            let secondHalf = days.count - firstHalf
            let label = monthLabel(start: start, isCurrent: isCurrent,
                                   calendar: calendar)
            let line = inMonth.isEmpty
                ? "\(label)：没有导出记录"
                : "\(label)：导出 \(inMonth.count) 次、记了 \(days.count) 天（上半月 \(firstHalf) 天、下半月 \(secondHalf) 天）"
            return ExportMonthRow(monthStart: start, label: label,
                                  isCurrentMonth: isCurrent,
                                  exportCount: inMonth.count,
                                  exportDays: days.count,
                                  firstHalfDays: firstHalf,
                                  secondHalfDays: secondHalf,
                                  lineText: line)
        }

        let complete = Array(months.dropLast())
        let recent = Array(complete.suffix(3))
        let prior = Array(complete.prefix(3))
        let recentDays = recent.reduce(0) { $0 + $1.exportDays }
        let priorDays = prior.reduce(0) { $0 + $1.exportDays }
        func totalDays(_ rows: [ExportMonthRow]) -> Int {
            rows.reduce(0) { sum, row in
                sum + (calendar.range(of: .day, in: .month,
                                      for: row.monthStart)?.count ?? 30)
            }
        }
        var summary = "导出按月看："
        if valid.isEmpty {
            summary += "本机还没有可用的导出记录。没有记录不等于没导出过。"
        } else if recentDays >= 2 && priorDays >= 2 {
            let recentShare = Double(recentDays)
                / Double(totalDays(recent)) * 100
            let priorShare = Double(priorDays)
                / Double(totalDays(prior)) * 100
            let diffPoints = recentShare - priorShare
            if abs(diffPoints) < 5 {
                summary += "最近 3 个完整月与此前 3 个月比，导出天数占比基本接近。"
            } else {
                let direction = diffPoints > 0 ? "高" : "低"
                summary += "最近 3 个完整月与此前 3 个月比，导出天数占比\(direction)约 \(Int(abs(diffPoints).rounded())) 个百分点。"
            }
        } else {
            summary += "完整月里导出天数还少，先不比较。"
        }
        summary += "本月还没过完，不能与整月直接比；本机只保留最近 20 次导出记录，更早导出可能已被挤掉，没有记录不等于当时没导出过；生成过文件不说明已分享或已保存到别处，也不等于完整备份"
        if outsideWindow > 0 {
            summary += "；\(outsideWindow) 次更早的导出不在这 7 个月内"
        }
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        summary += "。"

        return ExportMonthlyCalendar(months: months,
                                     futureExcluded: futureExcluded,
                                     outsideWindow: outsideWindow,
                                     summaryLine: summary)
    }

    // MARK: - 覆盖月历（指标最近记录落月）

    public struct CoverageMonthRow: Equatable, Sendable {
        public let monthStart: Date
        public let label: String
        public let isCurrentMonth: Bool
        /// 最近一条记录落在这一月的指标数。
        public let metricCount: Int
        /// 占全部有记录指标比例（0–1）；无有记录指标为 nil。
        public let shareOfRecorded: Double?
        public let lineText: String
    }

    public struct CoverageMonthlyCalendar: Equatable, Sendable {
        /// 6 个完整自然月 + 本月至今（旧到新）。
        public let months: [CoverageMonthRow]
        public let totalCount: Int
        public let recordedCount: Int
        /// 最近记录早于 7 个月窗口或时间在未来的有记录指标数。
        public let outsideWindowCount: Int
        public let noRecordCount: Int
        public let readFailedCount: Int
        public let summaryLine: String
    }

    /// 各指标最近一条记录分别落在哪个自然月。
    /// 这是当前快照的落月分布，不能倒推过去各月当时的覆盖
    /// 情况；本月未过完，落月数还会随新记录增加，
    /// 不能与整月直接比。
    public static func coverageMonthlyCalendar(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageMonthlyCalendar {
        let starts = monthStarts(now: now, calendar: calendar)
        let recordedDates: [Date] = coverage.entries.compactMap { entry in
            guard case .recorded = entry.status else { return nil }
            return entry.recordedAt
        }
        let recordedCount = recordedDates.count

        var countedInWindow = 0
        let months: [CoverageMonthRow] = starts.enumerated().map { index, start in
            let end = calendar.date(byAdding: .month, value: 1, to: start) ?? start
            let isCurrent = index == starts.count - 1
            let count = recordedDates.filter {
                $0 >= start && $0 < end && $0 <= now
            }.count
            countedInWindow += count
            let share = recordedCount > 0
                ? Double(count) / Double(recordedCount) : nil
            let label = monthLabel(start: start, isCurrent: isCurrent,
                                   calendar: calendar)
            let line: String
            if count == 0 {
                line = "\(label)：没有指标的最近记录停在这一月"
            } else {
                let percentValue = Int(((share ?? 0) * 100).rounded())
                line = "\(label)：\(count) 项指标的最近记录停在这一月，占有记录指标的 \(percentValue)%"
            }
            return CoverageMonthRow(monthStart: start, label: label,
                                    isCurrentMonth: isCurrent,
                                    metricCount: count,
                                    shareOfRecorded: share,
                                    lineText: line)
        }
        let outsideWindowCount = recordedCount - countedInWindow

        var summary: String
        if coverage.totalCount == 0 {
            summary = "指标目录为空，暂时没有可统计的覆盖月历。"
        } else if recordedCount == 0 {
            summary = "\(coverage.totalCount) 项指标目前都没有可用的最近记录，看不了落月分布。没有记录不等于测量正常。"
        } else {
            let complete = Array(months.dropLast())
            let recentThree = complete.suffix(3).reduce(0) {
                $0 + $1.metricCount
            }
            summary = "\(coverage.totalCount) 项指标里 \(recordedCount) 项有记录"
            if let current = months.last {
                summary += "，其中 \(current.metricCount) 项的最近记录停在本月"
            }
            summary += "，\(recentThree) 项停在最近 3 个完整月"
            if outsideWindowCount > 0 {
                summary += "，\(outsideWindowCount) 项的最近记录早于这 7 个月窗口"
            }
            if coverage.noRecordCount > 0 {
                summary += "，另有 \(coverage.noRecordCount) 项暂无记录"
            }
            if coverage.readFailedCount > 0 {
                summary += "，\(coverage.readFailedCount) 项本轮读取失败"
            }
            summary += "。这里看的是当前快照里最近记录落在哪个自然月，不能倒推过去各月当时的覆盖情况；本月还没过完，落月数还会随新记录增加，不能与整月直接比；「暂无记录」可能是未授权读取，也可能是手表未产生该项数据，系统不允许 App 区分，所以这里不是授权开关清单；没有记录不等于测量正常。"
        }

        return CoverageMonthlyCalendar(
            months: months,
            totalCount: coverage.totalCount,
            recordedCount: recordedCount,
            outsideWindowCount: outsideWindowCount,
            noRecordCount: coverage.noRecordCount,
            readFailedCount: coverage.readFailedCount,
            summaryLine: summary)
    }
}
