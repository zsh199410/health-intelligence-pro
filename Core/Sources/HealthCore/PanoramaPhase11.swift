import Foundation

/// Build 125 身体全景十一期：完整度时段与覆盖时段。
/// 与十期年度区别：不再拉长时间，而是看记录落在一天
/// 里的哪个时段（晨 6–12 时、午 12–18 时、晚
/// 18–24 时、夜 0–6 时），窗口为近 90 个完整日，
/// 今天不进分母。
///
/// 重要口径：当前全景输入是每日汇总点，时间戳锚定在
/// 当日零点（趋势统计的 startDate、主睡眠的归日日期），
/// 并不代表实际测量时刻。这类零点锚点一律单列为
/// 「日汇总点（无时段信息）」并排除在时段分布之外，
/// 绝不算作夜间记录；只有带真实时刻的记录点才进
/// 时段统计。因此当前页面多半会如实显示暂无可分
/// 时段的记录点，这不等于没有记录、更不等于夜间
/// 测的。将来若喂入原始采样点，本逻辑可直接给出
/// 真实时段分布。两者都只描述记录落在何时、齐不齐，
/// 不是健康分数；某时段没记录不等于身体异常，缺失
/// 不等于正常，读取失败单独成态、不进分母。
public enum PanoramaPhase11 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    /// 统计窗口：近 90 个完整日（算到昨日）。
    public static let windowDays = 90

    public enum Daypart: String, CaseIterable, Equatable, Hashable {
        case morning
        case afternoon
        case evening
        case night

        public var label: String {
            switch self {
            case .morning: return "晨（6–12时）"
            case .afternoon: return "午（12–18时）"
            case .evening: return "晚（18–24时）"
            case .night: return "夜（0–6时）"
            }
        }

        /// 按本地小时归时段；零点整的日汇总锚点不在此判定，
        /// 由调用方先行单列排除。
        static func of(hour: Int) -> Daypart {
            switch hour {
            case 6..<12: return .morning
            case 12..<18: return .afternoon
            case 18..<24: return .evening
            default: return .night
            }
        }
    }

    // MARK: - 完整度时段（逐时段类·天占比）

    public struct CompletenessDaypart: Equatable {
        public let daypart: Daypart
        /// 该时段各类有记录天数之和（类·天，同类同日同时段多点算一天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 窗口完整日数）。
        public let possibleCategoryDays: Int
        /// 该时段完整度百分比；无可统计指标或全无带时刻
        /// 记录点时为 nil（暂不能判断，不报 0%）。
        public let completenessPercent: Int?
        public let line: String
    }

    public struct CompletenessDaypartCalendar: Equatable {
        /// 固定顺序：晨、午、晚、夜。
        public let dayparts: [CompletenessDaypart]
        /// 窗口内带真实时刻的记录点数（已进时段统计）。
        public let timestampedPoints: Int
        /// 窗口内零点锚定的日汇总点数（无时段信息，已排除）。
        public let dayAnchoredPoints: Int
        /// 窗口外的记录点数（早于窗口、今天与未来，已排除）。
        public let outsideWindowPoints: Int
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        public let summaryLine: String
    }

    /// 近 90 个完整日逐时段算完整度（类·天占比）。
    /// 零点锚定的日汇总点单列排除，绝不算夜间；
    /// 全无带时刻记录点时百分比为 nil、明说暂不能判断。
    public static func completenessDaypartCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CompletenessDaypartCalendar {
        let scan = scanPoints(categories: categories, now: now,
                              calendar: calendar)
        let possible = scan.usableCount * windowDays
        let totalCategoryDays = Daypart.allCases.reduce(0) {
            $0 + (scan.categoryDays[$1] ?? 0)
        }
        let dayparts = Daypart.allCases.map { part -> CompletenessDaypart in
            let days = scan.categoryDays[part] ?? 0
            let percentValue = (scan.usableCount > 0
                                && totalCategoryDays > 0)
                ? percent(days, possible) : nil
            let line: String
            if scan.usableCount == 0 {
                line = "\(part.label)：本轮没有可统计的指标，"
                    + "暂不能判断时段完整度（不等于没有记录）"
            } else if totalCategoryDays == 0 {
                line = "\(part.label)：暂无带时刻的记录点，"
                    + "暂不能判断该时段完整度"
                    + "（日汇总点无时段信息，不算夜间记录）"
            } else if days == 0 {
                line = "\(part.label)：近 \(windowDays) 个完整日里"
                    + "没有带时刻的记录，完整度 0%"
                    + "（缺失不等于正常）"
            } else {
                line = "\(part.label)：完整度 \(percentValue ?? 0)%"
                    + "（记录 \(days)/\(possible) 类·天）"
            }
            return CompletenessDaypart(
                daypart: part, categoryDays: days,
                possibleCategoryDays: possible,
                completenessPercent: percentValue, line: line)
        }
        let summary: String
        if scan.usableCount == 0 {
            summary = "完整度时段：本轮指标读取失败，"
                + "暂不能判断记录落在哪个时段（不等于没有记录）。"
        } else if totalCategoryDays == 0 {
            summary = "完整度时段：近 \(windowDays) 个完整日里"
                + "暂无带时刻的记录点，暂不能判断时段分布；"
                + "这不等于没有记录，更不等于夜间测的。"
                + anchoredNote(scan.dayAnchoredPoints)
                + "完整度只说明记录齐不齐，不是健康分数。"
        } else {
            let ranked = dayparts.sorted {
                $0.categoryDays > $1.categoryDays
            }
            var text = "完整度时段：近 \(windowDays) 个完整日里"
                + "记录最集中在\(ranked.first?.daypart.label ?? "")"
                + "（\(ranked.first?.completenessPercent ?? 0)%）"
            if let last = ranked.last, last.categoryDays == 0 {
                text += "，\(last.daypart.label)暂无带时刻的记录"
                    + "（缺失不等于正常）"
            }
            summary = text + "。"
                + anchoredNote(scan.dayAnchoredPoints)
                + "时段差只提示记录习惯与佩戴时段，"
                + "不代表身体状态；完整度只说明记录齐不齐，"
                + "不是健康分数。"
        }
        return CompletenessDaypartCalendar(
            dayparts: dayparts,
            timestampedPoints: scan.timestampedPoints,
            dayAnchoredPoints: scan.dayAnchoredPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            readFailedCategoryNames: scan.failedNames,
            summaryLine: summary)
    }

    // MARK: - 覆盖时段（逐时段覆盖到几类）

    public struct CoverageDaypart: Equatable {
        public let daypart: Daypart
        /// 该时段至少有一天记录的指标类数。
        public let coveredCategories: Int
        /// 可统计指标类数（读取失败不进分母）。
        public let usableCategories: Int
        /// 覆盖类数占可统计类数百分比；无可统计指标或
        /// 全无带时刻记录点时为 nil。
        public let coveragePercent: Int?
        /// 该时段一天记录都没有的指标名。
        public let uncoveredNames: [String]
        public let line: String
    }

    public struct CoverageDaypartCalendar: Equatable {
        /// 固定顺序：晨、午、晚、夜。
        public let dayparts: [CoverageDaypart]
        public let timestampedPoints: Int
        public let dayAnchoredPoints: Int
        public let outsideWindowPoints: Int
        public let readFailedCategoryNames: [String]
        public let summaryLine: String
    }

    /// 近 90 个完整日逐时段看覆盖到几类：该时段至少
    /// 有一天带时刻记录算覆盖到。零点锚点单列排除；
    /// 全无带时刻记录点时明说暂不能判断，不报覆盖 0 类。
    public static func coverageDaypartCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CoverageDaypartCalendar {
        let scan = scanPoints(categories: categories, now: now,
                              calendar: calendar)
        let hasTimestamped = scan.timestampedPoints > 0
        let dayparts = Daypart.allCases.map { part -> CoverageDaypart in
            let coveredNames = scan.coveredNames[part] ?? []
            let uncovered = scan.usableNames.filter {
                !coveredNames.contains($0)
            }
            let percentValue = (scan.usableCount > 0 && hasTimestamped)
                ? percent(coveredNames.count, scan.usableCount) : nil
            let line: String
            if scan.usableCount == 0 {
                line = "\(part.label)：本轮没有可统计的指标，"
                    + "暂不能判断时段覆盖（不等于没有记录）"
            } else if !hasTimestamped {
                line = "\(part.label)：暂无带时刻的记录点，"
                    + "暂不能判断该时段覆盖到几类"
                    + "（日汇总点无时段信息，不算夜间记录）"
            } else if coveredNames.isEmpty {
                line = "\(part.label)：\(scan.usableCount) 类指标"
                    + "都没有带时刻的记录，覆盖 0 类"
                    + "（缺失不等于正常）"
            } else {
                var text = "\(part.label)：覆盖 \(coveredNames.count)/"
                    + "\(scan.usableCount) 类（\(percentValue ?? 0)%）"
                if !uncovered.isEmpty {
                    text += "；\(uncovered.joined(separator: "、"))"
                        + "该时段暂无记录（缺失不等于正常）"
                }
                line = text
            }
            return CoverageDaypart(
                daypart: part,
                coveredCategories: coveredNames.count,
                usableCategories: scan.usableCount,
                coveragePercent: percentValue,
                uncoveredNames: uncovered, line: line)
        }
        let summary: String
        if scan.usableCount == 0 {
            summary = "覆盖时段：本轮指标读取失败，"
                + "暂不能判断各时段覆盖到几类（不等于没有记录）。"
        } else if !hasTimestamped {
            summary = "覆盖时段：近 \(windowDays) 个完整日里"
                + "暂无带时刻的记录点，暂不能判断各时段覆盖"
                + "到几类；这不等于没有记录，更不等于夜间测的。"
                + anchoredNote(scan.dayAnchoredPoints)
                + "覆盖只说明记录到几类，不是健康分数。"
        } else {
            let best = dayparts.max {
                $0.coveredCategories < $1.coveredCategories
            }
            summary = "覆盖时段：\(best?.daypart.label ?? "")"
                + "覆盖最广（\(best?.coveredCategories ?? 0)/"
                + "\(scan.usableCount) 类）。"
                + anchoredNote(scan.dayAnchoredPoints)
                + "某时段没覆盖到只说明那段时间没记录到，"
                + "不等于身体异常；覆盖只说明记录到几类，"
                + "不是健康分数。"
        }
        return CoverageDaypartCalendar(
            dayparts: dayparts,
            timestampedPoints: scan.timestampedPoints,
            dayAnchoredPoints: scan.dayAnchoredPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            readFailedCategoryNames: scan.failedNames,
            summaryLine: summary)
    }

    // MARK: - 内部计算

    private struct Scan {
        let usableCount: Int
        let usableNames: [String]
        let failedNames: [String]
        let timestampedPoints: Int
        let dayAnchoredPoints: Int
        let outsideWindowPoints: Int
        /// 逐时段类·天（同类同日同时段只算一天）。
        let categoryDays: [Daypart: Int]
        /// 逐时段有记录的指标名（按输入顺序）。
        let coveredNames: [Daypart: [String]]
    }

    /// 扫一遍全部记录点：窗口为近 90 个完整日
    /// [今日-90 天, 今日)，今天与未来、窗口外单列；
    /// 零点整锚点单列为日汇总点，不进时段；
    /// 非有限值剔除不计数。
    private static func scanPoints(categories: [CategoryInput],
                                   now: Date,
                                   calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        let usable = categories.filter { !$0.readFailed }
        var timestamped = 0
        var anchored = 0
        var outside = 0
        var categoryDays: [Daypart: Int] = [:]
        var coveredNames: [Daypart: [String]] = [:]
        for category in usable {
            var seen: Set<String> = []
            var partsSeen: Set<Daypart> = []
            for point in category.points where point.value.isFinite {
                let day = calendar.startOfDay(for: point.recordedAt)
                guard day >= windowStart && day < today else {
                    outside += 1
                    continue
                }
                if point.recordedAt == day {
                    anchored += 1
                    continue
                }
                timestamped += 1
                let hour = calendar.component(.hour,
                                              from: point.recordedAt)
                let part = Daypart.of(hour: hour)
                partsSeen.insert(part)
                let key = "\(part.rawValue)|\(day.timeIntervalSince1970)"
                if seen.insert(key).inserted {
                    categoryDays[part, default: 0] += 1
                }
            }
            for part in Daypart.allCases where partsSeen.contains(part) {
                coveredNames[part, default: []].append(category.name)
            }
        }
        return Scan(usableCount: usable.count,
                    usableNames: usable.map(\.name),
                    failedNames: categories.filter(\.readFailed)
                        .map(\.name),
                    timestampedPoints: timestamped,
                    dayAnchoredPoints: anchored,
                    outsideWindowPoints: outside,
                    categoryDays: categoryDays,
                    coveredNames: coveredNames)
    }

    private static func anchoredNote(_ count: Int) -> String {
        count > 0
            ? "另有 \(count) 个日汇总点时间戳锚定在当日零点、"
                + "无时段信息，已排除在时段分布外。"
            : ""
    }

    private static func percent(_ numerator: Int,
                                _ denominator: Int) -> Int? {
        denominator > 0
            ? Int((Double(numerator) / Double(denominator) * 100).rounded())
            : nil
    }
}
