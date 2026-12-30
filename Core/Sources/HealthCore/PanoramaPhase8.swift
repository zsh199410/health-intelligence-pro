import Foundation

/// Build 110 身体全景八期：完整度月历与覆盖月历。
/// 与七期周历区别：拉长到月尺度——6 个完整自然月加本月
/// 截至昨日的完整日，今天不进分母；完整度另拆上半月
/// （1–15 日）与下半月（16 日至月末），看记录缺口落在
/// 月初还是月末。覆盖月历逐月看覆盖到几类、记满半月
/// 几类、每天都有几类与未覆盖名单。两者都只描述记录
/// 齐不齐，不是健康分数；没记录不等于身体异常，缺失
/// 不等于正常，无记录日不按零值计算，读取失败单独
/// 成态、不进分母。主睡眠只读近 186 天，更早月份的
/// 主睡眠可能缺失，完整度与覆盖会被低估（页面另有说明）。
public enum PanoramaPhase8 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    /// 完整月数（不含本月）。
    public static let completeMonthCount = 6
    /// 完整度差不足此百分点说基本接近。
    public static let changeThresholdPercent = 5

    // MARK: - 完整度月历（6 个完整月 + 本月完整日）

    public struct CompletenessMonth: Equatable {
        public let monthStart: Date
        public let isCurrentMonth: Bool
        /// 已走完的完整日数：整月为当月天数，本月为 1 日到昨日。
        public let elapsedDays: Int
        /// 该月各类有记录天数之和（类·天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 完整日数）。
        public let possibleCategoryDays: Int
        /// 完整度百分比；无可统计指标或完整日为 0 时为 nil。
        public let completenessPercent: Int?
        /// 上半月（1–15 日）完整度；无上半月完整日时为 nil。
        public let firstHalfPercent: Int?
        /// 下半月（16 日至月末）完整度；无下半月完整日时为 nil。
        public let secondHalfPercent: Int?
        public let line: String
    }

    public struct CompletenessMonthlyCalendar: Equatable {
        /// 由旧到新：6 个完整月，最后一项是本月完整日。
        public let months: [CompletenessMonth]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 时间在未来的记录点数（已排除）。
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 逐月算完整度（类·天占比），并拆上/下半月。
    /// 同日多点只算一天，今天与未来点不计；汇总拿最近
    /// 3 个完整月与此前 3 个完整月的类·天占比对照，
    /// 差不足 5 个百分点说基本接近；本月未过完不进对照。
    public static func completenessMonthlyCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CompletenessMonthlyCalendar {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let futureExcluded = futureCount(usable, today: today,
                                         calendar: calendar)
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today,
                           calendar: calendar)
        }
        let months = monthWindows(today: today, calendar: calendar)
            .map { window -> CompletenessMonth in
                let end = calendar.date(byAdding: .day,
                                        value: window.elapsedDays,
                                        to: window.start) ?? window.start
                var categoryDays = 0
                var firstHalfDays = 0
                var secondHalfDays = 0
                for days in recordedDays {
                    for day in days where day >= window.start && day < end {
                        categoryDays += 1
                        if calendar.component(.day, from: day) <= 15 {
                            firstHalfDays += 1
                        } else {
                            secondHalfDays += 1
                        }
                    }
                }
                let firstHalfElapsed = min(15, window.elapsedDays)
                let secondHalfElapsed = window.elapsedDays - firstHalfElapsed
                let possible = usable.count * window.elapsedDays
                let percentValue = percent(categoryDays, possible)
                let firstHalfPercent = percent(
                    firstHalfDays, usable.count * firstHalfElapsed)
                let secondHalfPercent = percent(
                    secondHalfDays, usable.count * secondHalfElapsed)
                let line: String
                if usable.isEmpty {
                    line = "\(window.label)：本轮没有可统计的指标，"
                        + "暂不能判断完整度（不等于没有记录）"
                } else if window.elapsedDays == 0 {
                    line = "\(window.label)：本月刚开始，还没有完整日，"
                        + "先不判断完整度"
                } else if categoryDays == 0 {
                    line = "\(window.label)：\(window.elapsedDays) 个完整日里 "
                        + "\(usable.count) 类指标都没有记录，完整度 0%"
                        + "（缺失不等于正常，先确认手表同步）"
                } else {
                    var text = "\(window.label)：完整度 \(percentValue ?? 0)%"
                        + "（记录 \(categoryDays)/\(possible) 类·天"
                    if let firstHalfPercent {
                        text += "，上半月 \(firstHalfPercent)%"
                    }
                    if let secondHalfPercent {
                        text += "，下半月 \(secondHalfPercent)%"
                    }
                    text += "）"
                    if window.isCurrent {
                        text += "；本月还没过完，只算到昨日完整日，"
                            + "不与整月直接比"
                    }
                    line = text
                }
                return CompletenessMonth(
                    monthStart: window.start,
                    isCurrentMonth: window.isCurrent,
                    elapsedDays: window.elapsedDays,
                    categoryDays: categoryDays,
                    possibleCategoryDays: possible,
                    completenessPercent: percentValue,
                    firstHalfPercent: firstHalfPercent,
                    secondHalfPercent: secondHalfPercent, line: line)
            }
        let complete = months.filter { !$0.isCurrentMonth }
        let summary: String
        if usable.isEmpty {
            summary = "完整度月历：本轮指标读取失败，暂不能判断记录完整度"
                + "（不等于没有记录）。"
        } else if complete.allSatisfy({ $0.categoryDays == 0 }) {
            summary = "完整度月历：近 \(completeMonthCount) 个完整月都暂无记录，"
                + "缺失不等于正常，先确认手表同步与佩戴。"
                + "完整度只说明记录齐不齐，不是健康分数。"
                + futureNote(futureExcluded)
        } else {
            let recent = Array(complete.suffix(3))
            let prior = Array(complete.dropLast(3).suffix(3))
            let recentPercent = percent(
                recent.reduce(0) { $0 + $1.categoryDays },
                recent.reduce(0) { $0 + $1.possibleCategoryDays }) ?? 0
            let priorPercent = percent(
                prior.reduce(0) { $0 + $1.categoryDays },
                prior.reduce(0) { $0 + $1.possibleCategoryDays }) ?? 0
            let delta = recentPercent - priorPercent
            let comparison: String
            if abs(delta) < changeThresholdPercent {
                comparison = "与此前 3 个月 \(priorPercent)% 基本接近"
            } else {
                comparison = "比此前 3 个月 \(priorPercent)% "
                    + "\(delta > 0 ? "高" : "低")约 \(abs(delta)) 个百分点"
            }
            summary = "完整度月历：最近 3 个完整月完整度 \(recentPercent)%"
                + "，\(comparison)。"
                + "完整度只说明记录齐不齐，不是健康分数，"
                + "上半月与下半月差只提示记录习惯，不代表身体状态。"
                + futureNote(futureExcluded)
        }
        return CompletenessMonthlyCalendar(
            months: months, readFailedCategoryNames: failedNames,
            futureExcluded: futureExcluded, summaryLine: summary)
    }

    // MARK: - 覆盖月历（逐月覆盖到几类）

    public struct CoverageMonth: Equatable {
        public let monthStart: Date
        public let isCurrentMonth: Bool
        /// 已走完的完整日数：整月为当月天数，本月为 1 日到昨日。
        public let elapsedDays: Int
        /// 该月至少有一天记录的指标类数。
        public let coveredCategories: Int
        /// 该月有记录天数达到完整日一半及以上的指标类数。
        public let halfCoveredCategories: Int
        /// 该月每个完整日都有记录的指标类数。
        public let fullCategories: Int
        /// 可统计指标类数（读取失败不进分母）。
        public let usableCategories: Int
        /// 覆盖类数占可统计类数百分比；无可统计指标时为 nil。
        public let coveragePercent: Int?
        /// 该月一天记录都没有的指标名。
        public let uncoveredNames: [String]
        public let line: String
    }

    public struct CoverageMonthlyCalendar: Equatable {
        /// 由旧到新：6 个完整月，最后一项是本月完整日。
        public let months: [CoverageMonth]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 时间在未来的记录点数（已排除）。
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 逐月看覆盖到几类：至少有一天记录算覆盖到，另数
    /// 记满半月与每天都有的类数。本月未过完，覆盖类数
    /// 不能与整月直接比多少，只报本月至今覆盖几类、
    /// 还差哪几类；汇总比最近 3 个月与此前 3 个月的
    /// 月均覆盖类数。
    public static func coverageMonthlyCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CoverageMonthlyCalendar {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let futureExcluded = futureCount(usable, today: today,
                                         calendar: calendar)
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today,
                           calendar: calendar)
        }
        let months = monthWindows(today: today, calendar: calendar)
            .map { window -> CoverageMonth in
                let end = calendar.date(byAdding: .day,
                                        value: window.elapsedDays,
                                        to: window.start) ?? window.start
                var covered = 0
                var halfCovered = 0
                var full = 0
                var uncovered: [String] = []
                for (index, days) in recordedDays.enumerated() {
                    let inMonth = days.filter {
                        $0 >= window.start && $0 < end
                    }.count
                    if inMonth > 0 {
                        covered += 1
                        if inMonth * 2 >= window.elapsedDays {
                            halfCovered += 1
                        }
                        if inMonth == window.elapsedDays { full += 1 }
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
                    line = "\(window.label)：本月刚开始，还没有完整日，"
                        + "先不判断覆盖"
                } else if covered == 0 {
                    line = "\(window.label)：\(usable.count) 类指标"
                        + "都没有记录，覆盖 0 类"
                        + "（缺失不等于正常，先确认手表同步）"
                } else {
                    var text = "\(window.label)：覆盖 \(covered)/"
                        + "\(usable.count) 类（\(percentValue ?? 0)%），"
                        + "其中 \(halfCovered) 类记满半月、"
                        + "\(full) 类每天都有"
                    if !uncovered.isEmpty {
                        text += "；\(uncovered.joined(separator: "、"))"
                            + "暂无记录（缺失不等于正常）"
                    }
                    if window.isCurrent {
                        text += "；本月还没过完，只算到昨日完整日，"
                            + "覆盖类数不与整月直接比"
                    }
                    line = text
                }
                return CoverageMonth(
                    monthStart: window.start,
                    isCurrentMonth: window.isCurrent,
                    elapsedDays: window.elapsedDays,
                    coveredCategories: covered,
                    halfCoveredCategories: halfCovered,
                    fullCategories: full,
                    usableCategories: usable.count,
                    coveragePercent: percentValue,
                    uncoveredNames: uncovered, line: line)
            }
        let complete = months.filter { !$0.isCurrentMonth }
        let summary: String
        if usable.isEmpty {
            summary = "覆盖月历：本轮指标读取失败，暂不能判断覆盖到几类"
                + "（不等于没有记录）。"
        } else if complete.allSatisfy({ $0.coveredCategories == 0 }) {
            summary = "覆盖月历：近 \(completeMonthCount) 个完整月都暂无记录，"
                + "缺失不等于正常，先确认手表同步与佩戴。"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        } else if let current = months.last {
            let recent = Array(complete.suffix(3))
            let prior = Array(complete.dropLast(3).suffix(3))
            let recentAverage = Double(
                recent.reduce(0) { $0 + $1.coveredCategories })
                / Double(max(1, recent.count))
            let priorAverage = Double(
                prior.reduce(0) { $0 + $1.coveredCategories })
                / Double(max(1, prior.count))
            var text = "覆盖月历：最近 3 个完整月平均覆盖 "
                + "\(oneDecimal(recentAverage)) 类，此前 3 个月平均 "
                + "\(oneDecimal(priorAverage)) 类"
            if current.elapsedDays > 0 {
                text += "；本月至今覆盖 \(current.coveredCategories)/"
                    + "\(usable.count) 类"
                if !current.uncoveredNames.isEmpty {
                    text += "，还差"
                        + current.uncoveredNames.joined(separator: "、")
                        + "（缺失不等于正常）"
                }
            }
            summary = text + "。本月未过完，覆盖类数不与整月直接比多少；"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        } else {
            summary = "覆盖月历：先逐月看记录到几类。"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        }
        return CoverageMonthlyCalendar(
            months: months, readFailedCategoryNames: failedNames,
            futureExcluded: futureExcluded, summaryLine: summary)
    }

    // MARK: - 内部计算

    private struct MonthWindow {
        let start: Date
        let isCurrent: Bool
        let elapsedDays: Int
        let label: String
    }

    /// 6 个完整自然月 + 本月完整日，由旧到新。
    private static func monthWindows(today: Date,
                                     calendar: Calendar) -> [MonthWindow] {
        let components = calendar.dateComponents([.year, .month], from: today)
        let currentStart = calendar.date(from: components) ?? today
        let currentElapsed = max(0, calendar.dateComponents(
            [.day], from: currentStart, to: today).day ?? 0)
        var windows: [MonthWindow] = []
        for offset in stride(from: completeMonthCount, through: 1, by: -1) {
            guard let start = calendar.date(byAdding: .month,
                                            value: -offset,
                                            to: currentStart),
                  let next = calendar.date(byAdding: .month, value: 1,
                                           to: start) else { continue }
            let days = calendar.dateComponents(
                [.day], from: start, to: next).day ?? 0
            windows.append(MonthWindow(
                start: start, isCurrent: false, elapsedDays: days,
                label: yearMonth(start, calendar: calendar)))
        }
        windows.append(MonthWindow(
            start: currentStart, isCurrent: true,
            elapsedDays: currentElapsed,
            label: "本月至今（\(yearMonth(currentStart, calendar: calendar))，"
                + "完整日 \(currentElapsed) 天）"))
        return windows
    }

    private static func yearMonth(_ date: Date,
                                  calendar: Calendar) -> String {
        "\(calendar.component(.year, from: date))年"
            + "\(calendar.component(.month, from: date))月"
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
}
