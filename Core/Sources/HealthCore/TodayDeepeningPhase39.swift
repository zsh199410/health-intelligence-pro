import Foundation

/// Build 268 线A：今日页三十九期纯逻辑（步数近168天对照 +
/// 能量近168天对照）。近 168 个完整日与紧挨着的此前
/// 168 个完整日两段对照，今天不进窗口；336 天窗口之前、
/// 今天与未来的记录单列计数排除。
///
/// 与十五期近30天对照、十六期近7天对照、十七期
/// 近14天对照、十八期近21天对照、十九期近28天、
/// 二十期近35天、二十一期近42天、二十二期近49天、
/// 二十三期近56天、二十四期近63天、
/// 二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照的区别：
/// 各期段长分别为 30/7/14/21/28/35/42/49/56/63/70/77/84/91/98/105/112/119/126/133/140/147/154/161 天；
/// 本期每段 168 天约二十四周，窗口长于近28天、近30天、
/// 近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天与近161天，
/// 边界随日期移动、
/// 不按自然周切分。
/// 比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，
/// 中位数仍可能被连续二十一二十二周的记录左右，只看个大概。
/// 步数/活动能量趋势输入虽是零点锚定的日汇总点，
/// 但归日日期明确，按归日所在段正常计入，
/// 不排除、也不需要带真实时刻。
///
/// 口径不变：步数与活动能量均为每日累计量；两段之间
/// 差多与天气、作息、佩戴和是否带手机有关，不证明
/// 身体变化、不代表活动够不够、不判断哪段更好，
/// 也不套任何外部步数或能量目标；有记录天数不同时，
/// 天数少的一段中位数易被单日记录左右；任一段
/// 没记录时明说不能对照、不填零，没记录不代表
/// 那段没活动，只和自己的历史比。
public enum TodayDeepeningPhase39 {

    /// 段序固定：近168天、此前168天。
    public static let segmentLabels = ["近168天", "此前168天"]

    // MARK: - 步数近168天对照

    public struct StepsSegment: Equatable, Sendable, Identifiable {
        public let label: String
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public let minValue: Double?
        public let maxValue: Double?
        public var id: String { label }
        public var lineText: String {
            guard let medianValue else {
                return "\(label)：暂无步数记录，"
                    + "暂不能判断该段步数"
                    + "（没记录不代表那段没活动）"
            }
            return "\(label)：有记录 \(recordedDays)/168 天 · "
                + "\(pointCount) 条 · 中位数 "
                + "\(formatNumber(medianValue)) 步 · 范围 "
                + "\(formatNumber(minValue ?? medianValue)) 至 "
                + "\(formatNumber(maxValue ?? medianValue)) 步"
        }
    }

    public struct StepsRolling168: Equatable, Sendable {
        /// 近168天、此前168天固定序。
        public let segments: [StepsSegment]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let todayPoints: Int
        public let futurePoints: Int
        public let summaryLine: String
    }

    /// 近 168 个完整日与此前 168 个完整日步数中位数对照；
    /// 日汇总零点锚点按归日所在段计入。
    public static func stepsRolling168(
        points: [TrendPoint], now: Date, calendar: Calendar)
        -> StepsRolling168 {
        let scan = segmentScan(points, now: now, calendar: calendar)
        let segments = segmentLabels.enumerated().map { index, label in
            StepsSegment(label: label,
                         recordedDays: scan.recordedDays[index],
                         pointCount: scan.values[index].count,
                         medianValue: median(scan.values[index]),
                         minValue: scan.values[index].min(),
                         maxValue: scan.values[index].max())
        }
        var summary: String
        if scan.windowPoints > 0 {
            summary = "步数近168天对照：近 168 个完整日与紧挨着的此前 168 个完整日对照，今天不进窗口，日汇总点按归日所在段计入；这是滚动窗口，和十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照口径不同；每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，中位数仍可能被连续二十一二十二周的记录左右，只看个大概。"
            summary += comparisonText(
                recent: segments[0].medianValue,
                prior: segments[1].medianValue,
                recentDays: segments[0].recordedDays,
                priorDays: segments[1].recordedDays,
                unit: "步", subject: "步数")
        } else {
            summary = "步数近168天对照：近 336 个完整日暂无步数记录，暂不能对照；没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "步数是每日累计量；差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够，也不判断哪段更好。"
        summary += notesText(scan)
        return StepsRolling168(
            segments: segments,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            todayPoints: scan.todayPoints,
            futurePoints: scan.futurePoints,
            summaryLine: summary)
    }

    // MARK: - 能量近168天对照

    public struct EnergySegment: Equatable, Sendable, Identifiable {
        public let label: String
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public let minValue: Double?
        public let maxValue: Double?
        public var id: String { label }
        public var lineText: String {
            guard let medianValue else {
                return "\(label)：暂无活动能量记录，"
                    + "暂不能判断该段活动能量"
                    + "（没记录不代表那段没活动）"
            }
            return "\(label)：有记录 \(recordedDays)/168 天 · "
                + "\(pointCount) 条 · 中位数 "
                + "\(formatNumber(medianValue)) 千卡 · 范围 "
                + "\(formatNumber(minValue ?? medianValue)) 至 "
                + "\(formatNumber(maxValue ?? medianValue)) 千卡"
        }
    }

    public struct EnergyRolling168: Equatable, Sendable {
        /// 近168天、此前168天固定序。
        public let segments: [EnergySegment]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let todayPoints: Int
        public let futurePoints: Int
        public let summaryLine: String
    }

    /// 近 168 个完整日与此前 168 个完整日活动能量中位数
    /// 对照；日汇总零点锚点按归日所在段计入。
    public static func energyRolling168(
        points: [TrendPoint], now: Date, calendar: Calendar)
        -> EnergyRolling168 {
        let scan = segmentScan(points, now: now, calendar: calendar)
        let segments = segmentLabels.enumerated().map { index, label in
            EnergySegment(label: label,
                          recordedDays: scan.recordedDays[index],
                          pointCount: scan.values[index].count,
                          medianValue: median(scan.values[index]),
                          minValue: scan.values[index].min(),
                          maxValue: scan.values[index].max())
        }
        var summary: String
        if scan.windowPoints > 0 {
            summary = "能量近168天对照：近 168 个完整日与紧挨着的此前 168 个完整日对照，今天不进窗口，日汇总点按归日所在段计入；这是滚动窗口，和十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照口径不同；每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，中位数仍可能被连续二十一二十二周的记录左右，只看个大概。"
            summary += comparisonText(
                recent: segments[0].medianValue,
                prior: segments[1].medianValue,
                recentDays: segments[0].recordedDays,
                priorDays: segments[1].recordedDays,
                unit: "千卡", subject: "活动能量")
        } else {
            summary = "能量近168天对照：近 336 个完整日暂无活动能量记录，暂不能对照；没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "活动能量是每日累计量；差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够，也不判断哪段更好。"
        summary += notesText(scan)
        return EnergyRolling168(
            segments: segments,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            todayPoints: scan.todayPoints,
            futurePoints: scan.futurePoints,
            summaryLine: summary)
    }

    // MARK: - 内部

    /// 两段归组结果；零点日汇总点按归日所在段计入，
    /// 336 天窗口之前、今天与未来单列。
    private struct SegmentScan {
        /// 两段记录点的值（近168天、此前168天固定序）。
        let values: [[Double]]
        /// 两段有记录天数（同日多点算一天）。
        let recordedDays: [Int]
        let windowPoints: Int
        let outsideWindowPoints: Int
        let todayPoints: Int
        let futurePoints: Int
    }

    private static func segmentScan(_ points: [TrendPoint], now: Date,
                                    calendar: Calendar) -> SegmentScan {
        let today = calendar.startOfDay(for: now)
        let recentStart = calendar.date(byAdding: .day, value: -168,
                                        to: today) ?? today
        let priorStart = calendar.date(byAdding: .day, value: -336,
                                       to: today) ?? today
        var values: [[Double]] = [[], []]
        var days: [Set<Date>] = [[], []]
        var windowPoints = 0
        var outside = 0
        var todayCount = 0
        var future = 0
        for point in points where point.value.isFinite && point.value >= 0 {
            if point.recordedAt > now {
                future += 1
                continue
            }
            let day = calendar.startOfDay(for: point.recordedAt)
            if day >= today {
                todayCount += 1
            } else if day >= recentStart {
                windowPoints += 1
                values[0].append(point.value)
                days[0].insert(day)
            } else if day >= priorStart {
                windowPoints += 1
                values[1].append(point.value)
                days[1].insert(day)
            } else {
                outside += 1
            }
        }
        return SegmentScan(values: values,
                           recordedDays: days.map(\.count),
                           windowPoints: windowPoints,
                           outsideWindowPoints: outside,
                           todayPoints: todayCount,
                           futurePoints: future)
    }

    /// 两段中位数相差带方向只描述不判哪段更好；
    /// 任一段无记录明说不能对照、不报相差；
    /// 有记录天数不同明示中位数易被单日左右。
    private static func comparisonText(
        recent: Double?, prior: Double?,
        recentDays: Int, priorDays: Int,
        unit: String, subject: String) -> String {
        guard let recent, let prior else {
            let missing = recent == nil ? "近168天" : "此前168天"
            return "\(missing)暂无\(subject)记录，两段不能对照，"
                + "不报相差（没记录不代表那段没活动）。"
        }
        var text: String
        let difference = recent - prior
        if formatNumber(abs(difference)) == "0" {
            text = "两段中位数相同（\(formatNumber(recent)) \(unit)）。"
        } else if difference > 0 {
            text = "近168天中位数 \(formatNumber(recent)) \(unit)、"
                + "此前168天 \(formatNumber(prior)) \(unit)，"
                + "近168天高约 \(formatNumber(difference)) \(unit)。"
        } else {
            text = "近168天中位数 \(formatNumber(recent)) \(unit)、"
                + "此前168天 \(formatNumber(prior)) \(unit)，"
                + "近168天低约 \(formatNumber(-difference)) \(unit)。"
        }
        if recentDays != priorDays {
            text += "两段有记录天数不同（近168天 \(recentDays) 天、"
                + "此前168天 \(priorDays) 天），天数少的一段"
                + "中位数易被单日记录左右。"
        }
        return text
    }

    private static func notesText(_ scan: SegmentScan) -> String {
        var parts: [String] = []
        if scan.outsideWindowPoints > 0 {
            parts.append("\(scan.outsideWindowPoints) 条记录在"
                + "近 336 个完整日窗口之前")
        }
        if scan.todayPoints > 0 {
            parts.append("\(scan.todayPoints) 条是今天的记录"
                + "（今天还没过完，不进对照）")
        }
        if scan.futurePoints > 0 {
            parts.append("\(scan.futurePoints) 条记录时间在未来")
        }
        guard !parts.isEmpty else { return "" }
        return parts.joined(separator: "；") + "，均未计入。"
    }

    private static func median(_ values: [Double]) -> Double? {
        let sorted = values.filter { $0.isFinite }.sorted()
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    static func formatNumber(_ value: Double) -> String {
        if value == value.rounded() && abs(value) < 1_000_000 {
            return String(Int(value))
        }
        return String(format: "%.0f", value)
    }
}
