import Foundation

/// Build 100 身体全景六期：完整度季节趋势与覆盖季节趋势。
/// 两者都只描述记录齐不齐、覆盖到几类，不代表身体好坏，
/// 也不是健康分数；没记录不等于身体异常，缺失不等于正常，
/// 无记录日不按零值计算，读取失败单独成态、不进分母。
/// 季节口径与把脉五期等一致：春 3–5 / 夏 6–8 / 秋 9–11 /
/// 冬 12–2 月，冬以起始 12 月所在年命名；本季只算到昨日
/// 完整日，未过完不与整季直接比条数。
public enum PanoramaPhase6 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    /// 本季完整日满此数才与上一季、去年同季对照完整度。
    public static let minimumCurrentSeasonDays = 14
    /// 完整度差不足此百分点说基本接近。
    public static let seasonalChangeThresholdPercent = 5

    // MARK: - 完整度季节趋势（最近五个自然季）

    public struct SeasonCompleteness: Equatable {
        public let label: String
        public let isCurrentSeason: Bool
        /// 该季已走完的完整日数（本季算到昨日）。
        public let elapsedDays: Int
        /// 该季各类有记录天数之和（类·天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 完整日数）。
        public let possibleCategoryDays: Int
        /// 完整度百分比；没有可统计指标或完整日为 0 时为 nil。
        public let completenessPercent: Int?
        public let line: String
    }

    public struct CompletenessSeasonalTrend: Equatable {
        /// 由旧到新，最后一季是本季至今。
        public let seasons: [SeasonCompleteness]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 时间在未来的记录点数（已排除）。
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 逐季算整体完整度：有记录的类·天占应有类·天的比例。
    /// 同日多点只算一天，未来点不计，今天不进完整日口径；
    /// 本季完整日满 14 天才与上一季、去年同季对照，
    /// 差不足 5 个百分点说基本接近。
    public static func completenessSeasonalTrend(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CompletenessSeasonalTrend {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let futureExcluded = usable.reduce(0) { total, category in
            total + category.points.filter {
                $0.value.isFinite
                    && calendar.startOfDay(for: $0.recordedAt) > today
            }.count
        }
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today,
                           calendar: calendar)
        }
        let seasons = seasonWindows(now: now, calendar: calendar)
            .map { window -> SeasonCompleteness in
                let elapsed = max(0, calendar.dateComponents(
                    [.day], from: window.start,
                    to: min(window.end, today)).day ?? 0)
                let end = calendar.date(byAdding: .day, value: elapsed,
                                        to: window.start) ?? window.start
                let categoryDays = recordedDays.reduce(0) { total, days in
                    total + days.filter { $0 >= window.start && $0 < end }
                        .count
                }
                let possible = usable.count * elapsed
                let percent = possible > 0
                    ? Int((Double(categoryDays) / Double(possible) * 100)
                        .rounded())
                    : nil
                let line: String
                if usable.isEmpty {
                    line = "\(window.label)：本轮没有可统计的指标，"
                        + "暂不能判断完整度（不等于没有记录）"
                } else if elapsed == 0 {
                    line = "\(window.label)：本季刚开始，还没有完整日，"
                        + "先不判断完整度"
                } else if categoryDays == 0 {
                    line = "\(window.label)：\(elapsed) 个完整日里 "
                        + "\(usable.count) 类指标都没有记录，完整度 0%"
                        + "（缺失不等于正常，先确认手表同步）"
                } else {
                    var text = "\(window.label)：完整度 \(percent ?? 0)%"
                        + "（记录 \(categoryDays)/\(possible) 类·天，"
                        + "\(elapsed) 个完整日）"
                    if window.isCurrent {
                        text += "；本季还没过完，只算到昨日完整日"
                    }
                    line = text
                }
                return SeasonCompleteness(
                    label: window.label,
                    isCurrentSeason: window.isCurrent,
                    elapsedDays: elapsed, categoryDays: categoryDays,
                    possibleCategoryDays: possible,
                    completenessPercent: percent, line: line)
            }
        let summary: String
        if usable.isEmpty {
            summary = "完整度季节：本轮指标读取失败，暂不能判断记录完整度"
                + "（不等于没有记录）。"
        } else if seasons.allSatisfy({ $0.categoryDays == 0 }) {
            summary = "完整度季节：近五季都暂无记录，缺失不等于正常，"
                + "先确认手表同步与佩戴。完整度只说明记录齐不齐，"
                + "不是健康分数。"
        } else if let current = seasons.last,
                  current.elapsedDays >= minimumCurrentSeasonDays,
                  let currentPercent = current.completenessPercent {
            var parts = ["本季完整度 \(currentPercent)%"
                + "（\(current.elapsedDays) 个完整日）"]
            if seasons.count >= 2,
               let prior = seasons[seasons.count - 2]
                   .completenessPercent {
                parts.append(comparisonText(
                    label: "上一季", current: currentPercent, other: prior))
            }
            if seasons.count >= 5,
               let lastYear = seasons[seasons.count - 5]
                   .completenessPercent {
                parts.append(comparisonText(
                    label: "去年同季", current: currentPercent,
                    other: lastYear))
            }
            summary = "完整度季节：" + parts.joined(separator: "；")
                + "。完整度只说明记录齐不齐，不是健康分数，"
                + "季节差不证明季节是原因。"
                + futureNote(futureExcluded)
        } else {
            summary = "完整度季节：本季完整日还不满 "
                + "\(minimumCurrentSeasonDays) 天，先逐季看记录齐不齐，"
                + "暂不与上一季、去年同季对照。"
                + "完整度只说明记录齐不齐，不是健康分数。"
                + futureNote(futureExcluded)
        }
        return CompletenessSeasonalTrend(
            seasons: seasons, readFailedCategoryNames: failedNames,
            futureExcluded: futureExcluded, summaryLine: summary)
    }

    // MARK: - 覆盖季节趋势（逐季覆盖到几类）

    public struct SeasonCoverage: Equatable {
        public let label: String
        public let isCurrentSeason: Bool
        /// 该季已走完的完整日数（本季算到昨日）。
        public let elapsedDays: Int
        /// 该季至少有一天记录的指标类数。
        public let coveredCategories: Int
        /// 该季有记录天数达到完整日一半及以上的指标类数。
        public let halfCoveredCategories: Int
        /// 可统计指标类数（读取失败不进分母）。
        public let usableCategories: Int
        /// 覆盖类数占可统计类数百分比；无可统计指标时为 nil。
        public let coveragePercent: Int?
        /// 该季一天记录都没有的指标名。
        public let uncoveredNames: [String]
        public let line: String
    }

    public struct CoverageSeasonalTrend: Equatable {
        /// 由旧到新，最后一季是本季至今。
        public let seasons: [SeasonCoverage]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        /// 时间在未来的记录点数（已排除）。
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 逐季看覆盖到几类：至少有一天记录算覆盖到，
    /// 另数有记录天数达到完整日一半及以上的类数。
    /// 本季未过完，覆盖类数不能与整季直接比多少，
    /// 只报本季至今覆盖到几类、还差哪几类。
    public static func coverageSeasonalTrend(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CoverageSeasonalTrend {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let futureExcluded = usable.reduce(0) { total, category in
            total + category.points.filter {
                $0.value.isFinite
                    && calendar.startOfDay(for: $0.recordedAt) > today
            }.count
        }
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today,
                           calendar: calendar)
        }
        let seasons = seasonWindows(now: now, calendar: calendar)
            .map { window -> SeasonCoverage in
                let elapsed = max(0, calendar.dateComponents(
                    [.day], from: window.start,
                    to: min(window.end, today)).day ?? 0)
                let end = calendar.date(byAdding: .day, value: elapsed,
                                        to: window.start) ?? window.start
                var covered = 0
                var halfCovered = 0
                var uncovered: [String] = []
                for (index, days) in recordedDays.enumerated() {
                    let inSeason = days.filter {
                        $0 >= window.start && $0 < end
                    }.count
                    if inSeason > 0 {
                        covered += 1
                        if elapsed > 0, inSeason * 2 >= elapsed {
                            halfCovered += 1
                        }
                    } else {
                        uncovered.append(usable[index].name)
                    }
                }
                let percent = usable.isEmpty
                    ? nil
                    : Int((Double(covered) / Double(usable.count) * 100)
                        .rounded())
                let line: String
                if usable.isEmpty {
                    line = "\(window.label)：本轮没有可统计的指标，"
                        + "暂不能判断覆盖（不等于没有记录）"
                } else if elapsed == 0 {
                    line = "\(window.label)：本季刚开始，还没有完整日，"
                        + "先不判断覆盖"
                } else if covered == 0 {
                    line = "\(window.label)：\(usable.count) 类指标"
                        + "都没有记录，覆盖 0 类"
                        + "（缺失不等于正常，先确认手表同步）"
                } else {
                    var text = "\(window.label)：覆盖 \(covered)/"
                        + "\(usable.count) 类（\(percent ?? 0)%），"
                        + "其中 \(halfCovered) 类记满半季天数"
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
                return SeasonCoverage(
                    label: window.label,
                    isCurrentSeason: window.isCurrent,
                    elapsedDays: elapsed, coveredCategories: covered,
                    halfCoveredCategories: halfCovered,
                    usableCategories: usable.count,
                    coveragePercent: percent, uncoveredNames: uncovered,
                    line: line)
            }
        let summary: String
        if usable.isEmpty {
            summary = "覆盖季节：本轮指标读取失败，暂不能判断覆盖到几类"
                + "（不等于没有记录）。"
        } else if seasons.allSatisfy({ $0.coveredCategories == 0 }) {
            summary = "覆盖季节：近五季都暂无记录，缺失不等于正常，"
                + "先确认手表同步与佩戴。覆盖只说明记录到几类，"
                + "不是健康分数。"
        } else if let current = seasons.last {
            var text = "覆盖季节：本季至今覆盖 "
                + "\(current.coveredCategories)/\(usable.count) 类"
            if seasons.count >= 2 {
                let prior = seasons[seasons.count - 2]
                text += "；上一季整季覆盖 \(prior.coveredCategories)/"
                    + "\(usable.count) 类"
            }
            if seasons.count >= 5 {
                let lastYear = seasons[seasons.count - 5]
                text += "；去年同季整季覆盖 "
                    + "\(lastYear.coveredCategories)/\(usable.count) 类"
            }
            if !current.uncoveredNames.isEmpty {
                text += "；本季还差"
                    + current.uncoveredNames.joined(separator: "、")
                    + "（缺失不等于正常）"
            }
            summary = text + "。本季未过完，覆盖类数不与整季直接比多少；"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        } else {
            summary = "覆盖季节：先逐季看记录到几类。"
                + "覆盖只说明记录到几类，不是健康分数。"
                + futureNote(futureExcluded)
        }
        return CoverageSeasonalTrend(
            seasons: seasons, readFailedCategoryNames: failedNames,
            futureExcluded: futureExcluded, summaryLine: summary)
    }

    // MARK: - 内部计算

    private struct SeasonWindow {
        let label: String
        let start: Date
        let end: Date
        let isCurrent: Bool
    }

    /// 最近五个自然季窗口，由旧到新，最后一季是本季。
    private static func seasonWindows(now: Date,
                                      calendar: Calendar) -> [SeasonWindow] {
        let year = calendar.component(.year, from: now)
        let month = calendar.component(.month, from: now)
        let startMonth: Int
        let startYear: Int
        switch month {
        case 3...5: startMonth = 3; startYear = year
        case 6...8: startMonth = 6; startYear = year
        case 9...11: startMonth = 9; startYear = year
        case 12: startMonth = 12; startYear = year
        default: startMonth = 12; startYear = year - 1
        }
        guard let currentStart = calendar.date(from: DateComponents(
            year: startYear, month: startMonth, day: 1)) else { return [] }
        func seasonName(startMonth: Int) -> String {
            switch startMonth {
            case 3: return "春（3–5月）"
            case 6: return "夏（6–8月）"
            case 9: return "秋（9–11月）"
            default: return "冬（12–2月）"
            }
        }
        var windows: [SeasonWindow] = []
        for offset in stride(from: 4, through: 0, by: -1) {
            guard let start = calendar.date(byAdding: .month,
                                            value: -3 * offset,
                                            to: currentStart),
                  let end = calendar.date(byAdding: .month, value: 3,
                                          to: start) else { continue }
            let startYearValue = calendar.component(.year, from: start)
            let startMonthValue = calendar.component(.month, from: start)
            windows.append(SeasonWindow(
                label: "\(startYearValue)年"
                    + seasonName(startMonth: startMonthValue),
                start: start, end: end, isCurrent: offset == 0))
        }
        return windows
    }

    private static func comparisonText(label: String, current: Int,
                                       other: Int) -> String {
        let delta = current - other
        if abs(delta) < seasonalChangeThresholdPercent {
            return "与\(label) \(other)% 基本接近"
        }
        let direction = delta > 0 ? "高" : "低"
        return "比\(label) \(other)% \(direction)约 \(abs(delta)) 个百分点"
    }

    private static func futureNote(_ count: Int) -> String {
        count > 0 ? "有 \(count) 条记录时间在未来，已排除。" : ""
    }

    /// 有记录的自然日集合：同日多点算一天，未来点与非有限值剔除。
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
