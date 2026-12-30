import Foundation

/// Build 120 身体全景十期：完整度年度与覆盖年度。
/// 与九期季度区别：拉长到年度尺度。五类体征只读近
/// 400 天、主睡眠只读近 186 天，上一个完整自然年
/// 大半落在读取窗外，条数会被明显低估，所以只列
/// 上一年与本年至今（完整日，算到昨日，今天不进
/// 分母），两年之间不直接比多少，汇总与页面均明示。
/// 完整度另拆年内一至四季度，看记录缺口落在年初
/// 还是年末。覆盖年度逐年看覆盖到几类、记满半年
/// （本年为记满已过天数一半）几类、每天都有几类与
/// 未覆盖名单。两者都只描述记录齐不齐，不是健康
/// 分数；没记录不等于身体异常，缺失不等于正常，
/// 无记录日不按零值计算，读取失败单独成态、不进
/// 分母。
public enum PanoramaPhase10 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    // MARK: - 完整度年度（上一年 + 本年完整日）

    public struct CompletenessYear: Equatable {
        public let yearStart: Date
        public let isCurrentYear: Bool
        /// 已走完的完整日数：上一年为全年天数，本年为年初到昨日。
        public let elapsedDays: Int
        /// 该年各类有记录天数之和（类·天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 完整日数）。
        public let possibleCategoryDays: Int
        /// 完整度百分比；无可统计指标或完整日为 0 时为 nil。
        public let completenessPercent: Int?
        /// 年内一至四季度完整度；该季尚无完整日时为 nil。
        public let quarterPercents: [Int?]
        public let line: String
    }

    public struct CompletenessAnnualCalendar: Equatable {
        /// 由旧到新：上一年，最后一项是本年完整日。
        public let years: [CompletenessYear]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 时间在未来的记录点数（已排除）。
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 逐年算完整度（类·天占比），并拆年内四季。
    /// 同日多点只算一天，今天与未来点不计。上一年
    /// 大半在读取窗外会被低估，本年未过完，两年
    /// 不直接比多少，汇总只报本年至今完整度。
    public static func completenessAnnualCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CompletenessAnnualCalendar {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let futureExcluded = futureCount(usable, today: today,
                                         calendar: calendar)
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today,
                           calendar: calendar)
        }
        let years = yearWindows(today: today, calendar: calendar)
            .map { window -> CompletenessYear in
                let end = calendar.date(byAdding: .day,
                                        value: window.elapsedDays,
                                        to: window.start) ?? window.start
                var categoryDays = 0
                var quarterDays = [0, 0, 0, 0]
                for days in recordedDays {
                    for day in days where day >= window.start && day < end {
                        categoryDays += 1
                        let monthOffset = calendar.dateComponents(
                            [.month], from: window.start, to: day).month ?? 0
                        let quarterOffset = monthOffset / 3
                        if (0...3).contains(quarterOffset) {
                            quarterDays[quarterOffset] += 1
                        }
                    }
                }
                let quarterElapsed = (0...3).map { offset -> Int in
                    guard let quarterStart = calendar.date(
                        byAdding: .month, value: 3 * offset,
                        to: window.start),
                          let quarterEnd = calendar.date(
                            byAdding: .month, value: 3, to: quarterStart)
                    else { return 0 }
                    let clippedEnd = min(quarterEnd, end)
                    return max(0, calendar.dateComponents(
                        [.day], from: quarterStart, to: clippedEnd).day ?? 0)
                }
                let possible = usable.count * window.elapsedDays
                let percentValue = percent(categoryDays, possible)
                let quarterPercents = (0...3).map {
                    percent(quarterDays[$0],
                            usable.count * quarterElapsed[$0])
                }
                let line: String
                if usable.isEmpty {
                    line = "\(window.label)：本轮没有可统计的指标，"
                        + "暂不能判断完整度（不等于没有记录）"
                } else if window.elapsedDays == 0 {
                    line = "\(window.label)：本年刚开始，还没有完整日，"
                        + "先不判断完整度"
                } else if categoryDays == 0 {
                    line = "\(window.label)：\(window.elapsedDays) 个完整日里 "
                        + "\(usable.count) 类指标都没有记录，完整度 0%"
                        + "（缺失不等于正常，先确认手表同步）"
                        + windowNote(window)
                } else {
                    var text = "\(window.label)：完整度 \(percentValue ?? 0)%"
                        + "（记录 \(categoryDays)/\(possible) 类·天"
                    let quarterNames = ["一季度", "二季度",
                                        "三季度", "四季度"]
                    for offset in 0...3 {
                        if let quarterPercent = quarterPercents[offset] {
                            text += "，\(quarterNames[offset]) "
                                + "\(quarterPercent)%"
                        }
                    }
                    text += "）"
                    text += windowNote(window)
                    line = text
                }
                return CompletenessYear(
                    yearStart: window.start,
                    isCurrentYear: window.isCurrent,
                    elapsedDays: window.elapsedDays,
                    categoryDays: categoryDays,
                    possibleCategoryDays: possible,
                    completenessPercent: percentValue,
                    quarterPercents: quarterPercents, line: line)
            }
        let summary: String
        if usable.isEmpty {
            summary = "完整度年度：本轮指标读取失败，暂不能判断记录完整度"
                + "（不等于没有记录）。"
        } else if years.allSatisfy({ $0.categoryDays == 0 }) {
            summary = "完整度年度：上一年与本年至今都暂无记录，"
                + "缺失不等于正常，先确认手表同步与佩戴。"
                + "完整度只说明记录齐不齐，不是健康分数。"
                + futureNote(futureExcluded)
        } else if let current = years.last, current.elapsedDays > 0 {
            summary = "完整度年度：本年至今完整度 "
                + "\(current.completenessPercent ?? 0)%"
                + "（完整日 \(current.elapsedDays) 天）。"
                + "上一年大半落在近 400 天读取窗外、主睡眠只读"
                + "近 186 天，上一年完整度会被明显低估，"
                + "两年不直接比多少。完整度只说明记录齐不齐，"
                + "不是健康分数，年内逐季差只提示记录习惯，"
                + "不代表身体状态。"
                + futureNote(futureExcluded)
        } else {
            summary = "完整度年度：本年刚开始，还没有完整日，"
                + "先不判断本年完整度；上一年大半落在近 400 天"
                + "读取窗外会被明显低估。完整度只说明记录齐不齐，"
                + "不是健康分数。"
                + futureNote(futureExcluded)
        }
        return CompletenessAnnualCalendar(
            years: years, readFailedCategoryNames: failedNames,
            futureExcluded: futureExcluded, summaryLine: summary)
    }

    // MARK: - 覆盖年度（逐年覆盖到几类）

    public struct CoverageYear: Equatable {
        public let yearStart: Date
        public let isCurrentYear: Bool
        /// 已走完的完整日数：上一年为全年天数，本年为年初到昨日。
        public let elapsedDays: Int
        /// 该年至少有一天记录的指标类数。
        public let coveredCategories: Int
        /// 该年有记录天数达到完整日一半及以上的指标类数。
        public let halfCoveredCategories: Int
        /// 该年每个完整日都有记录的指标类数。
        public let fullCategories: Int
        /// 可统计指标类数（读取失败不进分母）。
        public let usableCategories: Int
        /// 覆盖类数占可统计类数百分比；无可统计指标时为 nil。
        public let coveragePercent: Int?
        /// 该年一天记录都没有的指标名。
        public let uncoveredNames: [String]
        public let line: String
    }

    public struct CoverageAnnualCalendar: Equatable {
        /// 由旧到新：上一年，最后一项是本年完整日。
        public let years: [CoverageYear]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 时间在未来的记录点数（已排除）。
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 逐年看覆盖到几类：至少有一天记录算覆盖到，另数
    /// 记满半年（本年为记满已过天数一半）与每天都有
    /// 的类数。上一年大半在读取窗外会被低估，本年
    /// 未过完，两年不直接比多少；汇总只报本年至今
    /// 覆盖几类、还差哪几类。
    public static func coverageAnnualCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CoverageAnnualCalendar {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let futureExcluded = futureCount(usable, today: today,
                                         calendar: calendar)
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today,
                           calendar: calendar)
        }
        let years = yearWindows(today: today, calendar: calendar)
            .map { window -> CoverageYear in
                let end = calendar.date(byAdding: .day,
                                        value: window.elapsedDays,
                                        to: window.start) ?? window.start
                var covered = 0
                var halfCovered = 0
                var full = 0
                var uncovered: [String] = []
                for (index, days) in recordedDays.enumerated() {
                    let inYear = days.filter {
                        $0 >= window.start && $0 < end
                    }.count
                    if inYear > 0 {
                        covered += 1
                        if inYear * 2 >= window.elapsedDays {
                            halfCovered += 1
                        }
                        if inYear == window.elapsedDays { full += 1 }
                    } else {
                        uncovered.append(usable[index].name)
                    }
                }
                let percentValue = percent(covered, usable.count)
                let line: String
                if usable.isEmpty {
                    line = "\(window.label)：本轮没有可统计的指标，"
                        + "暂不能判断覆盖（不等于没有记录）"
                } else if window.elapsedDays == 0 {
                    line = "\(window.label)：本年刚开始，还没有完整日，"
                        + "先不判断覆盖"
                } else if covered == 0 {
                    line = "\(window.label)：\(usable.count) 类指标"
                        + "都没有记录，覆盖 0 类"
                        + "（缺失不等于正常，先确认手表同步）"
                        + windowNote(window)
                } else {
                    let halfText = window.isCurrent
                        ? "记满已过天数一半" : "记满半年"
                    var text = "\(window.label)：覆盖 \(covered)/"
                        + "\(usable.count) 类（\(percentValue ?? 0)%），"
                        + "其中 \(halfCovered) 类\(halfText)、"
                        + "\(full) 类每天都有"
                    if !uncovered.isEmpty {
                        text += "；\(uncovered.joined(separator: "、"))"
                            + "暂无记录（缺失不等于正常）"
                    }
                    text += windowNote(window)
                    line = text
                }
                return CoverageYear(
                    yearStart: window.start,
                    isCurrentYear: window.isCurrent,
                    elapsedDays: window.elapsedDays,
                    coveredCategories: covered,
                    halfCoveredCategories: halfCovered,
                    fullCategories: full,
                    usableCategories: usable.count,
                    coveragePercent: percentValue,
                    uncoveredNames: uncovered, line: line)
            }
        let summary: String
        if usable.isEmpty {
            summary = "覆盖年度：本轮指标读取失败，暂不能判断覆盖到几类"
                + "（不等于没有记录）。"
        } else if years.allSatisfy({ $0.coveredCategories == 0 }) {
            summary = "覆盖年度：上一年与本年至今都暂无记录，"
                + "缺失不等于正常，先确认手表同步与佩戴。"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        } else if let current = years.last, current.elapsedDays > 0 {
            var text = "覆盖年度：本年至今覆盖 "
                + "\(current.coveredCategories)/\(usable.count) 类"
            if !current.uncoveredNames.isEmpty {
                text += "，还差"
                    + current.uncoveredNames.joined(separator: "、")
                    + "（缺失不等于正常）"
            }
            summary = text + "。上一年大半落在近 400 天读取窗外、"
                + "主睡眠只读近 186 天，上一年覆盖会被明显低估，"
                + "两年不直接比多少；覆盖只说明记录到几类，"
                + "不是健康分数。"
                + futureNote(futureExcluded)
        } else {
            summary = "覆盖年度：本年刚开始，还没有完整日，"
                + "先不判断本年覆盖；上一年大半落在近 400 天"
                + "读取窗外会被明显低估。覆盖只说明记录到几类，"
                + "不是健康分数。"
                + futureNote(futureExcluded)
        }
        return CoverageAnnualCalendar(
            years: years, readFailedCategoryNames: failedNames,
            futureExcluded: futureExcluded, summaryLine: summary)
    }

    // MARK: - 内部计算

    private struct YearWindow {
        let start: Date
        let isCurrent: Bool
        let elapsedDays: Int
        let label: String
    }

    /// 上一个完整自然年 + 本年完整日，由旧到新。
    /// 再早的年份整年在读取窗外，不硬凑。
    private static func yearWindows(today: Date,
                                    calendar: Calendar) -> [YearWindow] {
        let year = calendar.component(.year, from: today)
        let currentStart = calendar.date(from: DateComponents(
            year: year, month: 1, day: 1)) ?? today
        let previousStart = calendar.date(from: DateComponents(
            year: year - 1, month: 1, day: 1)) ?? currentStart
        let previousDays = max(0, calendar.dateComponents(
            [.day], from: previousStart, to: currentStart).day ?? 0)
        let currentElapsed = max(0, calendar.dateComponents(
            [.day], from: currentStart, to: today).day ?? 0)
        return [
            YearWindow(start: previousStart, isCurrent: false,
                       elapsedDays: previousDays,
                       label: "\(year - 1)年（完整年）"),
            YearWindow(start: currentStart, isCurrent: true,
                       elapsedDays: currentElapsed,
                       label: "本年至今（\(year)年，"
                           + "完整日 \(currentElapsed) 天）"),
        ]
    }

    private static func windowNote(_ window: YearWindow) -> String {
        window.isCurrent
            ? "；本年还没过完，只算到昨日完整日，不与整年直接比"
            : "；上一年大半落在近 400 天读取窗外，会被明显低估"
    }

    private static func percent(_ numerator: Int,
                                _ denominator: Int) -> Int? {
        denominator > 0
            ? Int((Double(numerator) / Double(denominator) * 100).rounded())
            : nil
    }

    private static func futureCount(_ usable: [CategoryInput], today: Date,
                                    calendar: Calendar) -> Int {
        usable.reduce(0) { total, category in
            total + category.points.filter {
                $0.value.isFinite
                    && calendar.startOfDay(for: $0.recordedAt) > today
            }.count
        }
    }

    private static func futureNote(_ count: Int) -> String {
        count > 0 ? "有 \(count) 条记录时间在未来，已排除。" : ""
    }

    /// 有记录的自然日集合：同日多点算一天，未来点与非有限值剔除；
    /// 今天虽保留在集合内，但窗口只到昨日完整日，不会进分母。
    private static func recordedDaySet(points: [TrendPoint], today: Date,
                                       calendar: Calendar) -> Set<Date> {
        var days: Set<Date> = []
        for point in points where point.value.isFinite {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day <= today else { continue }
            days.insert(day)
        }
        return days
    }
}
