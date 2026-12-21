import Foundation

/// Build 139 线B：设置页十三期纯逻辑。
/// 导出星期几 / 覆盖星期几。
/// 口径：近 90 个完整日（今天不进窗口，与十一期一致），
/// 按记录日期分周一至周日七天逐天列；
/// 只按星期几分，法定节假日与调休不识别，假期仍按
/// 所在星期几算，文案明示。
/// 各星期在窗口内的天数不同，条数与占全部比例不直接
/// 比多少，逐天给出窗口内该星期天数。导出时间是本机生成报告的真实时刻；
/// 本机只保留最近 20 次导出记录，没有记录不等于当时
/// 没导出过，生成过文件不等于已分享、已保存到别处，
/// 更不等于完整备份，只看导出习惯。
/// 覆盖只看当前快照里各指标「最近一条记录」落在
/// 哪个星期几，时刻以系统给的最近记录时间为准；
/// 这不能倒推平时各星期的覆盖情况，某天落的
/// 指标少只说明很少有指标的最近记录停在那天，
/// 不说明那个星期几没数据；「暂无记录」不是授权开关清单，
/// 没有记录不等于测量正常，读取失败与无记录严格分开。
/// 无记录明说，不填零占比；缺天逐天点名，
/// 窗口外/今天/未来单列。
public enum SettingsDeepeningPhase13 {

    private static let labels = ["周一", "周二", "周三", "周四",
                                 "周五", "周六", "周日"]

    // MARK: - 导出星期几（本机报告导出记录）

    public struct ExportSegment: Equatable, Sendable, Identifiable {
        public let label: String
        public let exportCount: Int
        /// 有导出的天数（同日多次只算一天）。
        public let exportDays: Int
        /// 窗口内该星期的天数。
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

    public struct ExportWeekdayCalendar: Equatable, Sendable {
        /// 周一至周日固定序。
        public let segments: [ExportSegment]
        public let totalCount: Int
        public let outsideWindowCount: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 把本机导出记录按星期几看次数与导出天数。
    /// 只陈述导出习惯，不判断备份是否完整，
    /// 也不说明文件是否已分享保存。
    public static func exportWeekdayCalendar(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportWeekdayCalendar {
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

        var grouped: [[Date]] = Array(repeating: [], count: 7)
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
            summary = "近 90 个完整日没有导出记录，导出星期几无从统计。"
                + "本机只保留最近 20 次导出记录，没有记录不等于没导出过。"
                + note
        } else {
            let counts = segments.map(\.exportCount)
            var parts = ["近 90 个完整日共导出 \(inWindow.count) 次"]
            if counts.allSatisfy({ $0 > 0 }) {
                parts.append("周一至周日都有导出记录")
            }
            let missing = labels.enumerated().compactMap { index, label in
                counts[index] == 0 ? label : nil
            }
            if !missing.isEmpty {
                parts.append("\(missing.joined(separator: "、"))暂无导出记录")
            }
            summary = parts.joined(separator: " · ") + "。"
                + "只按星期几分，法定节假日与调休不识别；"
                + "各星期天数不同，条数与占全部比例不直接比多少，只看导出习惯；"
                + "本机只保留最近 20 次导出记录，"
                + "没有记录不等于当时没导出过；生成过文件不说明已分享"
                + "或已保存到别处，也不等于完整备份。"
                + note
        }

        return ExportWeekdayCalendar(
            segments: segments, totalCount: inWindow.count,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 覆盖星期几（指标最近记录落天）

    public struct CoverageSegment: Equatable, Sendable, Identifiable {
        public let label: String
        /// 最近一条记录落在这一天的指标数。
        public let metricCount: Int
        /// 窗口内该星期的天数。
        public let windowDays: Int
        /// 占窗口内落天指标百分比（四舍五入）；
        /// 窗口内无落天指标为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard metricCount > 0, let sharePercent else {
                return "\(label)（窗口内 \(windowDays) 天）：没有指标的最近记录停在这一天"
            }
            return "\(label)（窗口内 \(windowDays) 天）：\(metricCount) 项指标的"
                + "最近记录停在这一天 · 占窗口内落天指标的 \(sharePercent)%"
        }
    }

    public struct CoverageWeekdayCalendar: Equatable, Sendable {
        /// 周一至周日固定序。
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

    /// 各指标最近一条记录分别落在哪个星期几。
    /// 这是当前快照的落天分布，不能倒推平时各星期的
    /// 覆盖情况；只算近 90 个完整日，今天的
    /// 最近记录还没过完完整日，单列不进分布。
    public static func coverageWeekdayCalendar(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageWeekdayCalendar {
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

        var counts = Array(repeating: 0, count: 7)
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
            summary = "指标目录为空，暂时没有可统计的覆盖星期几。"
        } else if recordedDates.isEmpty {
            summary = "\(coverage.totalCount) 项指标目前都没有可用的"
                + "最近记录，看不了落天分布。没有记录不等于测量正常。"
        } else if inWindow.isEmpty {
            summary = "\(coverage.totalCount) 项指标里 "
                + "\(recordedDates.count) 项有记录，但最近记录都不在"
                + "近 90 个完整日窗口内，看不了落天分布；"
                + "这只说明最近记录不在窗口内，不说明哪一天没数据。"
        } else {
            var parts = ["\(coverage.totalCount) 项指标里 "
                + "\(recordedDates.count) 项有记录，其中 "
                + "\(inWindow.count) 项的最近记录在近 90 个完整日窗口内"]
            if counts.allSatisfy({ $0 > 0 }) {
                parts.append("周一至周日都有指标的最近记录")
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
                + "各星期天数不同，条数与占全部比例不直接比多少。"
                + "这里看的是当前快照里最近记录落在哪个星期几，"
                + "时刻以系统给的最近记录时间为准，不能倒推平时各星期"
                + "的覆盖情况；某天落的指标少，只说明很少有"
                + "指标的最近记录停在那天，不说明那个星期几没数据；"
                + "「暂无记录」可能是未授权读取，也可能是手表未产生"
                + "该项数据，系统不允许 App 区分，所以这里不是授权"
                + "开关清单；没有记录不等于测量正常。"
        }

        return CoverageWeekdayCalendar(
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

    /// 周一 0 至周日 6；weekday 组件显式判定，
    /// 不依赖 locale 一周起始日定义。
    private static func segmentIndex(of date: Date,
                                     calendar: Calendar) -> Int {
        let day = calendar.component(.weekday, from: date)
        return (day + 5) % 7
    }

    /// 窗口内各星期天数，逐日数，不假设固定比例。
    private static func windowDayCounts(start: Date, today: Date,
                                        calendar: Calendar) -> [Int] {
        var counts = Array(repeating: 0, count: 7)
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
