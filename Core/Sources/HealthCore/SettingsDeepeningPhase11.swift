import Foundation

/// Build 129 线B：设置页十一期纯逻辑。
/// 导出时段 / 覆盖时段。
/// 口径：近 90 个完整日（今天不进窗口，与全景/压力/
/// 心电/记录十一期一致），晨 6–12 时、午 12–18 时、
/// 晚 18–24 时、夜 0–6 时四段。
/// 导出时间是本机生成报告的真实时刻（零点也按夜间计）；
/// 本机只保留最近 20 次导出记录，没有记录不等于当时
/// 没导出过，生成过文件不等于已分享、已保存到别处，
/// 更不等于完整备份，时段只看导出习惯。
/// 覆盖时段只看当前快照里各指标「最近一条记录」落在
/// 哪个时段，时刻以系统给的最近记录时间为准；这不能
/// 倒推各时段平时的覆盖情况，某时段落的指标少只说明
/// 很少有指标的最近记录停在那个时段，不说明那个时段
/// 没数据；「暂无记录」不是授权开关清单，没有记录
/// 不等于测量正常，读取失败与无记录严格分开。
/// 无记录明说，不填零占比；缺段逐段点名，
/// 窗口外/今天/未来单列。
public enum SettingsDeepeningPhase11 {

    private static let labels = ["晨间", "午间", "晚间", "夜间"]
    private static let ranges = ["6–12时", "12–18时", "18–24时", "0–6时"]

    // MARK: - 导出时段（本机报告导出记录）

    public struct ExportSegment: Equatable, Sendable, Identifiable {
        public let label: String
        public let rangeLabel: String
        public let exportCount: Int
        /// 有导出的天数（同日同时段多次只算一天）。
        public let exportDays: Int
        public let weekdayCount: Int
        public let weekendCount: Int
        /// 占窗口内全部导出次数百分比（四舍五入）；
        /// 窗口内无导出为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard exportCount > 0, let sharePercent else {
                return "\(label)（\(rangeLabel)）：没有导出记录"
            }
            return "\(label)（\(rangeLabel)）：导出 \(exportCount) 次"
                + "（\(exportDays) 天） · 占全部 \(sharePercent)%"
                + " · 工作日 \(weekdayCount) 次 · 周末 \(weekendCount) 次"
        }
    }

    public struct ExportDaypartCalendar: Equatable, Sendable {
        /// 晨、午、晚、夜固定序。
        public let segments: [ExportSegment]
        public let totalCount: Int
        public let outsideWindowCount: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 把本机导出记录按时段看次数与导出天数。
    /// 只陈述导出习惯，不判断备份是否完整，
    /// 也不说明文件是否已分享保存。
    public static func exportDaypartCalendar(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportDaypartCalendar {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -90,
                                  to: today) ?? today
        let inWindow = exportDates.filter { $0 >= start && $0 < today }
        let outsideWindowCount = exportDates.filter { $0 < start }.count
        let todayExcluded = exportDates.filter {
            $0 >= today && $0 <= now
        }.count
        let futureExcluded = exportDates.filter { $0 > now }.count

        var grouped: [[Date]] = [[], [], [], []]
        for date in inWindow {
            grouped[segmentIndex(of: date, calendar: calendar)].append(date)
        }
        let segments = grouped.enumerated().map { index, dates in
            // weekday: 1=周日 … 7=周六；周末为 1 与 7。
            let weekend = dates.filter {
                let day = calendar.component(.weekday, from: $0)
                return day == 1 || day == 7
            }.count
            return ExportSegment(
                label: labels[index],
                rangeLabel: ranges[index],
                exportCount: dates.count,
                exportDays: Set(dates.map {
                    calendar.startOfDay(for: $0)
                }).count,
                weekdayCount: dates.count - weekend,
                weekendCount: weekend,
                sharePercent: sharePercent(count: dates.count,
                                           total: inWindow.count))
        }

        var note = ""
        if outsideWindowCount > 0 {
            note += "另有 \(outsideWindowCount) 次在近 90 个完整日窗口之外，未计入时段。"
        }
        if todayExcluded > 0 {
            note += "今天的 \(todayExcluded) 次还没过完完整日，未计入时段。"
        }
        if futureExcluded > 0 {
            note += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }

        let summary: String
        if inWindow.isEmpty {
            summary = "近 90 个完整日没有导出记录，导出时段无从统计。"
                + "本机只保留最近 20 次导出记录，没有记录不等于没导出过。"
                + note
        } else {
            let counts = segments.map(\.exportCount)
            var parts = ["近 90 个完整日共导出 \(inWindow.count) 次"]
            if let busiest = busiestIndex(counts: counts),
               let share = segments[busiest].sharePercent {
                parts.append("导出最集中在\(segments[busiest].label)"
                    + "（\(counts[busiest]) 次，占 \(share)%）")
            }
            let missing = labels.enumerated().compactMap { index, label in
                counts[index] == 0 ? label : nil
            }
            if !missing.isEmpty {
                parts.append("\(missing.joined(separator: "、"))暂无导出记录")
            }
            summary = parts.joined(separator: " · ") + "。"
                + "时段只看导出习惯；本机只保留最近 20 次导出记录，"
                + "没有记录不等于当时没导出过；生成过文件不说明已分享"
                + "或已保存到别处，也不等于完整备份。"
                + note
        }

        return ExportDaypartCalendar(
            segments: segments, totalCount: inWindow.count,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 覆盖时段（指标最近记录落时段）

    public struct CoverageSegment: Equatable, Sendable, Identifiable {
        public let label: String
        public let rangeLabel: String
        /// 最近一条记录落在这一时段的指标数。
        public let metricCount: Int
        /// 占窗口内落时段指标百分比（四舍五入）；
        /// 窗口内无落时段指标为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard metricCount > 0, let sharePercent else {
                return "\(label)（\(rangeLabel)）：没有指标的最近记录停在这一时段"
            }
            return "\(label)（\(rangeLabel)）：\(metricCount) 项指标的"
                + "最近记录停在这一时段 · 占窗口内落时段指标的 \(sharePercent)%"
        }
    }

    public struct CoverageDaypartCalendar: Equatable, Sendable {
        /// 晨、午、晚、夜固定序。
        public let segments: [CoverageSegment]
        public let totalCount: Int
        public let recordedCount: Int
        /// 最近记录落在近 90 个完整日窗口内的指标数。
        public let inWindowCount: Int
        /// 最近记录早于窗口的有记录指标数。
        public let outsideWindowCount: Int
        /// 最近记录在今天的有记录指标数。
        public let todayExcluded: Int
        /// 最近记录时间在未来的有记录指标数。
        public let futureExcluded: Int
        public let noRecordCount: Int
        public let readFailedCount: Int
        public let summaryLine: String
    }

    /// 各指标最近一条记录分别落在哪个时段。
    /// 这是当前快照的落时段分布，不能倒推各时段平时的
    /// 覆盖情况；只算近 90 个完整日，今天的最近记录
    /// 还没过完完整日，单列不进时段。
    public static func coverageDaypartCalendar(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageDaypartCalendar {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -90,
                                  to: today) ?? today
        let recordedDates: [Date] = coverage.entries.compactMap { entry in
            guard case .recorded = entry.status else { return nil }
            return entry.recordedAt
        }
        let inWindow = recordedDates.filter { $0 >= start && $0 < today }
        let outsideWindowCount = recordedDates.filter { $0 < start }.count
        let todayExcluded = recordedDates.filter {
            $0 >= today && $0 <= now
        }.count
        let futureExcluded = recordedDates.filter { $0 > now }.count

        var counts = [0, 0, 0, 0]
        for date in inWindow {
            counts[segmentIndex(of: date, calendar: calendar)] += 1
        }
        let segments = counts.enumerated().map { index, count in
            CoverageSegment(
                label: labels[index],
                rangeLabel: ranges[index],
                metricCount: count,
                sharePercent: sharePercent(count: count,
                                           total: inWindow.count))
        }

        var summary: String
        if coverage.totalCount == 0 {
            summary = "指标目录为空，暂时没有可统计的覆盖时段。"
        } else if recordedDates.isEmpty {
            summary = "\(coverage.totalCount) 项指标目前都没有可用的"
                + "最近记录，看不了落时段分布。没有记录不等于测量正常。"
        } else if inWindow.isEmpty {
            summary = "\(coverage.totalCount) 项指标里 "
                + "\(recordedDates.count) 项有记录，但最近记录都不在"
                + "近 90 个完整日窗口内，看不了落时段分布；"
                + "这只说明最近记录不在窗口内，不说明各时段没数据。"
        } else {
            var parts = ["\(coverage.totalCount) 项指标里 "
                + "\(recordedDates.count) 项有记录，其中 "
                + "\(inWindow.count) 项的最近记录在近 90 个完整日窗口内"]
            if let busiest = busiestIndex(counts: counts),
               let share = segments[busiest].sharePercent {
                parts.append("最近记录最集中在\(segments[busiest].label)"
                    + "（\(counts[busiest]) 项，占 \(share)%）")
            }
            let missing = labels.enumerated().compactMap { index, label in
                counts[index] == 0 ? label : nil
            }
            if !missing.isEmpty {
                parts.append("\(missing.joined(separator: "、"))暂无指标的最近记录")
            }
            summary = parts.joined(separator: " · ") + "。"
            if outsideWindowCount > 0 {
                summary += "\(outsideWindowCount) 项的最近记录早于窗口，"
            }
            if todayExcluded > 0 {
                summary += "\(todayExcluded) 项的最近记录在今天、还没过完完整日，"
            }
            if futureExcluded > 0 {
                summary += "\(futureExcluded) 项的最近记录时间在未来，"
            }
            if coverage.noRecordCount > 0 {
                summary += "另有 \(coverage.noRecordCount) 项暂无记录，"
            }
            if coverage.readFailedCount > 0 {
                summary += "\(coverage.readFailedCount) 项本轮读取失败，"
            }
            if summary.hasSuffix("，") {
                summary = String(summary.dropLast()) + "。"
            }
            summary += "这里看的是当前快照里最近记录落在哪个时段，"
                + "时刻以系统给的最近记录时间为准，不能倒推各时段平时的"
                + "覆盖情况；某时段落的指标少，只说明很少有指标的最近"
                + "记录停在那个时段，不说明那个时段没数据；"
                + "「暂无记录」可能是未授权读取，也可能是手表未产生"
                + "该项数据，系统不允许 App 区分，所以这里不是授权"
                + "开关清单；没有记录不等于测量正常。"
        }

        return CoverageDaypartCalendar(
            segments: segments,
            totalCount: coverage.totalCount,
            recordedCount: recordedDates.count,
            inWindowCount: inWindow.count,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            noRecordCount: coverage.noRecordCount,
            readFailedCount: coverage.readFailedCount,
            summaryLine: summary)
    }

    /// 晨 0（6–12 时）、午 1（12–18 时）、晚 2（18–24 时）、夜 3（0–6 时）。
    private static func segmentIndex(of date: Date,
                                     calendar: Calendar) -> Int {
        switch calendar.component(.hour, from: date) {
        case 6..<12: return 0
        case 12..<18: return 1
        case 18..<24: return 2
        default: return 3
        }
    }

    /// 最集中的时段下标；并列取晨→午→晚→夜顺序中靠前者，保证稳定。
    private static func busiestIndex(counts: [Int]) -> Int? {
        guard let max = counts.max(), max > 0 else { return nil }
        return counts.firstIndex(of: max)
    }

    private static func sharePercent(count: Int, total: Int) -> Int? {
        guard total > 0 else { return nil }
        return Int((Double(count) / Double(total) * 100).rounded())
    }
}
