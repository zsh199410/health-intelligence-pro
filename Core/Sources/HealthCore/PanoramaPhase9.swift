import Foundation

/// Build 115 身体全景九期：完整度季度与覆盖季度。
/// 与八期月历区别：拉长到季度尺度——3 个完整自然季度
/// 加本季截至昨日的完整日，今天不进分母；3 个完整季度
/// 加本季的窗口不超过约一年，落在五类体征近 400 天
/// 读取窗内。完整度另拆季内首月/次月/末月，看记录
/// 缺口落在季初还是季末。覆盖季度逐季看覆盖到几类、
/// 记满半季几类、每天都有几类与未覆盖名单。两者都只
/// 描述记录齐不齐，不是健康分数；没记录不等于身体
/// 异常，缺失不等于正常，无记录日不按零值计算，读取
/// 失败单独成态、不进分母。主睡眠只读近 186 天，更早
/// 季度的主睡眠可能缺失，完整度与覆盖会被低估
/// （页面另有说明）。
public enum PanoramaPhase9 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    /// 完整季度数（不含本季）。
    public static let completeQuarterCount = 3
    /// 完整度差不足此百分点说基本接近。
    public static let changeThresholdPercent = 5

    // MARK: - 完整度季度（3 个完整季度 + 本季完整日）

    public struct CompletenessQuarter: Equatable {
        public let quarterStart: Date
        public let isCurrentQuarter: Bool
        /// 已走完的完整日数：整季为当季天数，本季为季初到昨日。
        public let elapsedDays: Int
        /// 该季各类有记录天数之和（类·天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 完整日数）。
        public let possibleCategoryDays: Int
        /// 完整度百分比；无可统计指标或完整日为 0 时为 nil。
        public let completenessPercent: Int?
        /// 季内首月/次月/末月完整度；该月尚无完整日时为 nil。
        public let monthPercents: [Int?]
        public let line: String
    }

    public struct CompletenessQuarterlyCalendar: Equatable {
        /// 由旧到新：3 个完整季度，最后一项是本季完整日。
        public let quarters: [CompletenessQuarter]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 时间在未来的记录点数（已排除）。
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 逐季算完整度（类·天占比），并拆季内三月。
    /// 同日多点只算一天，今天与未来点不计；汇总拿最近
    /// 一个完整季度与上一个完整季度的类·天占比对照，
    /// 差不足 5 个百分点说基本接近；本季未过完不进对照。
    public static func completenessQuarterlyCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CompletenessQuarterlyCalendar {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let futureExcluded = futureCount(usable, today: today,
                                         calendar: calendar)
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today,
                           calendar: calendar)
        }
        let quarters = quarterWindows(today: today, calendar: calendar)
            .map { window -> CompletenessQuarter in
                let end = calendar.date(byAdding: .day,
                                        value: window.elapsedDays,
                                        to: window.start) ?? window.start
                var categoryDays = 0
                var monthDays = [0, 0, 0]
                for days in recordedDays {
                    for day in days where day >= window.start && day < end {
                        categoryDays += 1
                        let monthOffset = calendar.dateComponents(
                            [.month], from: window.start, to: day).month ?? 0
                        if (0...2).contains(monthOffset) {
                            monthDays[monthOffset] += 1
                        }
                    }
                }
                let monthElapsed = (0...2).map { offset -> Int in
                    guard let monthStart = calendar.date(
                        byAdding: .month, value: offset,
                        to: window.start),
                          let monthEnd = calendar.date(
                            byAdding: .month, value: 1, to: monthStart)
                    else { return 0 }
                    let clippedEnd = min(monthEnd, end)
                    return max(0, calendar.dateComponents(
                        [.day], from: monthStart, to: clippedEnd).day ?? 0)
                }
                let possible = usable.count * window.elapsedDays
                let percentValue = percent(categoryDays, possible)
                let monthPercents = (0...2).map {
                    percent(monthDays[$0], usable.count * monthElapsed[$0])
                }
                let line: String
                if usable.isEmpty {
                    line = "\(window.label)：本轮没有可统计的指标，"
                        + "暂不能判断完整度（不等于没有记录）"
                } else if window.elapsedDays == 0 {
                    line = "\(window.label)：本季刚开始，还没有完整日，"
                        + "先不判断完整度"
                } else if categoryDays == 0 {
                    line = "\(window.label)：\(window.elapsedDays) 个完整日里 "
                        + "\(usable.count) 类指标都没有记录，完整度 0%"
                        + "（缺失不等于正常，先确认手表同步）"
                } else {
                    var text = "\(window.label)：完整度 \(percentValue ?? 0)%"
                        + "（记录 \(categoryDays)/\(possible) 类·天"
                    let monthNames = ["首月", "次月", "末月"]
                    for offset in 0...2 {
                        if let monthPercent = monthPercents[offset] {
                            text += "，\(monthNames[offset]) \(monthPercent)%"
                        }
                    }
                    text += "）"
                    if window.isCurrent {
                        text += "；本季还没过完，只算到昨日完整日，"
                            + "不与整季直接比"
                    }
                    line = text
                }
                return CompletenessQuarter(
                    quarterStart: window.start,
                    isCurrentQuarter: window.isCurrent,
                    elapsedDays: window.elapsedDays,
                    categoryDays: categoryDays,
                    possibleCategoryDays: possible,
                    completenessPercent: percentValue,
                    monthPercents: monthPercents, line: line)
            }
        let complete = quarters.filter { !$0.isCurrentQuarter }
        let summary: String
        if usable.isEmpty {
            summary = "完整度季度：本轮指标读取失败，暂不能判断记录完整度"
                + "（不等于没有记录）。"
        } else if complete.allSatisfy({ $0.categoryDays == 0 }) {
            summary = "完整度季度：近 \(completeQuarterCount) 个完整季度"
                + "都暂无记录，缺失不等于正常，先确认手表同步与佩戴。"
                + "完整度只说明记录齐不齐，不是健康分数。"
                + futureNote(futureExcluded)
        } else if complete.count >= 2 {
            let recent = complete[complete.count - 1]
            let prior = complete[complete.count - 2]
            let recentPercent = recent.completenessPercent ?? 0
            let priorPercent = prior.completenessPercent ?? 0
            let delta = recentPercent - priorPercent
            let comparison: String
            if abs(delta) < changeThresholdPercent {
                comparison = "与上一个完整季度 \(priorPercent)% 基本接近"
            } else {
                comparison = "比上一个完整季度 \(priorPercent)% "
                    + "\(delta > 0 ? "高" : "低")约 \(abs(delta)) 个百分点"
            }
            summary = "完整度季度：最近一个完整季度完整度 \(recentPercent)%"
                + "，\(comparison)。"
                + "完整度只说明记录齐不齐，不是健康分数，"
                + "季内逐月差只提示记录习惯，不代表身体状态。"
                + futureNote(futureExcluded)
        } else {
            summary = "完整度季度：先逐季看记录齐不齐。"
                + "完整度只说明记录齐不齐，不是健康分数。"
                + futureNote(futureExcluded)
        }
        return CompletenessQuarterlyCalendar(
            quarters: quarters, readFailedCategoryNames: failedNames,
            futureExcluded: futureExcluded, summaryLine: summary)
    }

    // MARK: - 覆盖季度（逐季覆盖到几类）

    public struct CoverageQuarter: Equatable {
        public let quarterStart: Date
        public let isCurrentQuarter: Bool
        /// 已走完的完整日数：整季为当季天数，本季为季初到昨日。
        public let elapsedDays: Int
        /// 该季至少有一天记录的指标类数。
        public let coveredCategories: Int
        /// 该季有记录天数达到完整日一半及以上的指标类数。
        public let halfCoveredCategories: Int
        /// 该季每个完整日都有记录的指标类数。
        public let fullCategories: Int
        /// 可统计指标类数（读取失败不进分母）。
        public let usableCategories: Int
        /// 覆盖类数占可统计类数百分比；无可统计指标时为 nil。
        public let coveragePercent: Int?
        /// 该季一天记录都没有的指标名。
        public let uncoveredNames: [String]
        public let line: String
    }

    public struct CoverageQuarterlyCalendar: Equatable {
        /// 由旧到新：3 个完整季度，最后一项是本季完整日。
        public let quarters: [CoverageQuarter]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 时间在未来的记录点数（已排除）。
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 逐季看覆盖到几类：至少有一天记录算覆盖到，另数
    /// 记满半季与每天都有的类数。本季未过完，覆盖类数
    /// 不能与整季直接比多少，只报本季至今覆盖几类、
    /// 还差哪几类；汇总比最近一个完整季度与上一个
    /// 完整季度的覆盖类数。
    public static func coverageQuarterlyCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CoverageQuarterlyCalendar {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let futureExcluded = futureCount(usable, today: today,
                                         calendar: calendar)
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today,
                           calendar: calendar)
        }
        let quarters = quarterWindows(today: today, calendar: calendar)
            .map { window -> CoverageQuarter in
                let end = calendar.date(byAdding: .day,
                                        value: window.elapsedDays,
                                        to: window.start) ?? window.start
                var covered = 0
                var halfCovered = 0
                var full = 0
                var uncovered: [String] = []
                for (index, days) in recordedDays.enumerated() {
                    let inQuarter = days.filter {
                        $0 >= window.start && $0 < end
                    }.count
                    if inQuarter > 0 {
                        covered += 1
                        if inQuarter * 2 >= window.elapsedDays {
                            halfCovered += 1
                        }
                        if inQuarter == window.elapsedDays { full += 1 }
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
                    line = "\(window.label)：本季刚开始，还没有完整日，"
                        + "先不判断覆盖"
                } else if covered == 0 {
                    line = "\(window.label)：\(usable.count) 类指标"
                        + "都没有记录，覆盖 0 类"
                        + "（缺失不等于正常，先确认手表同步）"
                } else {
                    var text = "\(window.label)：覆盖 \(covered)/"
                        + "\(usable.count) 类（\(percentValue ?? 0)%），"
                        + "其中 \(halfCovered) 类记满半季、"
                        + "\(full) 类每天都有"
                    if !uncovered.isEmpty {
                        text += "；\(uncovered.joined(separator: "、"))"
                            + "暂无记录（缺失不等于正常）"
                    }
                    if window.isCurrent {
                        text += "；本季还没过完，只算到昨日完整日，"
                            + "覆盖类数不与整季直接比"
                    }
                    line = text
                }
                return CoverageQuarter(
                    quarterStart: window.start,
                    isCurrentQuarter: window.isCurrent,
                    elapsedDays: window.elapsedDays,
                    coveredCategories: covered,
                    halfCoveredCategories: halfCovered,
                    fullCategories: full,
                    usableCategories: usable.count,
                    coveragePercent: percentValue,
                    uncoveredNames: uncovered, line: line)
            }
        let complete = quarters.filter { !$0.isCurrentQuarter }
        let summary: String
        if usable.isEmpty {
            summary = "覆盖季度：本轮指标读取失败，暂不能判断覆盖到几类"
                + "（不等于没有记录）。"
        } else if complete.allSatisfy({ $0.coveredCategories == 0 }) {
            summary = "覆盖季度：近 \(completeQuarterCount) 个完整季度"
                + "都暂无记录，缺失不等于正常，先确认手表同步与佩戴。"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        } else if complete.count >= 2, let current = quarters.last {
            let recent = complete[complete.count - 1]
            let prior = complete[complete.count - 2]
            var text = "覆盖季度：最近一个完整季度覆盖 "
                + "\(recent.coveredCategories) 类，上一个完整季度覆盖 "
                + "\(prior.coveredCategories) 类"
            if current.elapsedDays > 0 {
                text += "；本季至今覆盖 \(current.coveredCategories)/"
                    + "\(usable.count) 类"
                if !current.uncoveredNames.isEmpty {
                    text += "，还差"
                        + current.uncoveredNames.joined(separator: "、")
                        + "（缺失不等于正常）"
                }
            }
            summary = text + "。本季未过完，覆盖类数不与整季直接比多少；"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        } else {
            summary = "覆盖季度：先逐季看记录到几类。"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        }
        return CoverageQuarterlyCalendar(
            quarters: quarters, readFailedCategoryNames: failedNames,
            futureExcluded: futureExcluded, summaryLine: summary)
    }

    // MARK: - 内部计算

    private struct QuarterWindow {
        let start: Date
        let isCurrent: Bool
        let elapsedDays: Int
        let label: String
    }

    /// 3 个完整自然季度 + 本季完整日，由旧到新。
    private static func quarterWindows(today: Date,
                                       calendar: Calendar)
        -> [QuarterWindow] {
        let year = calendar.component(.year, from: today)
        let month = calendar.component(.month, from: today)
        let quarterFirstMonth = (month - 1) / 3 * 3 + 1
        let currentStart = calendar.date(from: DateComponents(
            year: year, month: quarterFirstMonth, day: 1)) ?? today
        let currentElapsed = max(0, calendar.dateComponents(
            [.day], from: currentStart, to: today).day ?? 0)
        var windows: [QuarterWindow] = []
        for offset in stride(from: completeQuarterCount, through: 1, by: -1) {
            guard let start = calendar.date(byAdding: .month,
                                            value: -3 * offset,
                                            to: currentStart),
                  let next = calendar.date(byAdding: .month, value: 3,
                                           to: start) else { continue }
            let days = calendar.dateComponents(
                [.day], from: start, to: next).day ?? 0
            windows.append(QuarterWindow(
                start: start, isCurrent: false, elapsedDays: days,
                label: quarterLabel(start, calendar: calendar)))
        }
        windows.append(QuarterWindow(
            start: currentStart, isCurrent: true,
            elapsedDays: currentElapsed,
            label: "本季至今（\(quarterLabel(currentStart, calendar: calendar))，"
                + "完整日 \(currentElapsed) 天）"))
        return windows
    }

    private static func quarterLabel(_ date: Date,
                                     calendar: Calendar) -> String {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let quarter = (month - 1) / 3 + 1
        return "\(year)年第\(quarter)季度（\(month)–\(month + 2)月）"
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
