import Foundation

/// Build 138 线A：今日页十三期纯逻辑（步数星期几 +
/// 能量星期几）。窗口为近 90 个完整日，今天不进窗口，
/// 未来与窗口外单列；按周一至周日逐天分七组，只按
/// 星期几分，法定节假日与调休不识别，假期仍按所在
/// 星期几算，文案明示。
///
/// 与十二期工作日周末的区别：七天逐天列，各星期在
/// 窗口内天数不同，不直接比记录条数多少，看各自
/// 中位数与有记录天数；步数/活动能量趋势输入虽是
/// 零点锚定的日汇总点，但归日日期明确，按该日
/// 星期几正常计入，不排除、也不需要带真实时刻，
/// 真实页面可直接给出分布。
///
/// 口径不变：步数与活动能量均为每日累计量；星期几
/// 之间差多与天气、作息、佩戴和是否带手机有关，
/// 不证明身体变化、不代表活动够不够、不判断哪天
/// 更好；记录少的星期几中位数易被单日记录左右；
/// 某天没记录不代表那几天没活动，无记录不填零，
/// 只和自己的历史比。
public enum TodayDeepeningPhase13 {

    /// 周一至周日固定序；显式按 weekday 组件判定，
    /// 不依赖 locale 的一周起始定义。
    public enum Weekday: String, CaseIterable, Equatable, Hashable,
        Sendable {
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

        static func of(date: Date, calendar: Calendar) -> Weekday {
            // weekday: 1=周日 … 7=周六，映射到周一起始序。
            let weekday = calendar.component(.weekday, from: date)
            let index = (weekday + 5) % 7
            return Weekday.allCases[index]
        }
    }

    // MARK: - 步数星期几

    public struct StepsDay: Equatable, Sendable, Identifiable {
        public let weekday: Weekday
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: String { weekday.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(weekday.label)：暂无记录，"
                    + "暂不能判断该星期步数"
                    + "（没记录不代表那几天没活动）"
            }
            return "\(weekday.label)：有记录 \(recordedDays)/\(daysInWindow) 天 · "
                + "\(pointCount) 条 · 中位数 "
                + "\(formatNumber(medianValue)) 步"
        }
    }

    public struct StepsWeekdayCalendar: Equatable, Sendable {
        /// 周一至周日固定序。
        public let days: [StepsDay]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
    }

    /// 近 90 个完整日步数记录逐星期中位数；
    /// 日汇总零点锚点按归日计入。
    public static func stepsWeekdayCalendar(
        points: [TrendPoint], now: Date, calendar: Calendar)
        -> StepsWeekdayCalendar {
        let scan = weekdayScan(points, now: now, calendar: calendar)
        let days = Weekday.allCases.enumerated().map { index, weekday in
            StepsDay(weekday: weekday,
                     daysInWindow: scan.daysInWindow[index],
                     recordedDays: scan.recordedDays[index],
                     pointCount: scan.values[index].count,
                     medianValue: median(scan.values[index]))
        }
        var summary: String
        if scan.windowPoints > 0 {
            summary = "步数星期几：近 90 个完整日的步数记录按周一至周日分开，日汇总点按归日计入；只按星期几分，节假日与调休不识别。"
            summary += comparisonText(days.map {
                (weekday: $0.weekday, medianValue: $0.medianValue)
            }, unit: "步")
            summary += missingText(days.map {
                (weekday: $0.weekday, recordedDays: $0.recordedDays)
            })
        } else {
            summary = "步数星期几：近 90 个完整日暂无步数记录，暂不能判断星期几分布；没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "步数是每日累计量；各星期天数不同，不直接比条数多少，记录少的星期几中位数易被单日记录左右，差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够，也不判断哪天更好。"
        summary += notesText(outsideWindowPoints: scan.outsideWindowPoints)
        return StepsWeekdayCalendar(
            days: days,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary)
    }

    // MARK: - 能量星期几

    public struct EnergyDay: Equatable, Sendable, Identifiable {
        public let weekday: Weekday
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: String { weekday.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(weekday.label)：暂无记录，"
                    + "暂不能判断该星期活动能量"
                    + "（没记录不代表那几天没活动）"
            }
            return "\(weekday.label)：有记录 \(recordedDays)/\(daysInWindow) 天 · "
                + "\(pointCount) 条 · 中位数 "
                + "\(formatNumber(medianValue)) 千卡"
        }
    }

    public struct EnergyWeekdayCalendar: Equatable, Sendable {
        /// 周一至周日固定序。
        public let days: [EnergyDay]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
    }

    /// 近 90 个完整日活动能量记录逐星期中位数；
    /// 日汇总零点锚点按归日计入。
    public static func energyWeekdayCalendar(
        points: [TrendPoint], now: Date, calendar: Calendar)
        -> EnergyWeekdayCalendar {
        let scan = weekdayScan(points, now: now, calendar: calendar)
        let days = Weekday.allCases.enumerated().map { index, weekday in
            EnergyDay(weekday: weekday,
                      daysInWindow: scan.daysInWindow[index],
                      recordedDays: scan.recordedDays[index],
                      pointCount: scan.values[index].count,
                      medianValue: median(scan.values[index]))
        }
        var summary: String
        if scan.windowPoints > 0 {
            summary = "能量星期几：近 90 个完整日的活动能量记录按周一至周日分开，日汇总点按归日计入；只按星期几分，节假日与调休不识别。"
            summary += comparisonText(days.map {
                (weekday: $0.weekday, medianValue: $0.medianValue)
            }, unit: "千卡")
            summary += missingText(days.map {
                (weekday: $0.weekday, recordedDays: $0.recordedDays)
            })
        } else {
            summary = "能量星期几：近 90 个完整日暂无活动能量记录，暂不能判断星期几分布；没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "活动能量是每日累计量；各星期天数不同，不直接比条数多少，记录少的星期几中位数易被单日记录左右，差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够，也不判断哪天更好。"
        summary += notesText(outsideWindowPoints: scan.outsideWindowPoints)
        return EnergyWeekdayCalendar(
            days: days,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary)
    }

    // MARK: - 内部

    /// 近 90 个完整日记录点按星期几归组的结果；
    /// 零点日汇总点按归日计入，窗口外（含今天与未来）单列。
    private struct WeekdayScan {
        /// 逐星期记录点的值（周一至周日固定序）。
        let values: [[Double]]
        /// 逐星期有记录天数（同日多点算一天）。
        let recordedDays: [Int]
        /// 窗口内逐星期日历天数（各星期天数不同）。
        let daysInWindow: [Int]
        let windowPoints: Int
        let outsideWindowPoints: Int
    }

    private static func weekdayScan(_ points: [TrendPoint], now: Date,
                                    calendar: Calendar) -> WeekdayScan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -90,
                                        to: today) ?? today
        var daysInWindow = [Int](repeating: 0, count: 7)
        for offset in 0..<90 {
            guard let day = calendar.date(byAdding: .day, value: offset,
                                          to: windowStart) else { continue }
            let weekday = Weekday.of(date: day, calendar: calendar)
            daysInWindow[Weekday.allCases.firstIndex(of: weekday) ?? 0] += 1
        }
        var values: [[Double]] = [[], [], [], [], [], [], []]
        var days: [Set<Date>] = [[], [], [], [], [], [], []]
        var windowPoints = 0
        var outside = 0
        for point in points where point.value.isFinite && point.value >= 0 {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day >= windowStart && day < today else {
                outside += 1
                continue
            }
            windowPoints += 1
            let weekday = Weekday.of(date: day, calendar: calendar)
            let index = Weekday.allCases.firstIndex(of: weekday) ?? 0
            values[index].append(point.value)
            days[index].insert(day)
        }
        return WeekdayScan(values: values,
                           recordedDays: days.map(\.count),
                           daysInWindow: daysInWindow,
                           windowPoints: windowPoints,
                           outsideWindowPoints: outside)
    }

    /// 最高与最低中位数相差只描述不判哪天更好；
    /// 并列按周一至周日顺序列全，相差用未四舍五入中位数。
    private static func comparisonText(
        _ days: [(weekday: Weekday, medianValue: Double?)],
        unit: String) -> String {
        let present = days.compactMap {
            day -> (weekday: Weekday, medianValue: Double)? in
            guard let value = day.medianValue else { return nil }
            return (day.weekday, value)
        }
        guard present.count >= 2,
              let highest = present.map(\.medianValue).max(),
              let lowest = present.map(\.medianValue).min() else {
            return "只有一个星期有记录，暂不能比较各星期中位数。"
        }
        let difference = highest - lowest
        if formatNumber(difference) == "0" {
            return "各星期中位数相同（\(formatNumber(highest)) \(unit)）。"
        }
        let highestLabels = present.filter { $0.medianValue == highest }
            .map { $0.weekday.label }.joined(separator: "、")
        let lowestLabels = present.filter { $0.medianValue == lowest }
            .map { $0.weekday.label }.joined(separator: "、")
        return "最高\(highestLabels) \(formatNumber(highest)) \(unit)、"
            + "最低\(lowestLabels) \(formatNumber(lowest)) \(unit)，"
            + "相差约 \(formatNumber(difference)) \(unit)。"
    }

    private static func missingText(
        _ days: [(weekday: Weekday, recordedDays: Int)]) -> String {
        let missing = days.filter { $0.recordedDays == 0 }
            .map { $0.weekday.label }
        guard !missing.isEmpty else { return "" }
        return "\(missing.joined(separator: "、"))暂无记录"
            + "（没记录不代表那几天没活动）。"
    }

    private static func notesText(outsideWindowPoints: Int) -> String {
        guard outsideWindowPoints > 0 else { return "" }
        return "\(outsideWindowPoints) 条记录在近 90 个完整日"
            + "窗口外（含今天与未来），未计入。"
    }

    private static func median(_ values: [Double]) -> Double? {
        let sorted = values.filter { $0.isFinite }.sorted()
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    static func formatNumber(_ value: Double) -> String {
        if value == value.rounded() && abs(value) < 1_000_000 {
            return String(Int(value))
        }
        return String(format: "%.0f", value)
    }
}
