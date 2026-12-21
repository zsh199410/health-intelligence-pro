import Foundation

/// Build 134 线B：设置页十二期纯逻辑。
/// 导出工作日周末 / 覆盖工作日周末。
/// 口径：近 90 个完整日（今天不进窗口，与十一期一致），
/// 按记录日期分工作日（周一至周五）/周末（周六、周日）；
/// 只按星期几分，法定节假日与调休不识别，假期落在
/// 周一至周五仍算工作日，文案明示。
/// 两边天数不同，条数不直接比多少，逐边给出窗口内
/// 该边天数。导出时间是本机生成报告的真实时刻；
/// 本机只保留最近 20 次导出记录，没有记录不等于当时
/// 没导出过，生成过文件不等于已分享、已保存到别处，
/// 更不等于完整备份，只看导出习惯。
/// 覆盖只看当前快照里各指标「最近一条记录」落在
/// 工作日还是周末，时刻以系统给的最近记录时间为准；
/// 这不能倒推平时工作日与周末的覆盖情况，某一边落的
/// 指标少只说明很少有指标的最近记录停在那一边，
/// 不说明那几天没数据；「暂无记录」不是授权开关清单，
/// 没有记录不等于测量正常，读取失败与无记录严格分开。
/// 无记录明说，不填零占比；缺边逐边点名，
/// 窗口外/今天/未来单列。
public enum SettingsDeepeningPhase12 {

    private static let labels = ["工作日", "周末"]

    // MARK: - 导出工作日周末（本机报告导出记录）

    public struct ExportSegment: Equatable, Sendable, Identifiable {
        public let label: String
        public let exportCount: Int
        /// 有导出的天数（同日多次只算一天）。
        public let exportDays: Int
        /// 窗口内这一边的天数。
        public let windowDays: Int
        /// 占窗口内全部导出次数百分比（四舍五入）；
        /// 窗口内无导出为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard exportCount > 0, let sharePercent else {
                return "\(label)（窗口内 \(windowDays) 天）：没有导出记录"
            }
            return "\(label)（窗口内 \(windowDays) 天）：导出 \(exportCount) 次"
                + "（\(exportDays) 天） · 占全部 \(sharePercent)%"
        }
    }

    public struct ExportWeekdayWeekendCalendar: Equatable, Sendable {
        /// 工作日、周末固定序。
        public let segments: [ExportSegment]
        public let totalCount: Int
        public let outsideWindowCount: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 把本机导出记录按工作日/周末看次数与导出天数。
    /// 只陈述导出习惯，不判断备份是否完整，
    /// 也不说明文件是否已分享保存。
    public static func exportWeekdayWeekendCalendar(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportWeekdayWeekendCalendar {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -90,
                                  to: today) ?? today
        let inWindow = exportDates.filter { $0 >= start && $0 < today }
        let outsideWindowCount = exportDates.filter { $0 < start }.count
        let todayExcluded = exportDates.filter {
            $0 >= today && $0 <= now
        }.count
        let futureExcluded = exportDates.filter { $0 > now }.count
        let windowDays = windowDayCounts(start: start, today: today,
                                         calendar: calendar)

        var grouped: [[Date]] = [[], []]
        for date in inWindow {
            grouped[segmentIndex(of: date, calendar: calendar)].append(date)
        }
        let segments = grouped.enumerated().map { index, dates in
            ExportSegment(
                label: labels[index],
                exportCount: dates.count,
                exportDays: Set(dates.map {
                    calendar.startOfDay(for: $0)
                }).count,
                windowDays: windowDays[index],
                sharePercent: sharePercent(count: dates.count,
                                           total: inWindow.count))
        }

        var note = ""
        if outsideWindowCount > 0 {
            note += "另有 \(outsideWindowCount) 次在近 90 个完整日窗口之外，未计入。"
        }
        if todayExcluded > 0 {
            note += "今天的 \(todayExcluded) 次还没过完完整日，未计入。"
        }
        if futureExcluded > 0 {
            note += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }

        let summary: String
        if inWindow.isEmpty {
            summary = "近 90 个完整日没有导出记录，导出工作日周末无从统计。"
                + "本机只保留最近 20 次导出记录，没有记录不等于没导出过。"
                + note
        } else {
            let counts = segments.map(\.exportCount)
            var parts = ["近 90 个完整日共导出 \(inWindow.count) 次"]
            if counts[0] > 0 && counts[1] > 0 {
                parts.append("工作日与周末都有导出记录")
            }
            let missing = labels.enumerated().compactMap { index, label in
                counts[index] == 0 ? label : nil
            }
            if !missing.isEmpty {
                parts.append("\(missing.joined(separator: "、"))暂无导出记录")
            }
            summary = parts.joined(separator: " · ") + "。"
                + "只按星期几分，法定节假日与调休不识别；"
                + "两边天数不同，条数不直接比多少，只看导出习惯；"
                + "本机只保留最近 20 次导出记录，"
                + "没有记录不等于当时没导出过；生成过文件不说明已分享"
                + "或已保存到别处，也不等于完整备份。"
                + note
        }

        return ExportWeekdayWeekendCalendar(
            segments: segments, totalCount: inWindow.count,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 覆盖工作日周末（指标最近记录落边）

    public struct CoverageSegment: Equatable, Sendable, Identifiable {
        public let label: String
        /// 最近一条记录落在这一边的指标数。
        public let metricCount: Int
        /// 窗口内这一边的天数。
        public let windowDays: Int
        /// 占窗口内落边指标百分比（四舍五入）；
        /// 窗口内无落边指标为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard metricCount > 0, let sharePercent else {
                return "\(label)（窗口内 \(windowDays) 天）：没有指标的最近记录停在这一边"
            }
            return "\(label)（窗口内 \(windowDays) 天）：\(metricCount) 项指标的"
                + "最近记录停在这一边 · 占窗口内落边指标的 \(sharePercent)%"
        }
    }

    public struct CoverageWeekdayWeekendCalendar: Equatable, Sendable {
        /// 工作日、周末固定序。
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

    /// 各指标最近一条记录分别落在工作日还是周末。
    /// 这是当前快照的落边分布，不能倒推平时工作日与
    /// 周末的覆盖情况；只算近 90 个完整日，今天的
    /// 最近记录还没过完完整日，单列不进分布。
    public static func coverageWeekdayWeekendCalendar(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageWeekdayWeekendCalendar {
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
        let windowDays = windowDayCounts(start: start, today: today,
                                         calendar: calendar)

        var counts = [0, 0]
        for date in inWindow {
            counts[segmentIndex(of: date, calendar: calendar)] += 1
        }
        let segments = counts.enumerated().map { index, count in
            CoverageSegment(
                label: labels[index],
                metricCount: count,
                windowDays: windowDays[index],
                sharePercent: sharePercent(count: count,
                                           total: inWindow.count))
        }

        var summary: String
        if coverage.totalCount == 0 {
            summary = "指标目录为空，暂时没有可统计的覆盖工作日周末。"
        } else if recordedDates.isEmpty {
            summary = "\(coverage.totalCount) 项指标目前都没有可用的"
                + "最近记录，看不了落边分布。没有记录不等于测量正常。"
        } else if inWindow.isEmpty {
            summary = "\(coverage.totalCount) 项指标里 "
                + "\(recordedDates.count) 项有记录，但最近记录都不在"
                + "近 90 个完整日窗口内，看不了落边分布；"
                + "这只说明最近记录不在窗口内，不说明工作日或周末没数据。"
        } else {
            var parts = ["\(coverage.totalCount) 项指标里 "
                + "\(recordedDates.count) 项有记录，其中 "
                + "\(inWindow.count) 项的最近记录在近 90 个完整日窗口内"]
            if counts[0] > 0 && counts[1] > 0 {
                parts.append("工作日与周末都有指标的最近记录")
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
            summary += "只按星期几分，法定节假日与调休不识别；"
                + "两边天数不同，条数不直接比多少。"
                + "这里看的是当前快照里最近记录落在工作日还是周末，"
                + "时刻以系统给的最近记录时间为准，不能倒推平时工作日"
                + "与周末的覆盖情况；某一边落的指标少，只说明很少有"
                + "指标的最近记录停在那一边，不说明那几天没数据；"
                + "「暂无记录」可能是未授权读取，也可能是手表未产生"
                + "该项数据，系统不允许 App 区分，所以这里不是授权"
                + "开关清单；没有记录不等于测量正常。"
        }

        return CoverageWeekdayWeekendCalendar(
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

    /// 工作日 0（周一至周五）、周末 1（周六、周日）；
    /// weekday 组件显式判定，不依赖 locale 周末定义。
    private static func segmentIndex(of date: Date,
                                     calendar: Calendar) -> Int {
        let day = calendar.component(.weekday, from: date)
        return (day == 1 || day == 7) ? 1 : 0
    }

    /// 窗口内工作日/周末天数，逐日数，不假设固定比例。
    private static func windowDayCounts(start: Date, today: Date,
                                        calendar: Calendar) -> [Int] {
        var counts = [0, 0]
        var day = start
        while day < today {
            counts[segmentIndex(of: day, calendar: calendar)] += 1
            guard let next = calendar.date(byAdding: .day, value: 1,
                                           to: day) else { break }
            day = next
        }
        return counts
    }

    private static func sharePercent(count: Int, total: Int) -> Int? {
        guard total > 0 else { return nil }
        return Int((Double(count) / Double(total) * 100).rounded())
    }
}
