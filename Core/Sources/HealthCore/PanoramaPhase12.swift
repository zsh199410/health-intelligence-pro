import Foundation

/// Build 130 身体全景十二期：完整度工作日周末与
/// 覆盖工作日周末。窗口为近 90 个完整日，今天不进
/// 分母；周六、周日为周末，其余为工作日（与一周
/// 起始日设置无关，法定节假日与调休不在此口径内，
/// 明示只按星期几分）。
///
/// 与十一期时段的区别：本期只看记录落在哪个日期，
/// 零点锚定的日汇总点归日日期明确，按该日是工作日
/// 还是周末正常计入，不排除、也不需要带真实时刻。
/// 两者都只描述记录齐不齐、覆盖到几类，不是健康
/// 分数；工作日与周末差只提示记录习惯与佩戴差异，
/// 不代表身体状态，某边没记录不等于身体异常，
/// 缺失不等于正常，读取失败单独成态、不进分母。
public enum PanoramaPhase12 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    /// 统计窗口：近 90 个完整日（算到昨日）。
    public static let windowDays = 90

    public enum DayKind: String, CaseIterable, Equatable, Hashable {
        case weekday
        case weekend

        public var label: String {
            switch self {
            case .weekday: return "工作日（周一至周五）"
            case .weekend: return "周末（周六、周日）"
            }
        }

        /// 按本地星期归类：周六、周日为周末。
        static func of(date: Date, calendar: Calendar) -> DayKind {
            let weekday = calendar.component(.weekday, from: date)
            return (weekday == 1 || weekday == 7) ? .weekend : .weekday
        }
    }

    // MARK: - 完整度工作日周末（逐边类·天占比）

    public struct CompletenessDayKind: Equatable {
        public let dayKind: DayKind
        /// 窗口内该边天数（工作日与周末天数不同，分母分开算）。
        public let daysInWindow: Int
        /// 该边各类有记录天数之和（类·天，同类同日多点算一天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 该边天数）。
        public let possibleCategoryDays: Int
        /// 该边完整度百分比；无可统计指标或窗口内全无
        /// 记录时为 nil（暂不能判断，不报 0%）。
        public let completenessPercent: Int?
        public let line: String
    }

    public struct CompletenessDayKindCalendar: Equatable {
        /// 固定顺序：工作日、周末。
        public let dayKinds: [CompletenessDayKind]
        /// 窗口内计入的记录点数（含零点锚定的日汇总点）。
        public let windowPoints: Int
        /// 窗口外的记录点数（早于窗口、今天与未来，已排除）。
        public let outsideWindowPoints: Int
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        public let summaryLine: String
    }

    /// 近 90 个完整日分工作日/周末算完整度（类·天占比，
    /// 两边分母按各自天数分开算，不直接比类·天多少）。
    public static func completenessDayKindCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CompletenessDayKindCalendar {
        let scan = scanPoints(categories: categories, now: now,
                              calendar: calendar)
        let totalCategoryDays = DayKind.allCases.reduce(0) {
            $0 + (scan.categoryDays[$1] ?? 0)
        }
        let dayKinds = DayKind.allCases.map { kind -> CompletenessDayKind in
            let days = scan.categoryDays[kind] ?? 0
            let possible = scan.usableCount * (scan.daysInWindow[kind] ?? 0)
            let percentValue = (scan.usableCount > 0
                                && totalCategoryDays > 0)
                ? percent(days, possible) : nil
            let line: String
            if scan.usableCount == 0 {
                line = "\(kind.label)：本轮没有可统计的指标，"
                    + "暂不能判断完整度（不等于没有记录）"
            } else if totalCategoryDays == 0 {
                line = "\(kind.label)：近 \(windowDays) 个完整日里"
                    + "暂无记录，暂不能判断完整度"
                    + "（不等于没有记录）"
            } else if days == 0 {
                line = "\(kind.label)：近 \(windowDays) 个完整日里"
                    + "没有记录，完整度 0%"
                    + "（缺失不等于正常）"
            } else {
                line = "\(kind.label)：完整度 \(percentValue ?? 0)%"
                    + "（记录 \(days)/\(possible) 类·天，"
                    + "窗口内 \(scan.daysInWindow[kind] ?? 0) 天）"
            }
            return CompletenessDayKind(
                dayKind: kind,
                daysInWindow: scan.daysInWindow[kind] ?? 0,
                categoryDays: days,
                possibleCategoryDays: possible,
                completenessPercent: percentValue, line: line)
        }
        let summary: String
        if scan.usableCount == 0 {
            summary = "完整度工作日周末：本轮指标读取失败，"
                + "暂不能判断工作日与周末记录齐不齐"
                + "（不等于没有记录）。"
        } else if totalCategoryDays == 0 {
            summary = "完整度工作日周末：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断工作日与周末完整度；"
                + "这不等于没有记录。完整度只说明记录齐不齐，"
                + "不是健康分数。"
        } else {
            let weekday = dayKinds[0].completenessPercent ?? 0
            let weekend = dayKinds[1].completenessPercent ?? 0
            var text = "完整度工作日周末：近 \(windowDays) 个完整日里"
                + "工作日完整度 \(weekday)%、周末 \(weekend)%"
            if weekday == weekend {
                text += "，两边相同"
            } else {
                let higher = weekday > weekend ? "工作日" : "周末"
                text += "，\(higher)高 \(abs(weekday - weekend)) 个百分点"
            }
            summary = text + "。两边天数不同、已按各自天数算占比；"
                + "差只提示记录习惯与佩戴差异，不代表身体状态；"
                + "完整度只说明记录齐不齐，不是健康分数。"
        }
        return CompletenessDayKindCalendar(
            dayKinds: dayKinds,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            readFailedCategoryNames: scan.failedNames,
            summaryLine: summary)
    }

    // MARK: - 覆盖工作日周末（逐边覆盖到几类）

    public struct CoverageDayKind: Equatable {
        public let dayKind: DayKind
        /// 窗口内该边天数。
        public let daysInWindow: Int
        /// 该边至少有一天记录的指标类数。
        public let coveredCategories: Int
        /// 可统计指标类数（读取失败不进分母）。
        public let usableCategories: Int
        /// 覆盖类数占可统计类数百分比；无可统计指标或
        /// 窗口内全无记录时为 nil。
        public let coveragePercent: Int?
        /// 该边一天记录都没有的指标名。
        public let uncoveredNames: [String]
        public let line: String
    }

    public struct CoverageDayKindCalendar: Equatable {
        /// 固定顺序：工作日、周末。
        public let dayKinds: [CoverageDayKind]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let readFailedCategoryNames: [String]
        public let summaryLine: String
    }

    /// 近 90 个完整日分工作日/周末看覆盖到几类：该边
    /// 至少有一天记录算覆盖到。窗口内全无记录时明说
    /// 暂不能判断，不报覆盖 0 类。
    public static func coverageDayKindCalendar(
        categories: [CategoryInput], now: Date,
        calendar: Calendar = .current) -> CoverageDayKindCalendar {
        let scan = scanPoints(categories: categories, now: now,
                              calendar: calendar)
        let hasRecords = scan.windowPoints > 0
        let dayKinds = DayKind.allCases.map { kind -> CoverageDayKind in
            let coveredNames = scan.coveredNames[kind] ?? []
            let uncovered = scan.usableNames.filter {
                !coveredNames.contains($0)
            }
            let percentValue = (scan.usableCount > 0 && hasRecords)
                ? percent(coveredNames.count, scan.usableCount) : nil
            let line: String
            if scan.usableCount == 0 {
                line = "\(kind.label)：本轮没有可统计的指标，"
                    + "暂不能判断覆盖（不等于没有记录）"
            } else if !hasRecords {
                line = "\(kind.label)：近 \(windowDays) 个完整日里"
                    + "暂无记录，暂不能判断覆盖到几类"
                    + "（不等于没有记录）"
            } else if coveredNames.isEmpty {
                line = "\(kind.label)：\(scan.usableCount) 类指标"
                    + "都没有记录，覆盖 0 类"
                    + "（缺失不等于正常）"
            } else {
                var text = "\(kind.label)：覆盖 \(coveredNames.count)/"
                    + "\(scan.usableCount) 类（\(percentValue ?? 0)%）"
                if !uncovered.isEmpty {
                    text += "；\(uncovered.joined(separator: "、"))"
                        + "该边暂无记录（缺失不等于正常）"
                }
                line = text
            }
            return CoverageDayKind(
                dayKind: kind,
                daysInWindow: scan.daysInWindow[kind] ?? 0,
                coveredCategories: coveredNames.count,
                usableCategories: scan.usableCount,
                coveragePercent: percentValue,
                uncoveredNames: uncovered, line: line)
        }
        let summary: String
        if scan.usableCount == 0 {
            summary = "覆盖工作日周末：本轮指标读取失败，"
                + "暂不能判断工作日与周末覆盖到几类"
                + "（不等于没有记录）。"
        } else if !hasRecords {
            summary = "覆盖工作日周末：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断工作日与周末覆盖到几类；"
                + "这不等于没有记录。覆盖只说明记录到几类，"
                + "不是健康分数。"
        } else {
            let weekday = dayKinds[0].coveredCategories
            let weekend = dayKinds[1].coveredCategories
            var text = "覆盖工作日周末：工作日覆盖 \(weekday)/"
                + "\(scan.usableCount) 类、周末覆盖 \(weekend)/"
                + "\(scan.usableCount) 类"
            if weekday == weekend {
                text += "，两边相同"
            }
            summary = text + "。某边没覆盖到只说明那段时间没记录到，"
                + "不等于身体异常；覆盖只说明记录到几类，"
                + "不是健康分数。"
        }
        return CoverageDayKindCalendar(
            dayKinds: dayKinds,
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
        /// 窗口内工作日/周末各自天数。
        let daysInWindow: [DayKind: Int]
        /// 逐边类·天（同类同日只算一天）。
        let categoryDays: [DayKind: Int]
        /// 逐边有记录的指标名（按输入顺序）。
        let coveredNames: [DayKind: [String]]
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
        var daysInWindow: [DayKind: Int] = [:]
        for offset in 0..<windowDays {
            guard let day = calendar.date(byAdding: .day,
                                          value: offset,
                                          to: windowStart) else { continue }
            daysInWindow[DayKind.of(date: day, calendar: calendar),
                         default: 0] += 1
        }
        let usable = categories.filter { !$0.readFailed }
        var windowPoints = 0
        var outside = 0
        var categoryDays: [DayKind: Int] = [:]
        var coveredNames: [DayKind: [String]] = [:]
        for category in usable {
            var seen: Set<String> = []
            var kindsSeen: Set<DayKind> = []
            for point in category.points where point.value.isFinite {
                let day = calendar.startOfDay(for: point.recordedAt)
                guard day >= windowStart && day < today else {
                    outside += 1
                    continue
                }
                windowPoints += 1
                let kind = DayKind.of(date: day, calendar: calendar)
                kindsSeen.insert(kind)
                let key = "\(kind.rawValue)|\(day.timeIntervalSince1970)"
                if seen.insert(key).inserted {
                    categoryDays[kind, default: 0] += 1
                }
            }
            for kind in DayKind.allCases where kindsSeen.contains(kind) {
                coveredNames[kind, default: []].append(category.name)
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

    private static func percent(_ numerator: Int,
                                _ denominator: Int) -> Int? {
        denominator > 0
            ? Int((Double(numerator) / Double(denominator) * 100).rounded())
            : nil
    }
}
