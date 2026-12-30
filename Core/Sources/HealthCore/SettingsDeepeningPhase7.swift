import Foundation

/// Build 109 线B：设置页七期纯逻辑。
/// 导出周历 / 覆盖周历。
/// 口径：周一起始 8 个完整自然周 + 本周至今，本周未过完
/// 不与整周直接比。导出只统计本机 PDF 报告导出记录时间，
/// 本机只保留最近 20 次导出记录，更早导出可能已被挤掉，
/// 没有记录不等于当时没导出过；生成过文件不等于已分享、
/// 已保存到别处，更不等于完整备份。覆盖周历只看当前快照里
/// 各指标「最近一条记录」落在哪个自然周，不能倒推过去各周
/// 当时的覆盖情况：某周落的指标少，只说明很少有指标的最近
/// 记录停在那一周，不说明那一周没数据；「暂无记录」可能是
/// 未授权也可能是手表未产生数据，HealthKit 不允许 App 区分，
/// 不是授权开关清单；没有记录不等于测量正常，读取失败与
/// 无记录严格分开。
public enum SettingsDeepeningPhase7 {

    // MARK: - 周窗口（周一起始）

    private static func weekStarts(now: Date,
                                   calendar: Calendar) -> [Date] {
        let today = calendar.startOfDay(for: now)
        // weekday 周日=1…周六=7，距周一偏移 (weekday+5)%7。
        let weekday = calendar.component(.weekday, from: today)
        let offset = (weekday + 5) % 7
        let thisWeekStart = calendar.date(byAdding: .day, value: -offset,
                                          to: today) ?? today
        return (0...8).reversed().map { weeksAgo in
            calendar.date(byAdding: .day, value: -7 * weeksAgo,
                          to: thisWeekStart) ?? thisWeekStart
        }
    }

    private static func weekLabel(start: Date, isCurrent: Bool,
                                  calendar: Calendar) -> String {
        let month = calendar.component(.month, from: start)
        let day = calendar.component(.day, from: start)
        return isCurrent ? "本周（\(month)月\(day)日起）"
            : "\(month)月\(day)日那周"
    }

    // MARK: - 导出周历（本机报告导出记录）

    public struct ExportWeekRow: Equatable, Sendable {
        public let weekStart: Date
        public let label: String
        public let isCurrentWeek: Bool
        public let exportCount: Int
        /// 有导出的天数（同日多次只算一天）。
        public let exportDays: Int
        public let lineText: String
    }

    public struct ExportWeeklyCalendar: Equatable, Sendable {
        /// 8 个完整自然周 + 本周至今（旧到新）。
        public let weeks: [ExportWeekRow]
        public let futureExcluded: Int
        /// 9 周窗口之外的有效导出记录条数。
        public let outsideWindow: Int
        public let summaryLine: String
    }

    /// 把本机导出记录按自然周看次数与导出天数，
    /// 最近 4 个完整周与此前 4 周比导出天数占 28 天比例
    /// （两边导出天数各满 2 天才比，导出本就稀疏）。
    /// 只陈述导出节奏，不判断备份是否完整，
    /// 也不说明文件是否已分享保存。
    public static func exportWeeklyCalendar(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportWeeklyCalendar {
        let valid = exportDates.filter { $0 <= now }
        let futureExcluded = exportDates.count - valid.count
        let starts = weekStarts(now: now, calendar: calendar)
        let windowStart = starts.first ?? calendar.startOfDay(for: now)
        let outsideWindow = valid.filter { $0 < windowStart }.count

        let weeks: [ExportWeekRow] = starts.enumerated().map { index, start in
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let isCurrent = index == starts.count - 1
            let inWeek = valid.filter { $0 >= start && $0 < end }
            let days = Set(inWeek.map { calendar.startOfDay(for: $0) }).count
            let label = weekLabel(start: start, isCurrent: isCurrent,
                                  calendar: calendar)
            let line = inWeek.isEmpty
                ? "\(label)：没有导出记录"
                : "\(label)：导出 \(inWeek.count) 次、记了 \(days) 天"
            return ExportWeekRow(weekStart: start, label: label,
                                 isCurrentWeek: isCurrent,
                                 exportCount: inWeek.count,
                                 exportDays: days, lineText: line)
        }

        let complete = Array(weeks.dropLast())
        let recentDays = complete.suffix(4).reduce(0) { $0 + $1.exportDays }
        let priorDays = complete.prefix(4).reduce(0) { $0 + $1.exportDays }
        var summary = "导出按周看："
        if valid.isEmpty {
            summary += "本机还没有可用的导出记录。没有记录不等于没导出过。"
        } else if recentDays >= 2 && priorDays >= 2 {
            let diffPoints = Double(recentDays - priorDays) / 28.0 * 100
            if abs(diffPoints) < 5 {
                summary += "最近 4 个完整周与此前 4 周比，导出天数占比基本接近。"
            } else {
                let direction = diffPoints > 0 ? "高" : "低"
                summary += "最近 4 个完整周与此前 4 周比，导出天数占比\(direction)约 \(Int(abs(diffPoints).rounded())) 个百分点。"
            }
        } else {
            summary += "完整周里导出天数还少，先不比较。"
        }
        summary += "本周未过完，不能与整周直接比；本机只保留最近 20 次导出记录，更早导出可能已被挤掉，没有记录不等于当时没导出过；生成过文件不说明已分享或已保存到别处，也不等于完整备份"
        if outsideWindow > 0 {
            summary += "；\(outsideWindow) 次更早的导出不在这 9 周内"
        }
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        summary += "。"

        return ExportWeeklyCalendar(weeks: weeks,
                                    futureExcluded: futureExcluded,
                                    outsideWindow: outsideWindow,
                                    summaryLine: summary)
    }

    // MARK: - 覆盖周历（指标最近记录落周）

    public struct CoverageWeekRow: Equatable, Sendable {
        public let weekStart: Date
        public let label: String
        public let isCurrentWeek: Bool
        /// 最近一条记录落在这一周的指标数。
        public let metricCount: Int
        /// 占全部有记录指标比例（0–1）；无有记录指标为 nil。
        public let shareOfRecorded: Double?
        public let lineText: String
    }

    public struct CoverageWeeklyCalendar: Equatable, Sendable {
        /// 8 个完整自然周 + 本周至今（旧到新）。
        public let weeks: [CoverageWeekRow]
        public let totalCount: Int
        public let recordedCount: Int
        /// 最近记录早于 9 周窗口或时间在未来的有记录指标数。
        public let outsideWindowCount: Int
        public let noRecordCount: Int
        public let readFailedCount: Int
        public let summaryLine: String
    }

    /// 各指标最近一条记录分别落在哪个自然周。
    /// 这是当前快照的落周分布，不能倒推过去各周当时的覆盖
    /// 情况；本周未过完，落周数还会随新记录增加，
    /// 不能与整周直接比。
    public static func coverageWeeklyCalendar(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageWeeklyCalendar {
        let starts = weekStarts(now: now, calendar: calendar)
        let recordedDates: [Date] = coverage.entries.compactMap { entry in
            guard case .recorded = entry.status else { return nil }
            return entry.recordedAt
        }
        let recordedCount = recordedDates.count

        var countedInWindow = 0
        let weeks: [CoverageWeekRow] = starts.enumerated().map { index, start in
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            let isCurrent = index == starts.count - 1
            let count = recordedDates.filter {
                $0 >= start && $0 < end && $0 <= now
            }.count
            countedInWindow += count
            let share = recordedCount > 0
                ? Double(count) / Double(recordedCount) : nil
            let label = weekLabel(start: start, isCurrent: isCurrent,
                                  calendar: calendar)
            let line: String
            if count == 0 {
                line = "\(label)：没有指标的最近记录停在这一周"
            } else {
                let percentValue = Int(((share ?? 0) * 100).rounded())
                line = "\(label)：\(count) 项指标的最近记录停在这一周，占有记录指标的 \(percentValue)%"
            }
            return CoverageWeekRow(weekStart: start, label: label,
                                   isCurrentWeek: isCurrent,
                                   metricCount: count,
                                   shareOfRecorded: share,
                                   lineText: line)
        }
        let outsideWindowCount = recordedCount - countedInWindow

        var summary: String
        if coverage.totalCount == 0 {
            summary = "指标目录为空，暂时没有可统计的覆盖周历。"
        } else if recordedCount == 0 {
            summary = "\(coverage.totalCount) 项指标目前都没有可用的最近记录，看不了落周分布。没有记录不等于测量正常。"
        } else {
            let complete = Array(weeks.dropLast())
            let recentFour = complete.suffix(4).reduce(0) { $0 + $1.metricCount }
            summary = "\(coverage.totalCount) 项指标里 \(recordedCount) 项有记录"
            if let current = weeks.last {
                summary += "，其中 \(current.metricCount) 项的最近记录停在本周"
            }
            summary += "，\(recentFour) 项停在最近 4 个完整周"
            if outsideWindowCount > 0 {
                summary += "，\(outsideWindowCount) 项的最近记录早于这 9 周窗口"
            }
            if coverage.noRecordCount > 0 {
                summary += "，另有 \(coverage.noRecordCount) 项暂无记录"
            }
            if coverage.readFailedCount > 0 {
                summary += "，\(coverage.readFailedCount) 项本轮读取失败"
            }
            summary += "。这里看的是当前快照里最近记录落在哪个自然周，不能倒推过去各周当时的覆盖情况；本周未过完，落周数还会随新记录增加，不能与整周直接比；「暂无记录」可能是未授权读取，也可能是手表未产生该项数据，系统不允许 App 区分，所以这里不是授权开关清单；没有记录不等于测量正常。"
        }

        return CoverageWeeklyCalendar(
            weeks: weeks,
            totalCount: coverage.totalCount,
            recordedCount: recordedCount,
            outsideWindowCount: outsideWindowCount,
            noRecordCount: coverage.noRecordCount,
            readFailedCount: coverage.readFailedCount,
            summaryLine: summary)
    }
}
