import Foundation

/// Build 269 线A：设置页三十九期收尾纯逻辑。
/// 导出近168天对照 / 覆盖近168天对照。
/// 口径：近168个完整日与紧挨着的此前168个完整日
/// 两段滚动对照，今天不进窗口，边界随日期滚动、
/// 不按自然周切分；与周历（自然周、周一起始加
/// 本周至今）、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、
/// 三十八期近161天对照
/// 明确区分，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天与近161天；每段
/// 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，
/// 占比仍可能被连续二十一二十二周的记录左右，只看个大概。
/// 真实时刻零点按所在日期归段，与十三、十四期
/// 归日口径一致。336 天窗口之前/今天/未来单列
/// 计数排除。
/// 导出时间是本机生成报告的真实时刻；本机只保留
/// 最近 20 次导出记录，没有记录不等于当时没导出过、
/// 也不等于数据丢失，生成过文件不等于已分享、已保存
/// 到别处，更不等于完整备份，只看导出习惯。
/// 覆盖只看当前快照里各指标「最近一条记录」落在
/// 哪一段，时刻以系统给的最近记录时间为准；
/// 这不能倒推平时各段的覆盖情况，某段落的指标少
/// 只说明很少有指标的最近记录停在那一段，不说明
/// 那段没数据、也不等于数据丢失；「暂无记录」不是
/// 授权开关清单，没有记录不等于测量正常，读取失败
/// 与无记录严格分开。主睡眠只读近 186 天，336 天
/// 对照窗此前段最前面 150 天的主睡眠可能读不到，
/// 此前段覆盖可能低估，汇总明示。
/// 任一段无记录明说该段没记录、两段不能对照、
/// 不报相差，占比 nil 不填零。相差用未四舍五入
/// 占比相减、渲染一位小数个百分点，只描述分布、
/// 不判断哪段更好。
public enum SettingsDeepeningPhase39 {

    private static let recentLabel = "近168天"
    private static let priorLabel = "此前168天"

    /// 两段边界：近168天为 [today-168, today)，
    /// 此前168天为 [today-336, today-168)。
    private struct Window {
        let today: Date
        let recentStart: Date
        let priorStart: Date
    }

    private static func window(now: Date,
                               calendar: Calendar) -> Window {
        let today = calendar.startOfDay(for: now)
        let recentStart = calendar.date(byAdding: .day, value: -168,
                                        to: today) ?? today
        let priorStart = calendar.date(byAdding: .day, value: -336,
                                       to: today) ?? today
        return Window(today: today, recentStart: recentStart,
                      priorStart: priorStart)
    }

    // MARK: - 导出近168天对照（本机报告导出记录）

    public struct ExportSegment: Equatable, Sendable, Identifiable {
        public let label: String
        public let exportCount: Int
        /// 有导出的天数（同日多次只算一天）。
        public let exportDays: Int
        /// 有导出天数占该段 168 天百分比（四舍五入）；
        /// 该段无导出为 nil，不填零。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard exportCount > 0, let sharePercent else {
                return "\(label)：没有导出记录"
            }
            return "\(label)：导出 \(exportCount) 次"
                + "（\(exportDays) 天） · 有导出天数占该段 168 天的 \(sharePercent)%"
        }
    }

    public struct ExportRolling168: Equatable, Sendable {
        /// 近168天在前、此前168天在后。
        public let segments: [ExportSegment]
        /// 近 336 个完整日窗口内导出总次数。
        public let totalCount: Int
        public let outsideWindowCount: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 把本机导出记录按近168天与此前168天对照次数、
    /// 导出天数与有导出占比。只陈述导出习惯，
    /// 不判断备份是否完整，也不说明文件是否已分享保存。
    public static func exportRolling168(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportRolling168 {
        let window = window(now: now, calendar: calendar)
        let recent = exportDates.filter {
            $0 >= window.recentStart && $0 < window.today
        }
        let prior = exportDates.filter {
            $0 >= window.priorStart && $0 < window.recentStart
        }
        let outsideWindowCount = exportDates.filter {
            $0 < window.priorStart
        }.count
        let todayExcluded = exportDates.filter {
            $0 >= window.today && $0 <= now
        }.count
        let futureExcluded = exportDates.filter { $0 > now }.count

        func segment(label: String, dates: [Date]) -> ExportSegment {
            let days = Set(dates.map {
                calendar.startOfDay(for: $0)
            }).count
            return ExportSegment(
                label: label,
                exportCount: dates.count,
                exportDays: days,
                sharePercent: dates.isEmpty
                    ? nil
                    : Int((Double(days) / 168 * 100).rounded()))
        }
        let segments = [segment(label: recentLabel, dates: recent),
                        segment(label: priorLabel, dates: prior)]

        var note = ""
        if outsideWindowCount > 0 {
            note += "另有 \(outsideWindowCount) 次在近 336 个完整日窗口之外，未计入。"
        }
        if todayExcluded > 0 {
            note += "今天的 \(todayExcluded) 次还没过完完整日，未计入。"
        }
        if futureExcluded > 0 {
            note += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }

        let caveat = "本机只保留最近 20 次导出记录，"
            + "没有记录不等于当时没导出过、也不等于数据丢失；"
            + "生成过文件不说明已分享或已保存到别处，"
            + "也不等于完整备份。"
        let summary: String
        if recent.isEmpty && prior.isEmpty {
            summary = "近 336 个完整日没有导出记录，"
                + "导出近168天对照无从统计。"
                + caveat + note
        } else if recent.isEmpty || prior.isEmpty {
            let emptyLabel = recent.isEmpty ? recentLabel : priorLabel
            summary = "近 336 个完整日共导出 \(recent.count + prior.count) 次"
                + "（近168天 \(recent.count) 次、此前168天 \(prior.count) 次）。"
                + "\(emptyLabel)没有导出记录，两段不能对照，不报相差；"
                + "没有记录不等于那段没导出过。"
                + caveat + note
        } else {
            let recentDays = segments[0].exportDays
            let priorDays = segments[1].exportDays
            let diff = (Double(recentDays) - Double(priorDays)) / 168 * 100
            let direction = diff > 0 ? "高" : (diff < 0 ? "低" : "相同")
            let diffText = String(format: "%.1f", abs(diff))
            summary = "近 336 个完整日共导出 \(recent.count + prior.count) 次"
                + "（近168天 \(recent.count) 次、此前168天 \(prior.count) 次）。"
                + "近168天有导出占比比此前168天\(direction) \(diffText) 个百分点，"
                + "只描述导出习惯，不判断哪段更好；"
                + "这是近168天与此前168天的滚动对照，不按自然周切分；每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十一二十二周的记录左右，只看个大概。"
                + caveat + note
        }

        return ExportRolling168(
            segments: segments,
            totalCount: recent.count + prior.count,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            summaryLine: summary)
    }

    // MARK: - 覆盖近168天对照（指标最近记录落段）

    public struct CoverageSegment: Equatable, Sendable, Identifiable {
        public let label: String
        /// 最近一条记录落在这一段的指标数。
        public let metricCount: Int
        /// 占近 336 个完整日内落段指标百分比（四舍五入）；
        /// 该段无落段指标或窗口内无落段指标为 nil。
        public let sharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard metricCount > 0, let sharePercent else {
                return "\(label)：没有指标的最近记录停在这一段"
            }
            return "\(label)：\(metricCount) 项指标的最近记录停在这一段"
                + " · 占近 336 个完整日内落段指标的 \(sharePercent)%"
        }
    }

    public struct CoverageRolling168: Equatable, Sendable {
        /// 近168天在前、此前168天在后。
        public let segments: [CoverageSegment]
        public let totalCount: Int
        public let recordedCount: Int
        /// 最近记录落在近 336 个完整日窗口内的指标数。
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

    /// 各指标最近一条记录分别落在近168天还是此前168天。
    /// 这是当前快照的落段分布，不能倒推平时各段的
    /// 覆盖情况；只算近 336 个完整日，今天的最近记录
    /// 还没过完完整日，单列不进分布。
    public static func coverageRolling168(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageRolling168 {
        let window = window(now: now, calendar: calendar)
        let recordedDates: [Date] = coverage.entries.compactMap { entry in
            guard case .recorded = entry.status else { return nil }
            return entry.recordedAt
        }
        let recentCount = recordedDates.filter {
            $0 >= window.recentStart && $0 < window.today
        }.count
        let priorCount = recordedDates.filter {
            $0 >= window.priorStart && $0 < window.recentStart
        }.count
        let inWindowCount = recentCount + priorCount
        let outsideWindowCount = recordedDates.filter {
            $0 < window.priorStart
        }.count
        let todayExcluded = recordedDates.filter {
            $0 >= window.today && $0 <= now
        }.count
        let futureExcluded = recordedDates.filter { $0 > now }.count

        func segment(label: String, count: Int) -> CoverageSegment {
            CoverageSegment(
                label: label,
                metricCount: count,
                sharePercent: count > 0 && inWindowCount > 0
                    ? Int((Double(count) / Double(inWindowCount) * 100)
                        .rounded())
                    : nil)
        }
        let segments = [segment(label: recentLabel, count: recentCount),
                        segment(label: priorLabel, count: priorCount)]

        var summary: String
        if coverage.totalCount == 0 {
            summary = "指标目录为空，暂时没有可统计的覆盖近168天对照。"
        } else if recordedDates.isEmpty {
            summary = "\(coverage.totalCount) 项指标目前都没有可用的"
                + "最近记录，看不了落段分布。没有记录不等于测量正常、"
                + "也不等于数据丢失。"
        } else if inWindowCount == 0 {
            summary = "\(coverage.totalCount) 项指标里 "
                + "\(recordedDates.count) 项有记录，但最近记录都不在"
                + "近 336 个完整日窗口内，看不了落段分布；"
                + "这只说明最近记录不在窗口内，不说明哪段没数据、"
                + "也不等于数据丢失。"
                + "主睡眠只读近 186 天，336 天对照窗此前段"
                + "最前面 150 天的主睡眠可能读不到，"
                + "此前段覆盖可能低估。"
        } else {
            summary = "\(coverage.totalCount) 项指标里 "
                + "\(recordedDates.count) 项有记录，其中 "
                + "\(inWindowCount) 项的最近记录在近 336 个完整日窗口内"
                + "（近168天 \(recentCount) 项、此前168天 \(priorCount) 项）。"
            if recentCount == 0 || priorCount == 0 {
                let emptyLabel = recentCount == 0
                    ? recentLabel : priorLabel
                summary += "\(emptyLabel)没有指标的最近记录，"
                    + "两段不能对照，不报相差；"
                    + "没有指标停在那一段不说明那段没数据。"
            } else {
                let diff = (Double(recentCount) - Double(priorCount))
                    / Double(inWindowCount) * 100
                let direction = diff > 0 ? "高" : (diff < 0 ? "低" : "相同")
                let diffText = String(format: "%.1f", abs(diff))
                summary += "近168天落段占比比此前168天\(direction) "
                    + "\(diffText) 个百分点，只描述落段分布，"
                    + "不判断哪段覆盖更好；"
                    + "这是近168天与此前168天的滚动对照，不按自然周切分；每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十一二十二周的记录左右，只看个大概。"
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
            summary += "这里看的是当前快照里最近记录落在哪一段，"
                + "时刻以系统给的最近记录时间为准，不能倒推平时各段"
                + "的覆盖情况；某段落的指标少，只说明很少有"
                + "指标的最近记录停在那一段，不说明那段没数据、"
                + "也不等于数据丢失；"
                + "「暂无记录」可能是未授权读取，也可能是手表未产生"
                + "该项数据，系统不允许 App 区分，所以这里不是授权"
                + "开关清单；没有记录不等于测量正常。"
                + "主睡眠只读近 186 天，336 天对照窗此前段"
                + "最前面 150 天的主睡眠可能读不到，"
                + "此前段覆盖可能低估。"
        }

        return CoverageRolling168(
            segments: segments,
            totalCount: coverage.totalCount,
            recordedCount: recordedDates.count,
            inWindowCount: inWindowCount,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            noRecordCount: coverage.noRecordCount,
            readFailedCount: coverage.readFailedCount,
            summaryLine: summary)
    }
}
