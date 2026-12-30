import Foundation

/// Build 144 线B：设置页十四期纯逻辑。
/// 导出月份 / 覆盖月份。
/// 口径：近 365 个完整日（今天不进窗口），一月至
/// 十二月逐月列、固定序，不同年份的同一个月合并
/// 计算；真实时刻零点按所在日期归月，与十三期
/// 归日口径一致。各月在窗口内的天数不同，条数与
/// 占全部比例不直接比多少，逐月给出窗口内该月
/// 天数。导出时间是本机生成报告的真实时刻；本机
/// 只保留最近 20 次导出记录，没有记录不等于当时
/// 没导出过、也不等于数据丢失，生成过文件不等于
/// 已分享、已保存到别处，更不等于完整备份，
/// 只看导出习惯。
/// 覆盖只看当前快照里各指标「最近一条记录」落在
/// 哪个月，时刻以系统给的最近记录时间为准；
/// 这不能倒推平时各月份的覆盖情况，某月落的
/// 指标少只说明很少有指标的最近记录停在那个月，
/// 不说明那个月没数据、也不等于数据丢失；
/// 「暂无记录」不是授权开关清单，没有记录不等于
/// 测量正常，读取失败与无记录严格分开。
/// 无记录明说，不填零占比；缺月逐月点名，
/// 窗口外/今天/未来单列。最高与最低占比相差用
/// 未四舍五入值，只描述分布、不判断哪个月更好。
public enum SettingsDeepeningPhase14 {

    private static let labels = ["一月", "二月", "三月", "四月",
                                 "五月", "六月", "七月", "八月",
                                 "九月", "十月", "十一月", "十二月"]

    // MARK: - 导出月份（本机报告导出记录）

    public struct ExportSegment: Equatable, Sendable, Identifiable {
        public let label: String
        public let exportCount: Int
        /// 有导出的天数（同日多次只算一天）。
        public let exportDays: Int
        /// 窗口内该月份的天数（跨年同月合并）。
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

    public struct ExportMonthCalendar: Equatable, Sendable {
        /// 一月至十二月固定序。
        public let segments: [ExportSegment]
        public let totalCount: Int
        public let outsideWindowCount: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 把本机导出记录按月份看次数与导出天数。
    /// 只陈述导出习惯，不判断备份是否完整，
    /// 也不说明文件是否已分享保存。
    public static func exportMonthCalendar(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportMonthCalendar {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -365,
                                  to: today) ?? today
        let inWindow = exportDates.filter { $0 >= start && $0 < today }
        let outsideWindowCount = exportDates.filter { $0 < start }.count
        let todayExcluded = exportDates.filter {
            $0 >= today && $0 <= now
        }.count
        let futureExcluded = exportDates.filter { $0 > now }.count
        let windowDays = windowDayCounts(start: start, today: today,
                                         calendar: calendar)

        var grouped: [[Date]] = Array(repeating: [], count: 12)
        for date in inWindow {
            grouped[monthIndex(of: date, calendar: calendar)].append(date)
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
            note += "另有 \(outsideWindowCount) 次在近 365 个完整日窗口之外，未计入。"
        }
        if todayExcluded > 0 {
            note += "今天的 \(todayExcluded) 次还没过完完整日，未计入。"
        }
        if futureExcluded > 0 {
            note += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }

        let summary: String
        if inWindow.isEmpty {
            summary = "近 365 个完整日没有导出记录，导出月份无从统计。"
                + "本机只保留最近 20 次导出记录，没有记录不等于没导出过、"
                + "也不等于数据丢失。"
                + note
        } else {
            let counts = segments.map(\.exportCount)
            var parts = ["近 365 个完整日共导出 \(inWindow.count) 次"]
            if counts.allSatisfy({ $0 > 0 }) {
                parts.append("一月至十二月都有导出记录")
            }
            let missing = labels.enumerated().compactMap { index, label in
                counts[index] == 0 ? label : nil
            }
            if !missing.isEmpty {
                parts.append("\(missing.joined(separator: "、"))暂无导出记录")
            }
            var text = parts.joined(separator: " · ") + "。"
            if let spread = spreadLine(counts: counts,
                                       total: inWindow.count) {
                text += spread + "。"
            } else {
                text += "只有一个月份有导出记录，不比较月份占比。"
            }
            summary = text
                + "各月天数不同，次数与占全部比例不直接比多少，"
                + "只看导出习惯；不同年份的同一个月合并计算；"
                + "本机只保留最近 20 次导出记录，"
                + "没有记录不等于当时没导出过、也不等于数据丢失；"
                + "生成过文件不说明已分享或已保存到别处，"
                + "也不等于完整备份。"
                + note
        }

        return ExportMonthCalendar(
            segments: segments, totalCount: inWindow.count,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 覆盖月份（指标最近记录落月）

    public struct CoverageSegment: Equatable, Sendable, Identifiable {
        public let label: String
        /// 最近一条记录落在这一月的指标数。
        public let metricCount: Int
        /// 窗口内该月份的天数（跨年同月合并）。
        public let windowDays: Int
        /// 占窗口内落月指标百分比（四舍五入）；
        /// 窗口内无落月指标为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard metricCount > 0, let sharePercent else {
                return "\(label)（窗口内 \(windowDays) 天）：没有指标的最近记录停在这一月"
            }
            return "\(label)（窗口内 \(windowDays) 天）：\(metricCount) 项指标的"
                + "最近记录停在这一月 · 占窗口内落月指标的 \(sharePercent)%"
        }
    }

    public struct CoverageMonthCalendar: Equatable, Sendable {
        /// 一月至十二月固定序。
        public let segments: [CoverageSegment]
        public let totalCount: Int
        public let recordedCount: Int
        /// 最近记录落在近 365 个完整日窗口内的指标数。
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

    /// 各指标最近一条记录分别落在哪个月。
    /// 这是当前快照的落月分布，不能倒推平时各月份的
    /// 覆盖情况；只算近 365 个完整日，今天的
    /// 最近记录还没过完完整日，单列不进分布。
    public static func coverageMonthCalendar(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageMonthCalendar {
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -365,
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

        var counts = Array(repeating: 0, count: 12)
        for date in inWindow {
            counts[monthIndex(of: date, calendar: calendar)] += 1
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
            summary = "指标目录为空，暂时没有可统计的覆盖月份。"
        } else if recordedDates.isEmpty {
            summary = "\(coverage.totalCount) 项指标目前都没有可用的"
                + "最近记录，看不了落月分布。没有记录不等于测量正常、"
                + "也不等于数据丢失。"
        } else if inWindow.isEmpty {
            summary = "\(coverage.totalCount) 项指标里 "
                + "\(recordedDates.count) 项有记录，但最近记录都不在"
                + "近 365 个完整日窗口内，看不了落月分布；"
                + "这只说明最近记录不在窗口内，不说明哪个月没数据、"
                + "也不等于数据丢失。"
        } else {
            var parts = ["\(coverage.totalCount) 项指标里 "
                + "\(recordedDates.count) 项有记录，其中 "
                + "\(inWindow.count) 项的最近记录在近 365 个完整日窗口内"]
            if counts.allSatisfy({ $0 > 0 }) {
                parts.append("一月至十二月都有指标的最近记录")
            }
            let missing = labels.enumerated().compactMap { index, label in
                counts[index] == 0 ? label : nil
            }
            if !missing.isEmpty {
                parts.append("\(missing.joined(separator: "、"))暂无指标的最近记录")
            }
            summary = parts.joined(separator: " · ") + "。"
            if let spread = spreadLine(counts: counts,
                                       total: inWindow.count) {
                summary += spread + "。"
            } else {
                summary += "只有一个月份有指标的最近记录，不比较月份占比。"
            }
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
            summary += "各月天数不同，条数与占全部比例不直接比多少；"
                + "不同年份的同一个月合并计算。"
                + "这里看的是当前快照里最近记录落在哪个月，"
                + "时刻以系统给的最近记录时间为准，不能倒推平时各月份"
                + "的覆盖情况；某月落的指标少，只说明很少有"
                + "指标的最近记录停在那个月，不说明那个月没数据、"
                + "也不等于数据丢失；"
                + "「暂无记录」可能是未授权读取，也可能是手表未产生"
                + "该项数据，系统不允许 App 区分，所以这里不是授权"
                + "开关清单；没有记录不等于测量正常。"
        }

        return CoverageMonthCalendar(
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

    /// 一月 0 至十二月 11；month 组件显式判定，
    /// 不同年份的同一个月合并。
    private static func monthIndex(of date: Date,
                                   calendar: Calendar) -> Int {
        calendar.component(.month, from: date) - 1
    }

    /// 窗口内各月天数，逐日数，不假设固定比例；
    /// 跨年的同一个月天数合并。
    private static func windowDayCounts(start: Date, today: Date,
                                        calendar: Calendar) -> [Int] {
        var counts = Array(repeating: 0, count: 12)
        var day = start
        while day < today {
            counts[monthIndex(of: day, calendar: calendar)] += 1
            guard let next = calendar.date(byAdding: .day, value: 1,
                                           to: day) else { break }
            day = next
        }
        return counts
    }

    /// 有记录月份之间占比最高与最低的相差描述。并列取序先把
    /// 占比四舍五入到千分位再比（避免浮点误差把并列拆开），
    /// 相差用未四舍五入的最高、最低占比相减，渲染一位小数
    /// 个百分点，只描述不判哪个月更好。有记录月份不足两个
    /// 时为 nil，不硬凑比较。
    private static func spreadLine(counts: [Int], total: Int) -> String? {
        let recorded = counts.enumerated().filter { $0.element > 0 }
        guard recorded.count >= 2, total > 0 else { return nil }
        let fractions = recorded.map {
            (label: labels[$0.offset],
             fraction: Double($0.element) / Double(total))
        }
        let rounded = fractions.map {
            (label: $0.label, fraction: $0.fraction,
             key: ($0.fraction * 1000).rounded() / 1000)
        }
        guard let highestKey = rounded.map(\.key).max(),
              let lowestKey = rounded.map(\.key).min(),
              let highestRaw = fractions.map(\.fraction).max(),
              let lowestRaw = fractions.map(\.fraction).min()
        else { return nil }
        let diff = String(format: "%.1f", (highestRaw - lowestRaw) * 100)
        if highestKey == lowestKey {
            return "各有记录月份占全部比例相同，相差 \(diff) 个百分点，只描述分布"
        }
        let highest = rounded.filter { $0.key == highestKey }
            .map(\.label).joined(separator: "、")
        let lowest = rounded.filter { $0.key == lowestKey }
            .map(\.label).joined(separator: "、")
        return "占全部比例最高的是\(highest)，最低的是\(lowest)，"
            + "相差 \(diff) 个百分点，只描述分布"
    }

    private static func sharePercent(count: Int, total: Int) -> Int? {
        guard total > 0 else { return nil }
        return Int((Double(count) / Double(total) * 100).rounded())
    }
}
