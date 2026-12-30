import Foundation

/// Build 270 身体全景四十期：完整度近175天对照与
/// 覆盖近175天对照。
/// 新口径（滚动对照）：近 175 个完整日
/// [今日-175 天, 今日) 与紧挨着的此前 175 个完整日
/// [今日-350 天, 今日-175 天) 两段对照，今天不进
/// 窗口。与七期周历（8 个完整自然周+本周至今
/// 单列）、十五期近30天对照（近 30 个完整日与
/// 此前 30 个完整日）、十六期近7天对照（近 7 个
/// 完整日与此前 7 个完整日）、十七期近14天对照
/// （近 14 个完整日与此前 14 个完整日）、十八期
/// 近21天对照（近 21 个完整日与此前 21 个完整日）、
/// 十九期近28天对照（近 28 个完整日与此前 28 个
/// 完整日）、二十期近35天对照（近 35 个完整日与
/// 此前 35 个完整日）、二十一期近42天对照（近 42 个
/// 完整日与此前 42 个完整日）、二十二期近49天对照
/// （近 49 个完整日与此前 49 个完整日）、二十三期
/// 近56天对照（近 56 个完整日与此前 56 个完整日）、
/// 二十四期近63天对照（近 63 个完整日与此前 63 个
/// 完整日）、二十五期近70天对照（近 70 个完整日与
/// 此前 70 个完整日）、二十六期近77天对照（近 77 个
/// 完整日与此前 77 个完整日）、二十七期近84天对照
/// （近 84 个完整日与此前 84 个完整日）、二十八期
/// 近91天对照（近 91 个完整日与此前 91 个完整日）、
/// 二十九期近98天对照（近 98 个完整日与此前 98 个
/// 完整日）、三十期近105天对照（近 105 个完整日与
/// 此前 105 个完整日）、三十一期近112天对照（近 112 个
/// 完整日与此前 112 个完整日）、三十二期近119天对照
/// （近 119 个完整日与此前 119 个完整日）、三十三期
/// 近126天对照（近 126 个完整日与此前 126 个完整日）、
/// 三十四期近133天对照（近 133 个完整日与此前 133 个
/// 完整日）、三十五期近140天对照（近 140 个完整日与
/// 此前 140 个完整日）、
/// 三十六期近147天对照（近 147 个完整日与
/// 此前 147 个完整日）、
/// 三十七期近154天对照（近 154 个完整日与
/// 此前 154 个完整日）、
/// 三十八期近161天对照（近 161 个完整日与
/// 此前 161 个完整日）、
/// 三十九期近168天对照（近 168 个完整日与
/// 此前 168 个完整日）
/// 明确区分：本期不按
/// 自然周切分、窗口长于近28天、近30天、近35天、
/// 近42天、近49天、近56天、近63天、近70天、近77天、
/// 近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天、近161天与近168天，
/// 只看最近
/// 两段等长中长窗；
/// 每段 175 天约二十五周，比 168 天窗稍稳、比 30 天窗
/// 记录更多但更不贴近最近，占比仍可能被连续二十二二十三周
/// 的记录左右，
/// 只看个大概。五类体征只读近 400 天、主睡眠只读
/// 近 186 天，350 天对照窗中五类体征都在读取窗
/// 内，但此前段最前面 164 天的主睡眠可能读不到，
/// 此前段完整度与覆盖可能低估，汇总与页面均明示。零点
/// 锚定的日汇总点归日日期明确，按归日所在段正常
/// 计入（与十一期时段口径单列排除不同）。任一段
/// 无记录时明说不能对照、该段百分比为 nil 不填零。
/// 两者都只描述记录齐不齐、覆盖到几天，不是健康
/// 分数；两段相差只提示记录习惯与佩戴差异，不代表
/// 身体状态，完整度低只说明记录少不等于身体差，
/// 缺失不等于正常，读取失败单独成态、不进分母。
public enum PanoramaDeepeningPhase40 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    /// 每段天数：近 175 个完整日与此前 175 个完整日。
    public static let segmentDays = 175

    /// 对照段（近段在前、此前段在后）。
    public enum Segment: CaseIterable, Equatable, Hashable {
        case recent
        case prior

        public var label: String {
            switch self {
            case .recent: return "近175天"
            case .prior: return "此前175天"
            }
        }
    }

    // MARK: - 完整度近175天对照（两段类·天占比）

    public struct CompletenessSegment: Equatable {
        public let segment: Segment
        /// 该段天数（恒为 175）。
        public let daysInWindow: Int
        /// 该段各类有记录天数之和（类·天，同类同日多点算一天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 175）。
        public let possibleCategoryDays: Int
        /// 该段完整度百分比；无可统计指标、或该段暂无
        /// 记录（不能对照）时为 nil，不填零。
        public let completenessPercent: Int?
        public let line: String
    }

    public struct CompletenessComparison: Equatable {
        /// 固定顺序：近175天、此前175天。
        public let segments: [CompletenessSegment]
        /// 两段内计入的记录点数（含零点锚定的日汇总点）。
        public let windowPoints: Int
        /// 两段外的记录点数（早于 350 天窗、今天与未来，已排除）。
        public let outsideWindowPoints: Int
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 近段减此前段的完整度差（未四舍五入百分点）；
        /// 任一段无记录或无可统计指标时为 nil（不能对照）。
        public let differencePoints: Double?
        public let summaryLine: String
    }

    /// 近 175 个完整日与此前 175 个完整日逐段算完整度
    /// （类·天占比），相差用未四舍五入值、渲染一位
    /// 小数个百分点，只描述不判哪段更好。
    public static func completenessRecent175Comparison(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CompletenessComparison {
        let scan = scanPoints(categories: categories, now: now,
                              calendar: calendar)
        let segments = Segment.allCases.map { segment
            -> CompletenessSegment in
            let days = scan.categoryDays[segment] ?? 0
            let possible = scan.usableCount * segmentDays
            let percentValue = (scan.usableCount > 0 && days > 0)
                ? percent(days, possible) : nil
            let line: String
            if scan.usableCount == 0 {
                line = "\(segment.label)：本轮没有可统计的指标，"
                    + "暂不能判断完整度（不等于没有记录）"
            } else if days == 0 {
                line = "\(segment.label)：这 175 个完整日里暂无记录，"
                    + "暂不能判断完整度（不填零，"
                    + "不等于没有记录）"
            } else {
                line = "\(segment.label)：完整度 \(percentValue ?? 0)%"
                    + "（记录 \(days)/\(possible) 类·天）"
            }
            return CompletenessSegment(
                segment: segment, daysInWindow: segmentDays,
                categoryDays: days,
                possibleCategoryDays: possible,
                completenessPercent: percentValue, line: line)
        }
        let recentDays = scan.categoryDays[.recent] ?? 0
        let priorDays = scan.categoryDays[.prior] ?? 0
        let possible = scan.usableCount * segmentDays
        let difference: Double? = (scan.usableCount > 0
                                   && recentDays > 0 && priorDays > 0)
            ? (Double(recentDays) - Double(priorDays))
                / Double(possible) * 100 : nil
        let summary: String
        if scan.usableCount == 0 {
            summary = "完整度近175天对照：本轮指标读取失败，"
                + "暂不能判断两段记录齐不齐"
                + "（不等于没有记录）。"
        } else if recentDays == 0 && priorDays == 0 {
            summary = "完整度近175天对照：近 350 个完整日里"
                + "暂无记录，两段都暂不能判断、不能对照"
                + "（不填零）；这不等于没有记录。完整度只"
                + "说明记录齐不齐，不是健康分数。"
        } else if recentDays == 0 || priorDays == 0 {
            let emptyLabel = recentDays == 0 ? "近175天" : "此前175天"
            summary = "完整度近175天对照：\(emptyLabel)暂无记录，"
                + "两段不能对照（无记录一段不填零，"
                + "不等于没有记录）。完整度只说明记录齐不齐，"
                + "不是健康分数，完整度低只说明记录少、"
                + "不等于身体差。"
        } else {
            let recentPercent = segments[0].completenessPercent ?? 0
            let priorPercent = segments[1].completenessPercent ?? 0
            let diff = difference ?? 0
            let direction = diff > 0 ? "高" : (diff < 0 ? "低" : "相同")
            var text = "完整度近175天对照：近175天完整度 "
                + "\(recentPercent)%（记录 \(recentDays)/\(possible) "
                + "类·天），此前175天 \(priorPercent)%"
                + "（记录 \(priorDays)/\(possible) 类·天）"
            if diff == 0 {
                text += "，两段相同，相差 0.0 个百分点"
            } else {
                text += "，近175天比此前175天\(direction)，相差 "
                    + "\(oneDecimal(abs(diff))) 个百分点"
            }
            summary = text + "。五类体征只读近 400 天、"
                + "主睡眠只读近 186 天，350 天对照窗中五类"
                + "体征都在读取窗内，但此前段最前面 164 天的"
                + "主睡眠可能读不到，此前段完整度可能低估；"
                + "相差只提示记录习惯与佩戴差异，"
                + "不代表身体状态；完整度只说明记录齐不齐，"
                + "不是健康分数，完整度低只说明记录少、"
                + "不等于身体差，缺失不等于正常；每段 175 天，占比仍可能被连续"
                + "二十二周左右的记录左右，只看个大概。"
        }
        return CompletenessComparison(
            segments: segments,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            readFailedCategoryNames: scan.failedNames,
            differencePoints: difference,
            summaryLine: summary)
    }

    // MARK: - 覆盖近175天对照（两段至少一类记录天数）

    public struct CoverageSegment: Equatable {
        public let segment: Segment
        /// 该段天数（恒为 175）。
        public let daysInWindow: Int
        /// 该段至少有一类记录的天数。
        public let recordedDays: Int
        /// 至少一类记录天数占该段 175 天百分比；无可
        /// 统计指标、或该段暂无记录（不能对照）时为
        /// nil，不填零。
        public let recordedPercent: Int?
        /// 该段至少有一天记录的指标类数。
        public let coveredCategories: Int
        /// 可统计指标类数（读取失败不进分母）。
        public let usableCategories: Int
        /// 该段一天记录都没有的指标名。
        public let uncoveredNames: [String]
        public let line: String
    }

    public struct CoverageComparison: Equatable {
        /// 固定顺序：近175天、此前175天。
        public let segments: [CoverageSegment]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let readFailedCategoryNames: [String]
        /// 近段减此前段的记录天数占比差（未四舍五入
        /// 百分点）；任一段无记录或无可统计指标时为
        /// nil（不能对照）。
        public let differencePoints: Double?
        public let summaryLine: String
    }

    /// 近 175 个完整日与此前 175 个完整日逐段看至少
    /// 一类记录的天数与占比，并列该段覆盖到几类。
    /// 任一段无记录时明说不能对照，不报占比 0%。
    public static func coverageRecent175Comparison(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CoverageComparison {
        let scan = scanPoints(categories: categories, now: now,
                              calendar: calendar)
        let segments = Segment.allCases.map { segment
            -> CoverageSegment in
            let recorded = scan.recordedDays[segment] ?? 0
            let coveredNames = scan.coveredNames[segment] ?? []
            let uncovered = scan.usableNames.filter {
                !coveredNames.contains($0)
            }
            let percentValue = (scan.usableCount > 0 && recorded > 0)
                ? percent(recorded, segmentDays) : nil
            let line: String
            if scan.usableCount == 0 {
                line = "\(segment.label)：本轮没有可统计的指标，"
                    + "暂不能判断覆盖（不等于没有记录）"
            } else if recorded == 0 {
                line = "\(segment.label)：这 175 个完整日里暂无记录，"
                    + "暂不能判断覆盖到几天（不填零，"
                    + "不等于没有记录）"
            } else {
                var text = "\(segment.label)：至少一类记录 "
                    + "\(recorded)/\(segmentDays) 天"
                    + "（\(percentValue ?? 0)%），覆盖 "
                    + "\(coveredNames.count)/\(scan.usableCount) 类"
                if !uncovered.isEmpty {
                    text += "；\(uncovered.joined(separator: "、"))"
                        + "该段暂无记录（缺失不等于正常）"
                }
                line = text
            }
            return CoverageSegment(
                segment: segment, daysInWindow: segmentDays,
                recordedDays: recorded,
                recordedPercent: percentValue,
                coveredCategories: coveredNames.count,
                usableCategories: scan.usableCount,
                uncoveredNames: uncovered, line: line)
        }
        let recentRecorded = scan.recordedDays[.recent] ?? 0
        let priorRecorded = scan.recordedDays[.prior] ?? 0
        let difference: Double? = (scan.usableCount > 0
                                   && recentRecorded > 0
                                   && priorRecorded > 0)
            ? (Double(recentRecorded) - Double(priorRecorded))
                / Double(segmentDays) * 100 : nil
        let summary: String
        if scan.usableCount == 0 {
            summary = "覆盖近175天对照：本轮指标读取失败，"
                + "暂不能判断两段覆盖到几天"
                + "（不等于没有记录）。"
        } else if recentRecorded == 0 && priorRecorded == 0 {
            summary = "覆盖近175天对照：近 350 个完整日里"
                + "暂无记录，两段都暂不能判断、不能对照"
                + "（不填零）；这不等于没有记录。覆盖只"
                + "说明记录到几天，不是健康分数。"
        } else if recentRecorded == 0 || priorRecorded == 0 {
            let emptyLabel = recentRecorded == 0 ? "近175天" : "此前175天"
            summary = "覆盖近175天对照：\(emptyLabel)暂无记录，"
                + "两段不能对照（无记录一段不填零，"
                + "不等于没有记录）。覆盖只说明记录到几天，"
                + "不是健康分数，缺失不等于正常。"
        } else {
            let recentPercent = segments[0].recordedPercent ?? 0
            let priorPercent = segments[1].recordedPercent ?? 0
            let diff = difference ?? 0
            let direction = diff > 0 ? "多" : (diff < 0 ? "少" : "相同")
            var text = "覆盖近175天对照：近175天至少一类记录 "
                + "\(recentRecorded)/\(segmentDays) 天"
                + "（\(recentPercent)%），此前175天 "
                + "\(priorRecorded)/\(segmentDays) 天"
                + "（\(priorPercent)%）"
            if diff == 0 {
                text += "，两段相同，相差 0.0 个百分点"
            } else {
                text += "，近175天比此前175天\(direction)，相差 "
                    + "\(oneDecimal(abs(diff))) 个百分点"
            }
            summary = text + "。五类体征只读近 400 天、"
                + "主睡眠只读近 186 天，350 天对照窗中五类"
                + "体征都在读取窗内，但此前段最前面 164 天的"
                + "主睡眠可能读不到，此前段覆盖可能低估；"
                + "相差只提示记录习惯与佩戴差异，"
                + "不代表身体状态；覆盖只说明记录到几天，"
                + "不是健康分数，某段没覆盖到只说明那段"
                + "没记录到，不等于身体异常，缺失不等于正常；"
                + "每段 175 天，占比仍可能被连续二十二二十三周的"
                + "记录左右，只看个大概。"
        }
        return CoverageComparison(
            segments: segments,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            readFailedCategoryNames: scan.failedNames,
            differencePoints: difference,
            summaryLine: summary)
    }

    // MARK: - 内部计算

    private struct Scan {
        let usableCount: Int
        let usableNames: [String]
        let failedNames: [String]
        let windowPoints: Int
        let outsideWindowPoints: Int
        /// 逐段类·天（同类同日只算一天）。
        let categoryDays: [Segment: Int]
        /// 逐段至少一类记录的天数。
        let recordedDays: [Segment: Int]
        /// 逐段有记录的指标名（按输入顺序）。
        let coveredNames: [Segment: [String]]
    }

    /// 扫一遍全部记录点：近段  [今日-175 天, 今日)、
    /// 此前段 [今日-350 天, 今日-175 天)，今天与未来、
    /// 350 天窗外单列；零点锚定的日汇总点按归日所在
    /// 段正常计入；非有限值剔除不计数。
    private static func scanPoints(categories: [CategoryInput],
                                   now: Date,
                                   calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let recentStart = calendar.date(byAdding: .day,
                                        value: -segmentDays,
                                        to: today) ?? today
        let windowStart = calendar.date(byAdding: .day,
                                        value: -2 * segmentDays,
                                        to: today) ?? today
        let usable = categories.filter { !$0.readFailed }
        var windowPoints = 0
        var outside = 0
        var categoryDays: [Segment: Int] = [:]
        var recordedDayKeys: [Segment: Set<String>] = [:]
        var coveredNames: [Segment: [String]] = [:]
        for category in usable {
            var seen: Set<String> = []
            var segmentsSeen: Set<Segment> = []
            for point in category.points where point.value.isFinite {
                let day = calendar.startOfDay(for: point.recordedAt)
                guard day >= windowStart && day < today else {
                    outside += 1
                    continue
                }
                windowPoints += 1
                let segment: Segment = day >= recentStart
                    ? .recent : .prior
                segmentsSeen.insert(segment)
                let dayKey = "\(day.timeIntervalSince1970)"
                recordedDayKeys[segment, default: []].insert(dayKey)
                let key = "\(segment.label)|\(dayKey)"
                if seen.insert(key).inserted {
                    categoryDays[segment, default: 0] += 1
                }
            }
            for segment in Segment.allCases
            where segmentsSeen.contains(segment) {
                coveredNames[segment, default: []].append(category.name)
            }
        }
        return Scan(
            usableCount: usable.count,
            usableNames: usable.map(\.name),
            failedNames: categories.filter(\.readFailed).map(\.name),
            windowPoints: windowPoints,
            outsideWindowPoints: outside,
            categoryDays: categoryDays,
            recordedDays: recordedDayKeys.mapValues(\.count),
            coveredNames: coveredNames)
    }

    private static func percent(_ numerator: Int,
                                _ denominator: Int) -> Int? {
        denominator > 0
            ? Int((Double(numerator) / Double(denominator) * 100).rounded())
            : nil
    }

    /// 百分点差渲染一位小数（相差本身用未四舍五入值）。
    private static func oneDecimal(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}
