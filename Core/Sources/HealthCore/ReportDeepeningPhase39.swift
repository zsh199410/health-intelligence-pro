import Foundation

/// Build 269 线A：报告三十九期收尾纯逻辑。
/// 完整度近168天对照（近 168 个完整日与紧挨着的
/// 此前 168 个完整日四类日指标类·天完整度对照）
/// 与归档近168天对照（同两段构成核对）。今天不进
/// 任一段，两段都是完整日，边界随日历滚动。
///
/// 与十五期近30天对照、十六期近7天对照、
/// 十七期近14天对照、十八期近21天对照、
/// 十九期近28天对照、二十期近35天对照、
/// 二十一期近42天对照、二十二期近49天对照、
/// 二十三期近56天对照、
/// 二十四期近63天对照、二十五期近70天对照、
/// 二十六期近77天对照、
/// 二十七期近84天对照、
/// 二十八期近91天对照、二十九期近98天对照、
/// 三十期近105天对照、三十一期近112天对照、
/// 三十二期近119天对照、
/// 三十三期近126天对照、
/// 三十四期近133天对照、
/// 三十五期近140天对照、
/// 三十六期近147天对照、
/// 三十七期近154天对照、
/// 三十八期近161天对照的区别：不按自然周（周一
/// 起始、本周至今单列）切分，窗口长于三十八期
/// 161 天窗与十五期 30 天窗：每段 168 天约二十四周，
/// 比 161 天窗稍稳、比 30 天窗记录更多但更不
/// 贴近最近，占比仍可能被连续二十一二十二周
/// 的记录左右，
/// 只看个大概。日汇总点虽锚定当日零点，但归日
/// 日期明确，按该日所在段正常计入，不排除、也
/// 不需要带真实时刻。页面睡眠只读近 186 天、
/// 其余三类读近 731 天，336 天对照窗此前段最前面
/// 150 天睡眠可能读不到，此前段完整度与归档构成
/// 可能低估，文案明示读窗。完整度只说明记录覆盖，
/// 不是健康分数，完整度低只说明记录少、不等于
/// 身体差；某段没记录不等于身体异常，缺失不等于
/// 正常，任一段无记录明说不能对照、不填零、不报
/// 相差；归档只核对分布、不判可归档，不生成新
/// 文件、不上传。把脉按真实测量日期分段，只展示、
/// 不作归档门槛。336 天窗口之前、今天与未来的
/// 记录单列计数排除。
public enum ReportDeepeningPhase39 {

    public static let segmentDays = 168

    /// 段序固定：近168天在前，此前168天在后。
    public static let segmentLabels = ["近168天", "此前168天"]

    // MARK: - 完整度近168天对照

    public struct CompletenessSegment: Equatable, Sendable {
        public let label: String
        public let daysInSegment: Int
        public let categoryDays: Int
        public let possibleCategoryDays: Int
        /// 该段无记录时为 nil（不能对照，不填零）。
        public let completenessPercent: Int?
        public let recordedDays: Int
        public let line: String
    }

    public struct CompletenessComparison: Equatable, Sendable {
        /// 近168天、此前168天固定序。
        public let segments: [CompletenessSegment]
        public let windowPoints: Int
        public let beforeWindowPoints: Int
        public let todayPoints: Int
        public let futurePoints: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessNote =
        "完整度近168天对照是睡眠、步数、静息心率、HRV 四类"
        + "日指标近 168 个完整日与此前 168 个完整日的类·天"
        + "完整度对照，只说明记录覆盖，不是健康分数；"
        + "今天不进任一段，边界随日历滚动、不按自然周切分，"
        + "窗口长于三十八期近161天对照与十五期近30天对照，"
        + "每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，"
        + "占比仍可能被连续二十一二十二周的记录左右，只看个大概。"
        + "日汇总点按归日日期计入所在段。睡眠只读近 186 天、"
        + "其余三类读近 731 天，336 天对照窗此前段最前面 150 天睡眠可能读不到、此前段完整度可能低估。"
        + "差只提示记录习惯与佩戴差异，不证明身体变化，"
        + "没记录不等于没发生，完整度低只说明记录少、"
        + "不等于身体差。"

    public static func completenessRolling168(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessComparison {
        let scan = scanPoints(inputs, now: now, calendar: calendar)
        let segments = segmentLabels.indices.map { index
            -> CompletenessSegment in
            let categoryDays = scan.categoryDayTotal(index)
            let possible = 4 * segmentDays
            let recorded = scan.recordedDays[index]?.count ?? 0
            let percentValue = categoryDays > 0
                ? percent(categoryDays, possible) : nil
            let label = segmentLabels[index]
            let line: String
            if categoryDays == 0 {
                line = "\(label)：暂无记录，暂不能判断该段完整度"
                    + "（缺失不等于正常，两段不能对照）。"
            } else {
                line = "\(label)：完整度 \(percentValue ?? 0)%"
                    + "（记录 \(categoryDays)/\(possible) 类·天，"
                    + "\(recorded)/\(segmentDays) 天"
                    + "至少一类有记录）。"
            }
            return CompletenessSegment(
                label: label, daysInSegment: segmentDays,
                categoryDays: categoryDays,
                possibleCategoryDays: possible,
                completenessPercent: percentValue,
                recordedDays: recorded, line: line)
        }
        let summary: String
        let recent = segments[0]
        let prior = segments[1]
        if recent.categoryDays == 0 && prior.categoryDays == 0 {
            summary = "完整度近168天对照：近 336 个完整日里"
                + "暂无记录，暂不能判断两段完整度；"
                + "这不等于没有发生。完整度只说明记录齐不齐，"
                + "不是健康分数。"
        } else if recent.categoryDays == 0
            || prior.categoryDays == 0 {
            let missing = recent.categoryDays == 0
                ? recent.label : prior.label
            summary = "完整度近168天对照：\(missing)暂无记录，"
                + "两段不能对照，不报相差；没记录不等于"
                + "那段没发生。完整度低只说明记录少、"
                + "不等于身体差，不是健康分数。"
        } else {
            // 相差用未四舍五入完整度，只描述不判哪段更好。
            let recentRaw = Double(recent.categoryDays)
                / Double(recent.possibleCategoryDays) * 100
            let priorRaw = Double(prior.categoryDays)
                / Double(prior.possibleCategoryDays) * 100
            let diff = recentRaw - priorRaw
            let relation: String
            if abs(diff) < 0.05 {
                relation = "两段完整度相同"
            } else if diff > 0 {
                relation = "近168天比此前168天高 "
                    + "\(String(format: "%.1f", diff)) 个百分点"
            } else {
                relation = "近168天比此前168天低 "
                    + "\(String(format: "%.1f", -diff)) 个百分点"
            }
            summary = "完整度近168天对照：\(relation)；"
                + "每段 168 天约二十四周，占比仍可能被连续二十一二十二周的记录左右，只看个大概；"
                + "差只提示记录习惯与佩戴差异，不代表身体状态；"
                + "完整度低只说明记录少、不等于身体差，"
                + "不是健康分数。"
        }
        return CompletenessComparison(
            segments: segments, windowPoints: scan.windowPoints,
            beforeWindowPoints: scan.beforeWindowPoints,
            todayPoints: scan.todayPoints,
            futurePoints: scan.futurePoints,
            summaryLine: summary, note: completenessNote)
    }

    // MARK: - 归档近168天对照

    public struct ArchiveSegment: Equatable, Sendable {
        public let label: String
        public let daysInSegment: Int
        public let sleepDays: Int
        public let stepsDays: Int
        public let restingDays: Int
        public let hrvDays: Int
        public let recordedDays: Int
        public let pulseCount: Int
        public let line: String
    }

    public struct ArchiveComparison: Equatable, Sendable {
        /// 近168天、此前168天固定序。
        public let segments: [ArchiveSegment]
        public let windowPoints: Int
        public let beforeWindowPoints: Int
        public let todayPoints: Int
        public let futurePoints: Int
        public let pulseBeforeWindow: Int
        public let pulseToday: Int
        public let pulseFuture: Int
        public let summaryLine: String
        public let note: String
    }

    public static let archiveNote =
        "归档近168天对照只核对近 168 个完整日与此前 168 个"
        + "完整日本机已有记录的构成，不判可归档、"
        + "不生成新文件、不上传；今天不进任一段，边界随"
        + "日历滚动、不按自然周切分，窗口长于三十八期近161天"
        + "对照与十五期近30天对照，每段 168 天约二十四周，"
        + "比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被"
        + "连续二十一二十二周的记录左右，只看个大概。日汇总点按归日日期"
        + "计入所在段；睡眠只读近 186 天、其余三类读近"
        + " 731 天，336 天对照窗此前段最前面 150 天睡眠可能读不到、此前段归档构成可能低估。没记录"
        + "不等于没发生，暂无不等于正常。把脉按真实测量"
        + "日期分段、只展示、不作归档门槛。"

    public static func archiveRolling168(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveComparison {
        let scan = scanPoints(inputs, now: now, calendar: calendar)
        let segments = segmentLabels.indices.map { index
            -> ArchiveSegment in
            let counts = scan.categoryDays[index] ?? [0, 0, 0, 0]
            let recorded = scan.recordedDays[index]?.count ?? 0
            let pulse = scan.pulseCounts[index] ?? 0
            let label = segmentLabels[index]
            let line: String
            if scan.categoryDayTotal(index) == 0 && pulse == 0 {
                line = "\(label)：暂无记录，把脉 0 次，"
                    + "暂不能判断该段归档构成"
                    + "（暂无不等于正常，两段不能对照）。"
            } else {
                line = "\(label)：睡眠 \(counts[0]) 天、"
                    + "步数 \(counts[1]) 天、静息心率 \(counts[2]) 天、"
                    + "HRV \(counts[3]) 天、把脉 \(pulse) 次"
                    + "（\(recorded)/\(segmentDays) 天"
                    + "至少一类有记录；只核对分布，不判可归档）。"
            }
            return ArchiveSegment(
                label: label, daysInSegment: segmentDays,
                sleepDays: counts[0], stepsDays: counts[1],
                restingDays: counts[2], hrvDays: counts[3],
                recordedDays: recorded, pulseCount: pulse, line: line)
        }
        let recent = segments[0]
        let prior = segments[1]
        let recentEmpty = scan.categoryDayTotal(0) == 0
            && recent.pulseCount == 0
        let priorEmpty = scan.categoryDayTotal(1) == 0
            && prior.pulseCount == 0
        let summary: String
        if recentEmpty && priorEmpty {
            summary = "归档近168天对照：近 336 个完整日里"
                + "暂无记录，暂不能判断两段归档构成；"
                + "这不等于没有发生，暂无不等于正常。"
        } else if recentEmpty || priorEmpty {
            let missing = recentEmpty ? recent.label : prior.label
            summary = "归档近168天对照：\(missing)暂无记录，"
                + "两段不能对照；没记录不等于那段没发生，"
                + "暂无不等于正常。只核对分布，不判可归档。"
        } else {
            summary = "归档近168天对照：近168天"
                + "\(recent.recordedDays)/\(segmentDays) 天、"
                + "此前168天\(prior.recordedDays)/\(segmentDays) 天"
                + "至少一类有记录，把脉近168天 \(recent.pulseCount) 次、"
                + "此前168天 \(prior.pulseCount) 次；只核对分布，"
                + "不判可归档。这只说明记录覆盖，不代表健康好坏。"
        }
        return ArchiveComparison(
            segments: segments, windowPoints: scan.windowPoints,
            beforeWindowPoints: scan.beforeWindowPoints,
            todayPoints: scan.todayPoints,
            futurePoints: scan.futurePoints,
            pulseBeforeWindow: scan.pulseBeforeWindow,
            pulseToday: scan.pulseToday,
            pulseFuture: scan.pulseFuture,
            summaryLine: summary, note: archiveNote)
    }

    // MARK: - 内部计算

    private struct Scan {
        let windowPoints: Int
        let beforeWindowPoints: Int
        let todayPoints: Int
        let futurePoints: Int
        let categoryDays: [Int: [Int]]
        let recordedDays: [Int: Set<Date>]
        let pulseCounts: [Int: Int]
        let pulseBeforeWindow: Int
        let pulseToday: Int
        let pulseFuture: Int

        func categoryDayTotal(_ segment: Int) -> Int {
            (categoryDays[segment] ?? []).reduce(0, +)
        }
    }

    /// 段 0 为 [今日-168 天, 今日)，段 1 为
    /// [今日-336 天, 今日-168 天)；零点日汇总锚点按归日
    /// 正常计入；非有限或非正值剔除不计数
    /// （同报告一至三十八期口径）。窗口之前、今天与
    /// 未来（晚于 now）单列计数排除。
    private static func scanPoints(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date, calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let recentStart = calendar.date(byAdding: .day,
                                        value: -segmentDays,
                                        to: today) ?? today
        let priorStart = calendar.date(byAdding: .day,
                                       value: -2 * segmentDays,
                                       to: today) ?? today
        func segmentIndex(of date: Date) -> Int? {
            let day = calendar.startOfDay(for: date)
            if day >= recentStart && day < today { return 0 }
            if day >= priorStart && day < recentStart { return 1 }
            return nil
        }
        let categories = [inputs.sleepHours, inputs.steps,
                          inputs.restingHeartRate, inputs.hrvSDNN]
        var windowPoints = 0
        var before = 0
        var todayCount = 0
        var future = 0
        var categoryDays: [Int: [Int]] = [:]
        var recordedDays: [Int: Set<Date>] = [:]
        for (index, values) in categories.enumerated() {
            var seen: Set<String> = []
            for value in values
            where value.value.isFinite && value.value > 0 {
                guard let segment = segmentIndex(of: value.date)
                else {
                    if value.date > now {
                        future += 1
                    } else if value.date >= today {
                        todayCount += 1
                    } else {
                        before += 1
                    }
                    continue
                }
                windowPoints += 1
                let day = calendar.startOfDay(for: value.date)
                recordedDays[segment, default: []].insert(day)
                let key = "\(segment)|\(day.timeIntervalSince1970)"
                if seen.insert(key).inserted {
                    var counts = categoryDays[segment] ?? [0, 0, 0, 0]
                    counts[index] += 1
                    categoryDays[segment] = counts
                }
            }
        }
        var pulseCounts: [Int: Int] = [:]
        var pulseBefore = 0
        var pulseToday = 0
        var pulseFuture = 0
        for session in inputs.pulseSessions {
            guard let segment = segmentIndex(of: session.date)
            else {
                if session.date > now {
                    pulseFuture += 1
                } else if session.date >= today {
                    pulseToday += 1
                } else {
                    pulseBefore += 1
                }
                continue
            }
            pulseCounts[segment, default: 0] += 1
        }
        return Scan(windowPoints: windowPoints,
                    beforeWindowPoints: before,
                    todayPoints: todayCount,
                    futurePoints: future,
                    categoryDays: categoryDays,
                    recordedDays: recordedDays,
                    pulseCounts: pulseCounts,
                    pulseBeforeWindow: pulseBefore,
                    pulseToday: pulseToday,
                    pulseFuture: pulseFuture)
    }

    private static func percent(_ numerator: Int,
                                _ denominator: Int) -> Int? {
        denominator > 0
            ? Int((Double(numerator) / Double(denominator) * 100).rounded())
            : nil
    }
}
