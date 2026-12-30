import Foundation

/// Build 105 身体全景七期：完整度周历与覆盖周历。
/// 与五期完整度周历（含今天）区别：本期只算完整日——
/// 8 个完整自然周（周一至周日）加本周截至昨日的完整日，
/// 今天不进分母；另拆工作日与周末完整度，看记录缺口落在
/// 哪一段。覆盖周历逐周看覆盖到几类、记满半周几类、
/// 每天都有几类与未覆盖名单。两者都只描述记录齐不齐，
/// 不是健康分数；没记录不等于身体异常，缺失不等于正常，
/// 无记录日不按零值计算，读取失败单独成态、不进分母。
public enum PanoramaPhase7 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    /// 完整周数（不含本周）。
    public static let completeWeekCount = 8
    /// 完整度差不足此百分点说基本接近。
    public static let changeThresholdPercent = 5

    // MARK: - 完整度周历（8 个完整周 + 本周完整日）

    public struct CompletenessWeek: Equatable {
        public let weekStart: Date
        public let isCurrentWeek: Bool
        /// 已走完的完整日数：整周 7 天，本周为周一到昨日。
        public let elapsedDays: Int
        /// 该周各类有记录天数之和（类·天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 完整日数）。
        public let possibleCategoryDays: Int
        /// 完整度百分比；无可统计指标或完整日为 0 时为 nil。
        public let completenessPercent: Int?
        /// 工作日（周一至周五）完整度；无工作日完整日时为 nil。
        public let weekdayPercent: Int?
        /// 周末（周六、周日）完整度；无周末完整日时为 nil。
        public let weekendPercent: Int?
        public let line: String
    }

    public struct CompletenessWeeklyCalendar: Equatable {
        /// 由旧到新：8 个完整周，最后一项是本周完整日。
        public let weeks: [CompletenessWeek]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 时间在未来的记录点数（已排除）。
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 逐周算完整度（类·天占比），并拆工作日/周末。
    /// 同日多点只算一天，今天与未来点不计；汇总拿最近
    /// 4 个完整周与此前 4 个完整周的类·天占比对照，
    /// 差不足 5 个百分点说基本接近；本周未过完不进对照。
    public static func completenessWeeklyCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CompletenessWeeklyCalendar {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let futureExcluded = futureCount(usable, today: today,
                                         calendar: calendar)
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today,
                           calendar: calendar)
        }
        let weeks = weekWindows(today: today, calendar: calendar)
            .map { window -> CompletenessWeek in
                let end = calendar.date(byAdding: .day,
                                        value: window.elapsedDays,
                                        to: window.start) ?? window.start
                var categoryDays = 0
                var weekdayDays = 0
                var weekendDays = 0
                for days in recordedDays {
                    for day in days where day >= window.start && day < end {
                        categoryDays += 1
                        let weekday = calendar.component(.weekday, from: day)
                        if weekday == 1 || weekday == 7 {
                            weekendDays += 1
                        } else {
                            weekdayDays += 1
                        }
                    }
                }
                let weekdayElapsed = (0..<window.elapsedDays).filter {
                    let day = calendar.date(byAdding: .day, value: $0,
                                            to: window.start) ?? window.start
                    let weekday = calendar.component(.weekday, from: day)
                    return weekday != 1 && weekday != 7
                }.count
                let weekendElapsed = window.elapsedDays - weekdayElapsed
                let possible = usable.count * window.elapsedDays
                let percentValue = percent(categoryDays, possible)
                let weekdayPercent = percent(
                    weekdayDays, usable.count * weekdayElapsed)
                let weekendPercent = percent(
                    weekendDays, usable.count * weekendElapsed)
                let line: String
                if usable.isEmpty {
                    line = "\(window.label)：本轮没有可统计的指标，"
                        + "暂不能判断完整度（不等于没有记录）"
                } else if window.elapsedDays == 0 {
                    line = "\(window.label)：本周刚开始，还没有完整日，"
                        + "先不判断完整度"
                } else if categoryDays == 0 {
                    line = "\(window.label)：\(window.elapsedDays) 个完整日里 "
                        + "\(usable.count) 类指标都没有记录，完整度 0%"
                        + "（缺失不等于正常，先确认手表同步）"
                } else {
                    var text = "\(window.label)：完整度 \(percentValue ?? 0)%"
                        + "（记录 \(categoryDays)/\(possible) 类·天"
                    if let weekdayPercent {
                        text += "，工作日 \(weekdayPercent)%"
                    }
                    if let weekendPercent {
                        text += "，周末 \(weekendPercent)%"
                    }
                    text += "）"
                    if window.isCurrent {
                        text += "；本周还没过完，只算到昨日完整日，"
                            + "不与整周直接比"
                    }
                    line = text
                }
                return CompletenessWeek(
                    weekStart: window.start,
                    isCurrentWeek: window.isCurrent,
                    elapsedDays: window.elapsedDays,
                    categoryDays: categoryDays,
                    possibleCategoryDays: possible,
                    completenessPercent: percentValue,
                    weekdayPercent: weekdayPercent,
                    weekendPercent: weekendPercent, line: line)
            }
        let complete = weeks.filter { !$0.isCurrentWeek }
        let summary: String
        if usable.isEmpty {
            summary = "完整度周历：本轮指标读取失败，暂不能判断记录完整度"
                + "（不等于没有记录）。"
        } else if complete.allSatisfy({ $0.categoryDays == 0 }) {
            summary = "完整度周历：近 \(completeWeekCount) 个完整周都暂无记录，"
                + "缺失不等于正常，先确认手表同步与佩戴。"
                + "完整度只说明记录齐不齐，不是健康分数。"
                + futureNote(futureExcluded)
        } else {
            let recent = Array(complete.suffix(4))
            let prior = Array(complete.dropLast(4).suffix(4))
            let recentPercent = percent(
                recent.reduce(0) { $0 + $1.categoryDays },
                recent.reduce(0) { $0 + $1.possibleCategoryDays }) ?? 0
            let priorPercent = percent(
                prior.reduce(0) { $0 + $1.categoryDays },
                prior.reduce(0) { $0 + $1.possibleCategoryDays }) ?? 0
            let delta = recentPercent - priorPercent
            let comparison: String
            if abs(delta) < changeThresholdPercent {
                comparison = "与此前 4 周 \(priorPercent)% 基本接近"
            } else {
                comparison = "比此前 4 周 \(priorPercent)% "
                    + "\(delta > 0 ? "高" : "低")约 \(abs(delta)) 个百分点"
            }
            summary = "完整度周历：最近 4 个完整周完整度 \(recentPercent)%"
                + "，\(comparison)。"
                + "完整度只说明记录齐不齐，不是健康分数，"
                + "工作日与周末差只提示记录习惯，不代表身体状态。"
                + futureNote(futureExcluded)
        }
        return CompletenessWeeklyCalendar(
            weeks: weeks, readFailedCategoryNames: failedNames,
            futureExcluded: futureExcluded, summaryLine: summary)
    }

    // MARK: - 覆盖周历（逐周覆盖到几类）

    public struct CoverageWeek: Equatable {
        public let weekStart: Date
        public let isCurrentWeek: Bool
        /// 已走完的完整日数：整周 7 天，本周为周一到昨日。
        public let elapsedDays: Int
        /// 该周至少有一天记录的指标类数。
        public let coveredCategories: Int
        /// 该周有记录天数达到完整日一半及以上的指标类数。
        public let halfCoveredCategories: Int
        /// 该周每个完整日都有记录的指标类数。
        public let fullCategories: Int
        /// 可统计指标类数（读取失败不进分母）。
        public let usableCategories: Int
        /// 覆盖类数占可统计类数百分比；无可统计指标时为 nil。
        public let coveragePercent: Int?
        /// 该周一天记录都没有的指标名。
        public let uncoveredNames: [String]
        public let line: String
    }

    public struct CoverageWeeklyCalendar: Equatable {
        /// 由旧到新：8 个完整周，最后一项是本周完整日。
        public let weeks: [CoverageWeek]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 时间在未来的记录点数（已排除）。
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 逐周看覆盖到几类：至少有一天记录算覆盖到，另数
    /// 记满半周与每天都有的类数。本周未过完，覆盖类数
    /// 不能与整周直接比多少，只报本周至今覆盖几类、
    /// 还差哪几类；汇总比最近 4 周与此前 4 周的周均覆盖类数。
    public static func coverageWeeklyCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CoverageWeeklyCalendar {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let futureExcluded = futureCount(usable, today: today,
                                         calendar: calendar)
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today,
                           calendar: calendar)
        }
        let weeks = weekWindows(today: today, calendar: calendar)
            .map { window -> CoverageWeek in
                let end = calendar.date(byAdding: .day,
                                        value: window.elapsedDays,
                                        to: window.start) ?? window.start
                var covered = 0
                var halfCovered = 0
                var full = 0
                var uncovered: [String] = []
                for (index, days) in recordedDays.enumerated() {
                    let inWeek = days.filter {
                        $0 >= window.start && $0 < end
                    }.count
                    if inWeek > 0 {
                        covered += 1
                        if inWeek * 2 >= window.elapsedDays {
                            halfCovered += 1
                        }
                        if inWeek == window.elapsedDays { full += 1 }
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
                    line = "\(window.label)：本周刚开始，还没有完整日，"
                        + "先不判断覆盖"
                } else if covered == 0 {
                    line = "\(window.label)：\(usable.count) 类指标"
                        + "都没有记录，覆盖 0 类"
                        + "（缺失不等于正常，先确认手表同步）"
                } else {
                    var text = "\(window.label)：覆盖 \(covered)/"
                        + "\(usable.count) 类（\(percentValue ?? 0)%），"
                        + "其中 \(halfCovered) 类记满半周、"
                        + "\(full) 类每天都有"
                    if !uncovered.isEmpty {
                        text += "；\(uncovered.joined(separator: "、"))"
                            + "暂无记录（缺失不等于正常）"
                    }
                    if window.isCurrent {
                        text += "；本周还没过完，只算到昨日完整日，"
                            + "覆盖类数不与整周直接比"
                    }
                    line = text
                }
                return CoverageWeek(
                    weekStart: window.start,
                    isCurrentWeek: window.isCurrent,
                    elapsedDays: window.elapsedDays,
                    coveredCategories: covered,
                    halfCoveredCategories: halfCovered,
                    fullCategories: full,
                    usableCategories: usable.count,
                    coveragePercent: percentValue,
                    uncoveredNames: uncovered, line: line)
            }
        let complete = weeks.filter { !$0.isCurrentWeek }
        let summary: String
        if usable.isEmpty {
            summary = "覆盖周历：本轮指标读取失败，暂不能判断覆盖到几类"
                + "（不等于没有记录）。"
        } else if complete.allSatisfy({ $0.coveredCategories == 0 }) {
            summary = "覆盖周历：近 \(completeWeekCount) 个完整周都暂无记录，"
                + "缺失不等于正常，先确认手表同步与佩戴。"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        } else if let current = weeks.last {
            let recent = Array(complete.suffix(4))
            let prior = Array(complete.dropLast(4).suffix(4))
            let recentAverage = Double(
                recent.reduce(0) { $0 + $1.coveredCategories })
                / Double(max(1, recent.count))
            let priorAverage = Double(
                prior.reduce(0) { $0 + $1.coveredCategories })
                / Double(max(1, prior.count))
            var text = "覆盖周历：最近 4 个完整周平均覆盖 "
                + "\(oneDecimal(recentAverage)) 类，此前 4 周平均 "
                + "\(oneDecimal(priorAverage)) 类"
            if current.elapsedDays > 0 {
                text += "；本周至今覆盖 \(current.coveredCategories)/"
                    + "\(usable.count) 类"
                if !current.uncoveredNames.isEmpty {
                    text += "，还差"
                        + current.uncoveredNames.joined(separator: "、")
                        + "（缺失不等于正常）"
                }
            }
            summary = text + "。本周未过完，覆盖类数不与整周直接比多少；"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        } else {
            summary = "覆盖周历：先逐周看记录到几类。"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        }
        return CoverageWeeklyCalendar(
            weeks: weeks, readFailedCategoryNames: failedNames,
            futureExcluded: futureExcluded, summaryLine: summary)
    }

    // MARK: - 内部计算

    private struct WeekWindow {
        let start: Date
        let isCurrent: Bool
        let elapsedDays: Int
        let label: String
    }

    /// 8 个完整自然周 + 本周完整日，由旧到新，周一起始。
    private static func weekWindows(today: Date,
                                    calendar: Calendar) -> [WeekWindow] {
        let currentStart = mondayStart(of: today, calendar: calendar)
        let currentElapsed = max(0, calendar.dateComponents(
            [.day], from: currentStart, to: today).day ?? 0)
        var windows: [WeekWindow] = []
        for offset in stride(from: completeWeekCount, through: 1, by: -1) {
            guard let start = calendar.date(byAdding: .day,
                                            value: -7 * offset,
                                            to: currentStart) else { continue }
            windows.append(WeekWindow(
                start: start, isCurrent: false, elapsedDays: 7,
                label: "\(monthDay(start, calendar: calendar))起一周"))
        }
        windows.append(WeekWindow(
            start: currentStart, isCurrent: true,
            elapsedDays: currentElapsed,
            label: "本周至今（\(monthDay(currentStart, calendar: calendar))起，"
                + "完整日 \(currentElapsed) 天）"))
        return windows
    }

    private static func monthDay(_ date: Date,
                                 calendar: Calendar) -> String {
        "\(calendar.component(.month, from: date))月"
            + "\(calendar.component(.day, from: date))日"
    }

    private static func percent(_ numerator: Int,
                                _ denominator: Int) -> Int? {
        denominator > 0
            ? Int((Double(numerator) / Double(denominator) * 100).rounded())
            : nil
    }

    private static func oneDecimal(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded()
            ? "\(Int(rounded))" : String(format: "%.1f", rounded)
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

    /// 所在自然周的周一零点（固定周一起始，不随地区设置变化）。
    private static func mondayStart(of day: Date,
                                    calendar: Calendar) -> Date {
        let weekday = calendar.component(.weekday, from: day)
        let offset = (weekday + 5) % 7
        return calendar.date(byAdding: .day, value: -offset, to: day) ?? day
    }
}
