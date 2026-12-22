import Foundation

/// Build 143 线A：今日页十四期纯逻辑（步数月份 +
/// 能量月份）。窗口为近 365 个完整日，今天不进窗口，
/// 未来与窗口外单列；按一月至十二月逐月分十二组，
/// 不同年份的同月合并计算。
///
/// 与八期月历的区别：八期是近 6 个完整自然月逐月
/// 列、本月至今单列；本期把近 365 个完整日按月份
/// 归组跨年合并，看各月有记录天数与中位数。各月
/// 天数不同，分母逐月分开算，条数不直接比多少；
/// 步数/活动能量趋势输入虽是零点锚定的日汇总点，
/// 但归日日期明确，按归日所在月份正常计入，
/// 不排除、也不需要带真实时刻。
///
/// 口径不变：步数与活动能量均为每日累计量；月份
/// 之间差多与天气、作息、佩戴和是否带手机有关，
/// 不证明身体变化、不代表活动够不够、不判断哪个月
/// 更好；记录少的月份中位数易被单日记录左右；
/// 某月没记录不代表那个月没活动，无记录不填零，
/// 只和自己的历史比。
public enum TodayDeepeningPhase14 {

    /// 一月至十二月固定序。
    public enum Month: Int, CaseIterable, Equatable, Hashable,
        Sendable {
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

        public var label: String {
            switch self {
            case .january: return "一月"
            case .february: return "二月"
            case .march: return "三月"
            case .april: return "四月"
            case .may: return "五月"
            case .june: return "六月"
            case .july: return "七月"
            case .august: return "八月"
            case .september: return "九月"
            case .october: return "十月"
            case .november: return "十一月"
            case .december: return "十二月"
            }
        }
    }

    // MARK: - 步数月份

    public struct StepsMonth: Equatable, Sendable, Identifiable {
        public let month: Month
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: Int { month.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(month.label)：暂无记录，"
                    + "暂不能判断该月步数"
                    + "（没记录不代表那个月没活动）"
            }
            return "\(month.label)：有记录 \(recordedDays)/\(daysInWindow) 天 · "
                + "\(pointCount) 条 · 中位数 "
                + "\(formatNumber(medianValue)) 步"
        }
    }

    public struct StepsMonthCalendar: Equatable, Sendable {
        /// 一月至十二月固定序。
        public let months: [StepsMonth]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
    }

    /// 近 365 个完整日步数记录逐月中位数；
    /// 日汇总零点锚点按归日所在月份计入。
    public static func stepsMonthCalendar(
        points: [TrendPoint], now: Date, calendar: Calendar)
        -> StepsMonthCalendar {
        let scan = monthScan(points, now: now, calendar: calendar)
        let months = Month.allCases.enumerated().map { index, month in
            StepsMonth(month: month,
                       daysInWindow: scan.daysInWindow[index],
                       recordedDays: scan.recordedDays[index],
                       pointCount: scan.values[index].count,
                       medianValue: median(scan.values[index]))
        }
        var summary: String
        if scan.windowPoints > 0 {
            summary = "步数月份：近 365 个完整日的步数记录按一月至十二月分开，不同年份的同月合并，日汇总点按归日计入。"
            summary += comparisonText(months.map {
                (month: $0.month, medianValue: $0.medianValue)
            }, unit: "步")
            summary += missingText(months.map {
                (month: $0.month, recordedDays: $0.recordedDays)
            })
        } else {
            summary = "步数月份：近 365 个完整日暂无步数记录，暂不能判断月份分布；没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "步数是每日累计量；各月天数不同，分母逐月分开算，不直接比条数多少，记录少的月份中位数易被单日记录左右，差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够，也不判断哪个月更好。"
        summary += notesText(outsideWindowPoints: scan.outsideWindowPoints)
        return StepsMonthCalendar(
            months: months,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary)
    }

    // MARK: - 能量月份

    public struct EnergyMonth: Equatable, Sendable, Identifiable {
        public let month: Month
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: Int { month.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(month.label)：暂无记录，"
                    + "暂不能判断该月活动能量"
                    + "（没记录不代表那个月没活动）"
            }
            return "\(month.label)：有记录 \(recordedDays)/\(daysInWindow) 天 · "
                + "\(pointCount) 条 · 中位数 "
                + "\(formatNumber(medianValue)) 千卡"
        }
    }

    public struct EnergyMonthCalendar: Equatable, Sendable {
        /// 一月至十二月固定序。
        public let months: [EnergyMonth]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
    }

    /// 近 365 个完整日活动能量记录逐月中位数；
    /// 日汇总零点锚点按归日所在月份计入。
    public static func energyMonthCalendar(
        points: [TrendPoint], now: Date, calendar: Calendar)
        -> EnergyMonthCalendar {
        let scan = monthScan(points, now: now, calendar: calendar)
        let months = Month.allCases.enumerated().map { index, month in
            EnergyMonth(month: month,
                        daysInWindow: scan.daysInWindow[index],
                        recordedDays: scan.recordedDays[index],
                        pointCount: scan.values[index].count,
                        medianValue: median(scan.values[index]))
        }
        var summary: String
        if scan.windowPoints > 0 {
            summary = "能量月份：近 365 个完整日的活动能量记录按一月至十二月分开，不同年份的同月合并，日汇总点按归日计入。"
            summary += comparisonText(months.map {
                (month: $0.month, medianValue: $0.medianValue)
            }, unit: "千卡")
            summary += missingText(months.map {
                (month: $0.month, recordedDays: $0.recordedDays)
            })
        } else {
            summary = "能量月份：近 365 个完整日暂无活动能量记录，暂不能判断月份分布；没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "活动能量是每日累计量；各月天数不同，分母逐月分开算，不直接比条数多少，记录少的月份中位数易被单日记录左右，差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够，也不判断哪个月更好。"
        summary += notesText(outsideWindowPoints: scan.outsideWindowPoints)
        return EnergyMonthCalendar(
            months: months,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary)
    }

    // MARK: - 内部

    /// 近 365 个完整日记录点按月份归组的结果；
    /// 零点日汇总点按归日所在月份计入，
    /// 窗口外（含今天与未来）单列。
    private struct MonthScan {
        /// 逐月记录点的值（一月至十二月固定序）。
        let values: [[Double]]
        /// 逐月有记录天数（同日多点算一天）。
        let recordedDays: [Int]
        /// 窗口内逐月日历天数（各月天数不同）。
        let daysInWindow: [Int]
        let windowPoints: Int
        let outsideWindowPoints: Int
    }

    private static func monthScan(_ points: [TrendPoint], now: Date,
                                  calendar: Calendar) -> MonthScan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -365,
                                        to: today) ?? today
        var daysInWindow = [Int](repeating: 0, count: 12)
        for offset in 0..<365 {
            guard let day = calendar.date(byAdding: .day, value: offset,
                                          to: windowStart) else { continue }
            let month = calendar.component(.month, from: day)
            if (1...12).contains(month) {
                daysInWindow[month - 1] += 1
            }
        }
        var values: [[Double]] = Array(repeating: [], count: 12)
        var days: [Set<Date>] = Array(repeating: [], count: 12)
        var windowPoints = 0
        var outside = 0
        for point in points where point.value.isFinite && point.value >= 0 {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day >= windowStart && day < today else {
                outside += 1
                continue
            }
            windowPoints += 1
            let month = calendar.component(.month, from: day)
            guard (1...12).contains(month) else { continue }
            values[month - 1].append(point.value)
            days[month - 1].insert(day)
        }
        return MonthScan(values: values,
                         recordedDays: days.map(\.count),
                         daysInWindow: daysInWindow,
                         windowPoints: windowPoints,
                         outsideWindowPoints: outside)
    }

    /// 最高与最低中位数相差只描述不判哪个月更好；
    /// 并列按一月至十二月顺序列全，相差用未四舍五入中位数。
    private static func comparisonText(
        _ months: [(month: Month, medianValue: Double?)],
        unit: String) -> String {
        let present = months.compactMap {
            entry -> (month: Month, medianValue: Double)? in
            guard let value = entry.medianValue else { return nil }
            return (entry.month, value)
        }
        guard present.count >= 2,
              let highest = present.map(\.medianValue).max(),
              let lowest = present.map(\.medianValue).min() else {
            return "只有一个月份有记录，暂不能比较各月中位数。"
        }
        let difference = highest - lowest
        if formatNumber(difference) == "0" {
            return "各月中位数相同（\(formatNumber(highest)) \(unit)）。"
        }
        let highestLabels = present.filter { $0.medianValue == highest }
            .map { $0.month.label }.joined(separator: "、")
        let lowestLabels = present.filter { $0.medianValue == lowest }
            .map { $0.month.label }.joined(separator: "、")
        return "最高\(highestLabels) \(formatNumber(highest)) \(unit)、"
            + "最低\(lowestLabels) \(formatNumber(lowest)) \(unit)，"
            + "相差约 \(formatNumber(difference)) \(unit)。"
    }

    private static func missingText(
        _ months: [(month: Month, recordedDays: Int)]) -> String {
        let missing = months.filter { $0.recordedDays == 0 }
            .map { $0.month.label }
        guard !missing.isEmpty else { return "" }
        return "\(missing.joined(separator: "、"))暂无记录"
            + "（没记录不代表那个月没活动）。"
    }

    private static func notesText(outsideWindowPoints: Int) -> String {
        guard outsideWindowPoints > 0 else { return "" }
        return "\(outsideWindowPoints) 条记录在近 365 个完整日"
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
