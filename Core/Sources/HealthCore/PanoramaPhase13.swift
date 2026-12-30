import Foundation

/// Build 135 身体全景十三期：完整度星期几与
/// 覆盖星期几。窗口为近 90 个完整日，今天不进
/// 分母；按周一至周日逐天分开看（与一周起始日
/// 设置无关，法定节假日与调休不在此口径内，
/// 明示只按星期几分）。
///
/// 与十二期工作日周末的区别：本期不再把周一至
/// 周五、周六周日各并成一边，而是七天逐天列，
/// 窗口内各星期出现的天数不同、分母逐天分开算。
/// 零点锚定的日汇总点归日日期明确，按该日是
/// 星期几正常计入，不排除、也不需要带真实时刻。
/// 两者都只描述记录齐不齐、覆盖到几类，不是健康
/// 分数；星期之间差只提示记录习惯与佩戴差异，
/// 不代表身体状态，某天没记录不等于身体异常，
/// 缺失不等于正常，读取失败单独成态、不进分母。
public enum PanoramaPhase13 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    /// 统计窗口：近 90 个完整日（算到昨日）。
    public static let windowDays = 90

    public enum Weekday: String, CaseIterable, Equatable, Hashable {
        case monday
        case tuesday
        case wednesday
        case thursday
        case friday
        case saturday
        case sunday

        public var label: String {
            switch self {
            case .monday: return "周一"
            case .tuesday: return "周二"
            case .wednesday: return "周三"
            case .thursday: return "周四"
            case .friday: return "周五"
            case .saturday: return "周六"
            case .sunday: return "周日"
            }
        }

        /// 按本地星期归类（Calendar weekday：周日为 1）。
        static func of(date: Date, calendar: Calendar) -> Weekday {
            switch calendar.component(.weekday, from: date) {
            case 2: return .monday
            case 3: return .tuesday
            case 4: return .wednesday
            case 5: return .thursday
            case 6: return .friday
            case 7: return .saturday
            default: return .sunday
            }
        }
    }

    // MARK: - 完整度星期几（逐天类·天占比）

    public struct CompletenessWeekday: Equatable {
        public let weekday: Weekday
        /// 窗口内该星期出现的天数（各星期天数不同，分母分开算）。
        public let daysInWindow: Int
        /// 该星期各类有记录天数之和（类·天，同类同日多点算一天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 该星期天数）。
        public let possibleCategoryDays: Int
        /// 该星期完整度百分比；无可统计指标或窗口内全无
        /// 记录时为 nil（暂不能判断，不报 0%）。
        public let completenessPercent: Int?
        public let line: String
    }

    public struct CompletenessWeekdayCalendar: Equatable {
        /// 固定顺序：周一至周日。
        public let weekdays: [CompletenessWeekday]
        /// 窗口内计入的记录点数（含零点锚定的日汇总点）。
        public let windowPoints: Int
        /// 窗口外的记录点数（早于窗口、今天与未来，已排除）。
        public let outsideWindowPoints: Int
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        public let summaryLine: String
    }

    /// 近 90 个完整日按星期几逐天算完整度（类·天占比，
    /// 各星期分母按各自天数分开算，不直接比类·天多少）。
    public static func completenessWeekdayCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CompletenessWeekdayCalendar {
        let scan = scanPoints(categories: categories, now: now,
                              calendar: calendar)
        let totalCategoryDays = Weekday.allCases.reduce(0) {
            $0 + (scan.categoryDays[$1] ?? 0)
        }
        let weekdays = Weekday.allCases.map { day -> CompletenessWeekday in
            let days = scan.categoryDays[day] ?? 0
            let possible = scan.usableCount * (scan.daysInWindow[day] ?? 0)
            let percentValue = (scan.usableCount > 0
                                && totalCategoryDays > 0)
                ? percent(days, possible) : nil
            let line: String
            if scan.usableCount == 0 {
                line = "\(day.label)：本轮没有可统计的指标，"
                    + "暂不能判断完整度（不等于没有记录）"
            } else if totalCategoryDays == 0 {
                line = "\(day.label)：近 \(windowDays) 个完整日里"
                    + "暂无记录，暂不能判断完整度"
                    + "（不等于没有记录）"
            } else if days == 0 {
                line = "\(day.label)：近 \(windowDays) 个完整日里"
                    + "没有记录，完整度 0%"
                    + "（缺失不等于正常）"
            } else {
                line = "\(day.label)：完整度 \(percentValue ?? 0)%"
                    + "（记录 \(days)/\(possible) 类·天，"
                    + "窗口内 \(scan.daysInWindow[day] ?? 0) 天）"
            }
            return CompletenessWeekday(
                weekday: day,
                daysInWindow: scan.daysInWindow[day] ?? 0,
                categoryDays: days,
                possibleCategoryDays: possible,
                completenessPercent: percentValue, line: line)
        }
        let summary: String
        if scan.usableCount == 0 {
            summary = "完整度星期几：本轮指标读取失败，"
                + "暂不能判断各星期记录齐不齐"
                + "（不等于没有记录）。"
        } else if totalCategoryDays == 0 {
            summary = "完整度星期几：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断各星期完整度；"
                + "这不等于没有记录。完整度只说明记录齐不齐，"
                + "不是健康分数。"
        } else {
            let values = weekdays.map { $0.completenessPercent ?? 0 }
            let highest = values.max() ?? 0
            let lowest = values.min() ?? 0
            var text = "完整度星期几：近 \(windowDays) 个完整日里"
            if highest == lowest {
                text += "周一至周日完整度都是 \(highest)%"
            } else {
                text += "完整度最高的是"
                    + tiedLabels(weekdays.map(\.weekday), values, highest)
                    + "（\(highest)%）、最低的是"
                    + tiedLabels(weekdays.map(\.weekday), values, lowest)
                    + "（\(lowest)%），相差 \(highest - lowest) 个百分点"
            }
            summary = text + "。各星期天数不同、已按各自天数算占比；"
                + "差只提示记录习惯与佩戴差异，不代表身体状态；"
                + "完整度只说明记录齐不齐，不是健康分数。"
        }
        return CompletenessWeekdayCalendar(
            weekdays: weekdays,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            readFailedCategoryNames: scan.failedNames,
            summaryLine: summary)
    }

    // MARK: - 覆盖星期几（逐天覆盖到几类）

    public struct CoverageWeekday: Equatable {
        public let weekday: Weekday
        /// 窗口内该星期出现的天数。
        public let daysInWindow: Int
        /// 该星期至少有一天记录的指标类数。
        public let coveredCategories: Int
        /// 可统计指标类数（读取失败不进分母）。
        public let usableCategories: Int
        /// 覆盖类数占可统计类数百分比；无可统计指标或
        /// 窗口内全无记录时为 nil。
        public let coveragePercent: Int?
        /// 该星期一天记录都没有的指标名。
        public let uncoveredNames: [String]
        public let line: String
    }

    public struct CoverageWeekdayCalendar: Equatable {
        /// 固定顺序：周一至周日。
        public let weekdays: [CoverageWeekday]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let readFailedCategoryNames: [String]
        public let summaryLine: String
    }

    /// 近 90 个完整日按星期几逐天看覆盖到几类：该星期
    /// 至少有一天记录算覆盖到。窗口内全无记录时明说
    /// 暂不能判断，不报覆盖 0 类。
    public static func coverageWeekdayCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CoverageWeekdayCalendar {
        let scan = scanPoints(categories: categories, now: now,
                              calendar: calendar)
        let hasRecords = scan.windowPoints > 0
        let weekdays = Weekday.allCases.map { day -> CoverageWeekday in
            let coveredNames = scan.coveredNames[day] ?? []
            let uncovered = scan.usableNames.filter {
                !coveredNames.contains($0)
            }
            let percentValue = (scan.usableCount > 0 && hasRecords)
                ? percent(coveredNames.count, scan.usableCount) : nil
            let line: String
            if scan.usableCount == 0 {
                line = "\(day.label)：本轮没有可统计的指标，"
                    + "暂不能判断覆盖（不等于没有记录）"
            } else if !hasRecords {
                line = "\(day.label)：近 \(windowDays) 个完整日里"
                    + "暂无记录，暂不能判断覆盖到几类"
                    + "（不等于没有记录）"
            } else if coveredNames.isEmpty {
                line = "\(day.label)：\(scan.usableCount) 类指标"
                    + "都没有记录，覆盖 0 类"
                    + "（缺失不等于正常）"
            } else {
                var text = "\(day.label)：覆盖 \(coveredNames.count)/"
                    + "\(scan.usableCount) 类（\(percentValue ?? 0)%）"
                if !uncovered.isEmpty {
                    text += "；\(uncovered.joined(separator: "、"))"
                        + "该星期暂无记录（缺失不等于正常）"
                }
                line = text
            }
            return CoverageWeekday(
                weekday: day,
                daysInWindow: scan.daysInWindow[day] ?? 0,
                coveredCategories: coveredNames.count,
                usableCategories: scan.usableCount,
                coveragePercent: percentValue,
                uncoveredNames: uncovered, line: line)
        }
        let summary: String
        if scan.usableCount == 0 {
            summary = "覆盖星期几：本轮指标读取失败，"
                + "暂不能判断各星期覆盖到几类"
                + "（不等于没有记录）。"
        } else if !hasRecords {
            summary = "覆盖星期几：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断各星期覆盖到几类；"
                + "这不等于没有记录。覆盖只说明记录到几类，"
                + "不是健康分数。"
        } else {
            let values = weekdays.map(\.coveredCategories)
            let highest = values.max() ?? 0
            let lowest = values.min() ?? 0
            var text = "覆盖星期几：近 \(windowDays) 个完整日里"
            if highest == lowest {
                text += "周一至周日都覆盖 \(highest)/"
                    + "\(scan.usableCount) 类"
            } else {
                text += "覆盖最多的是"
                    + tiedLabels(weekdays.map(\.weekday), values, highest)
                    + "（\(highest)/\(scan.usableCount) 类）、"
                    + "最少的是"
                    + tiedLabels(weekdays.map(\.weekday), values, lowest)
                    + "（\(lowest)/\(scan.usableCount) 类）"
            }
            summary = text + "。某星期没覆盖到只说明那天没记录到，"
                + "不等于身体异常；覆盖只说明记录到几类，"
                + "不是健康分数。"
        }
        return CoverageWeekdayCalendar(
            weekdays: weekdays,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            readFailedCategoryNames: scan.failedNames,
            summaryLine: summary)
    }

    // MARK: - 内部计算

    private struct Scan {
        let usableCount: Int
        let usableNames: [String]
        let failedNames: [String]
        let windowPoints: Int
        let outsideWindowPoints: Int
        /// 窗口内各星期各自天数。
        let daysInWindow: [Weekday: Int]
        /// 逐星期类·天（同类同日只算一天）。
        let categoryDays: [Weekday: Int]
        /// 逐星期有记录的指标名（按输入顺序）。
        let coveredNames: [Weekday: [String]]
    }

    /// 扫一遍全部记录点：窗口为近 90 个完整日
    /// [今日-90 天, 今日)，今天与未来、窗口外单列；
    /// 零点锚定的日汇总点按归日日期正常计入；
    /// 非有限值剔除不计数。
    private static func scanPoints(categories: [CategoryInput],
                                   now: Date,
                                   calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        var daysInWindow: [Weekday: Int] = [:]
        for offset in 0..<windowDays {
            guard let day = calendar.date(byAdding: .day,
                                          value: offset,
                                          to: windowStart) else { continue }
            daysInWindow[Weekday.of(date: day, calendar: calendar),
                         default: 0] += 1
        }
        let usable = categories.filter { !$0.readFailed }
        var windowPoints = 0
        var outside = 0
        var categoryDays: [Weekday: Int] = [:]
        var coveredNames: [Weekday: [String]] = [:]
        for category in usable {
            var seen: Set<String> = []
            var weekdaysSeen: Set<Weekday> = []
            for point in category.points where point.value.isFinite {
                let day = calendar.startOfDay(for: point.recordedAt)
                guard day >= windowStart && day < today else {
                    outside += 1
                    continue
                }
                windowPoints += 1
                let weekday = Weekday.of(date: day, calendar: calendar)
                weekdaysSeen.insert(weekday)
                let key = "\(weekday.rawValue)|\(day.timeIntervalSince1970)"
                if seen.insert(key).inserted {
                    categoryDays[weekday, default: 0] += 1
                }
            }
            for weekday in Weekday.allCases
            where weekdaysSeen.contains(weekday) {
                coveredNames[weekday, default: []].append(category.name)
            }
        }
        return Scan(usableCount: usable.count,
                    usableNames: usable.map(\.name),
                    failedNames: categories.filter(\.readFailed)
                        .map(\.name),
                    windowPoints: windowPoints,
                    outsideWindowPoints: outside,
                    daysInWindow: daysInWindow,
                    categoryDays: categoryDays,
                    coveredNames: coveredNames)
    }

    /// 并列最高/最低的星期名，按周一至周日顺序列全。
    private static func tiedLabels(_ weekdays: [Weekday],
                                   _ values: [Int],
                                   _ target: Int) -> String {
        zip(weekdays, values)
            .filter { $0.1 == target }
            .map { $0.0.label }
            .joined(separator: "、")
    }

    private static func percent(_ numerator: Int,
                                _ denominator: Int) -> Int? {
        denominator > 0
            ? Int((Double(numerator) / Double(denominator) * 100).rounded())
            : nil
    }
}
