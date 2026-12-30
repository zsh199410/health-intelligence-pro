import Foundation

/// Build 140 身体全景十四期：完整度月份与覆盖月份。
/// 窗口为近 365 个完整日，今天不进分母；按一月至
/// 十二月逐月分开看，跨年的同一个月合并计算
/// （如去年十二月与今年十二月同组），各月天数
/// 不同、分母逐月分开算。五类体征只读近 400 天、
/// 主睡眠只读近 186 天，较早月份的主睡眠落在读取
/// 窗外，完整度与覆盖会被低估，汇总与页面均明示，
/// 月份之间不直接比多少。零点锚定的日汇总点归日
/// 日期明确，按该日所在月份正常计入。两者都只
/// 描述记录齐不齐、覆盖到几类，不是健康分数；
/// 月份之间差只提示记录习惯与佩戴差异，不代表
/// 身体状态，某月没记录不等于身体异常，缺失不
/// 等于正常，读取失败单独成态、不进分母。
public enum PanoramaPhase14 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    /// 统计窗口：近 365 个完整日（算到昨日）。
    public static let windowDays = 365

    /// 月份（一月至十二月，跨年同月合并）。
    public enum Month: Int, CaseIterable, Equatable, Hashable {
        case january = 1
        case february
        case march
        case april
        case may
        case june
        case july
        case august
        case september
        case october
        case november
        case december

        public var label: String { "\(rawValue)月" }

        /// 按本地月份归类（Calendar month：一月为 1）。
        static func of(date: Date, calendar: Calendar) -> Month {
            Month(rawValue: calendar.component(.month, from: date))
                ?? .january
        }
    }

    // MARK: - 完整度月份（逐月类·天占比）

    public struct CompletenessMonth: Equatable {
        public let month: Month
        /// 窗口内该月出现的天数（各月天数不同，分母分开算）。
        public let daysInWindow: Int
        /// 该月各类有记录天数之和（类·天，同类同日多点算一天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 该月天数）。
        public let possibleCategoryDays: Int
        /// 该月完整度百分比；无可统计指标或窗口内全无
        /// 记录时为 nil（暂不能判断，不报 0%）。
        public let completenessPercent: Int?
        public let line: String
    }

    public struct CompletenessMonthCalendar: Equatable {
        /// 固定顺序：一月至十二月。
        public let months: [CompletenessMonth]
        /// 窗口内计入的记录点数（含零点锚定的日汇总点）。
        public let windowPoints: Int
        /// 窗口外的记录点数（早于窗口、今天与未来，已排除）。
        public let outsideWindowPoints: Int
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        public let summaryLine: String
    }

    /// 近 365 个完整日按月份逐月算完整度（类·天占比，
    /// 各月分母按各自天数分开算，不直接比类·天多少）。
    public static func completenessMonthCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CompletenessMonthCalendar {
        let scan = scanPoints(categories: categories, now: now,
                              calendar: calendar)
        let totalCategoryDays = Month.allCases.reduce(0) {
            $0 + (scan.categoryDays[$1] ?? 0)
        }
        let months = Month.allCases.map { day -> CompletenessMonth in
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
            return CompletenessMonth(
                month: day,
                daysInWindow: scan.daysInWindow[day] ?? 0,
                categoryDays: days,
                possibleCategoryDays: possible,
                completenessPercent: percentValue, line: line)
        }
        let summary: String
        if scan.usableCount == 0 {
            summary = "完整度月份：本轮指标读取失败，"
                + "暂不能判断各月记录齐不齐"
                + "（不等于没有记录）。"
        } else if totalCategoryDays == 0 {
            summary = "完整度月份：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断各月完整度；"
                + "这不等于没有记录。完整度只说明记录齐不齐，"
                + "不是健康分数。"
        } else {
            let values = months.map { $0.completenessPercent ?? 0 }
            let highest = values.max() ?? 0
            let lowest = values.min() ?? 0
            var text = "完整度月份：近 \(windowDays) 个完整日里"
            if highest == lowest {
                text += "一月至十二月完整度都是 \(highest)%"
            } else {
                text += "完整度最高的是"
                    + tiedLabels(months.map(\.month), values, highest)
                    + "（\(highest)%）、最低的是"
                    + tiedLabels(months.map(\.month), values, lowest)
                    + "（\(lowest)%），相差 \(highest - lowest) 个百分点"
            }
            summary = text + "。各月天数不同、已按各自天数算占比；"
                + "主睡眠只读近 186 天，较早月份会被低估，"
                + "月份之间不直接比多少；差只提示记录习惯与"
                + "佩戴差异，不代表身体状态；完整度只说明"
                + "记录齐不齐，不是健康分数。"
        }
        return CompletenessMonthCalendar(
            months: months,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            readFailedCategoryNames: scan.failedNames,
            summaryLine: summary)
    }

    // MARK: - 覆盖月份（逐月覆盖到几类）

    public struct CoverageMonth: Equatable {
        public let month: Month
        /// 窗口内该月出现的天数。
        public let daysInWindow: Int
        /// 该月至少有一天记录的指标类数。
        public let coveredCategories: Int
        /// 可统计指标类数（读取失败不进分母）。
        public let usableCategories: Int
        /// 覆盖类数占可统计类数百分比；无可统计指标或
        /// 窗口内全无记录时为 nil。
        public let coveragePercent: Int?
        /// 该月一天记录都没有的指标名。
        public let uncoveredNames: [String]
        public let line: String
    }

    public struct CoverageMonthCalendar: Equatable {
        /// 固定顺序：一月至十二月。
        public let months: [CoverageMonth]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let readFailedCategoryNames: [String]
        public let summaryLine: String
    }

    /// 近 365 个完整日按月份逐月看覆盖到几类：该月
    /// 至少有一天记录算覆盖到。窗口内全无记录时明说
    /// 暂不能判断，不报覆盖 0 类。
    public static func coverageMonthCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CoverageMonthCalendar {
        let scan = scanPoints(categories: categories, now: now,
                              calendar: calendar)
        let hasRecords = scan.windowPoints > 0
        let months = Month.allCases.map { day -> CoverageMonth in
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
                        + "该月暂无记录（缺失不等于正常）"
                }
                line = text
            }
            return CoverageMonth(
                month: day,
                daysInWindow: scan.daysInWindow[day] ?? 0,
                coveredCategories: coveredNames.count,
                usableCategories: scan.usableCount,
                coveragePercent: percentValue,
                uncoveredNames: uncovered, line: line)
        }
        let summary: String
        if scan.usableCount == 0 {
            summary = "覆盖月份：本轮指标读取失败，"
                + "暂不能判断各月覆盖到几类"
                + "（不等于没有记录）。"
        } else if !hasRecords {
            summary = "覆盖月份：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断各月覆盖到几类；"
                + "这不等于没有记录。覆盖只说明记录到几类，"
                + "不是健康分数。"
        } else {
            let values = months.map(\.coveredCategories)
            let highest = values.max() ?? 0
            let lowest = values.min() ?? 0
            var text = "覆盖月份：近 \(windowDays) 个完整日里"
            if highest == lowest {
                text += "一月至十二月都覆盖 \(highest)/"
                    + "\(scan.usableCount) 类"
            } else {
                text += "覆盖最多的是"
                    + tiedLabels(months.map(\.month), values, highest)
                    + "（\(highest)/\(scan.usableCount) 类）、"
                    + "最少的是"
                    + tiedLabels(months.map(\.month), values, lowest)
                    + "（\(lowest)/\(scan.usableCount) 类）"
            }
            summary = text + "。主睡眠只读近 186 天，较早月份"
                + "会被低估，月份之间不直接比多少；某月没"
                + "覆盖到只说明那个月没记录到，不等于身体"
                + "异常；覆盖只说明记录到几类，不是健康分数。"
        }
        return CoverageMonthCalendar(
            months: months,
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
        /// 窗口内各月各自天数。
        let daysInWindow: [Month: Int]
        /// 逐月类·天（同类同日只算一天）。
        let categoryDays: [Month: Int]
        /// 逐月有记录的指标名（按输入顺序）。
        let coveredNames: [Month: [String]]
    }

    /// 扫一遍全部记录点：窗口为近 365 个完整日
    /// [今日-365 天, 今日)，今天与未来、窗口外单列；
    /// 零点锚定的日汇总点按归日日期正常计入；
    /// 非有限值剔除不计数。
    private static func scanPoints(categories: [CategoryInput],
                                   now: Date,
                                   calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        var daysInWindow: [Month: Int] = [:]
        for offset in 0..<windowDays {
            guard let day = calendar.date(byAdding: .day,
                                          value: offset,
                                          to: windowStart) else { continue }
            daysInWindow[Month.of(date: day, calendar: calendar),
                         default: 0] += 1
        }
        let usable = categories.filter { !$0.readFailed }
        var windowPoints = 0
        var outside = 0
        var categoryDays: [Month: Int] = [:]
        var coveredNames: [Month: [String]] = [:]
        for category in usable {
            var seen: Set<String> = []
            var monthsSeen: Set<Month> = []
            for point in category.points where point.value.isFinite {
                let day = calendar.startOfDay(for: point.recordedAt)
                guard day >= windowStart && day < today else {
                    outside += 1
                    continue
                }
                windowPoints += 1
                let month = Month.of(date: day, calendar: calendar)
                monthsSeen.insert(month)
                let key = "\(month.rawValue)|\(day.timeIntervalSince1970)"
                if seen.insert(key).inserted {
                    categoryDays[month, default: 0] += 1
                }
            }
            for month in Month.allCases
            where monthsSeen.contains(month) {
                coveredNames[month, default: []].append(category.name)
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

    /// 并列最高/最低的月份名，按一月至十二月顺序列全。
    private static func tiedLabels(_ months: [Month],
                                   _ values: [Int],
                                   _ target: Int) -> String {
        zip(months, values)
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
