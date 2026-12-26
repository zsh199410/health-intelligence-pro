import Foundation

// Build 137 线A：心脏十三期（心率星期几、血氧星期几）。
// 窗口为近 90 个完整日，今天不进窗口，未来与窗口外单列；
// 按周一至周日逐天分七组，只按星期几分，法定节假日与
// 调休不识别，假期仍按所在星期几算，文案明示。
//
// 与十二期工作日周末的区别：七天逐天列，各星期在窗口内
// 天数不同，不直接比记录条数多少，看各自中位数与有记录
// 天数；零点日汇总锚点归日明确，按该日星期几正常计入，
// 不排除、也不需要带真实时刻，真实页面可直接给出分布。
//
// 口径不变：星期几之间差多与作息、活动量和佩戴有关，
// 不证明身体变化、不代表心脏好坏、不判断哪天更好；
// 记录少的星期几中位数易被单次测量左右；某天没记录
// 不代表那几天正常，无记录不填零、不套外部阈值；
// 血氧最低值只是该星期记录里的最低一条。

private func heartPhase13Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 周一至周日固定序；显式按 weekday 组件判定，
/// 不依赖 locale 的一周起始定义。
public enum HeartWeekday: String, CaseIterable, Equatable, Hashable,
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

    static func of(date: Date, calendar: Calendar) -> HeartWeekday {
        // weekday: 1=周日 … 7=周六，映射到周一起始序。
        let weekday = calendar.component(.weekday, from: date)
        let index = (weekday + 5) % 7
        return HeartWeekday.allCases[index]
    }
}

/// 近 90 个完整日记录点按星期几归组的结果；
/// 零点日汇总点按归日计入，窗口外（含今天与未来）单列。
private struct HeartPhase13Scan {
    /// 逐星期记录点的值（周一至周日固定序）。
    let values: [[Double]]
    /// 逐星期有记录天数（同日多点算一天）。
    let recordedDays: [Int]
    /// 窗口内逐星期日历天数（各星期天数不同）。
    let daysInWindow: [Int]
    let windowPoints: Int
    let outsideWindowPoints: Int
}

private func heartPhase13Scan(_ points: [TrendPoint], now: Date,
                              calendar: Calendar) -> HeartPhase13Scan {
    let today = calendar.startOfDay(for: now)
    let windowStart = calendar.date(byAdding: .day, value: -90,
                                    to: today) ?? today
    var daysInWindow = [Int](repeating: 0, count: 7)
    for offset in 0..<90 {
        guard let day = calendar.date(byAdding: .day, value: offset,
                                      to: windowStart) else { continue }
        let weekday = HeartWeekday.of(date: day, calendar: calendar)
        daysInWindow[HeartWeekday.allCases.firstIndex(of: weekday) ?? 0] += 1
    }
    var values: [[Double]] = [[], [], [], [], [], [], []]
    var days: [Set<Date>] = [[], [], [], [], [], [], []]
    var windowPoints = 0
    var outside = 0
    for point in points where point.value.isFinite && point.value > 0 {
        let day = calendar.startOfDay(for: point.recordedAt)
        guard day >= windowStart && day < today else {
            outside += 1
            continue
        }
        windowPoints += 1
        let weekday = HeartWeekday.of(date: day, calendar: calendar)
        let index = HeartWeekday.allCases.firstIndex(of: weekday) ?? 0
        values[index].append(point.value)
        days[index].insert(day)
    }
    return HeartPhase13Scan(values: values,
                            recordedDays: days.map(\.count),
                            daysInWindow: daysInWindow,
                            windowPoints: windowPoints,
                            outsideWindowPoints: outside)
}

// MARK: - 心率星期几

/// 近 90 个完整日心率记录逐星期中位数；
/// 日汇总零点锚点按归日计入。
public struct HeartRateWeekdayCalendar: Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        public let weekday: HeartWeekday
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: String { weekday.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(weekday.label)：暂无记录，"
                    + "暂不能判断该星期心率"
                    + "（没记录不代表那几天心率正常）"
            }
            return String(
                format: "%@：有记录 %d/%d 天 · %d 条 · 中位数 %.0f 次/分",
                weekday.label, recordedDays, daysInWindow,
                pointCount, medianValue)
        }
    }

    public let days: [Day]
    public let windowPoints: Int
    public let outsideWindowPoints: Int

    public var summaryLine: String {
        var text: String
        if windowPoints > 0 {
            text = "近 90 个完整日的心率记录按周一至周日分开，"
                + "日汇总点按归日计入；只按星期几分，"
                + "节假日与调休不识别。"
            text += heartPhase13ComparisonText(
                days: days, median: { $0.medianValue },
                unit: "次/分", decimals: 0)
            text += heartPhase13MissingText(days)
        } else {
            text = "近 90 个完整日暂无心率记录，"
                + "暂不能判断星期几分布；"
                + "没有记录不代表心率正常，只是没测或没同步。"
        }
        text += "各星期天数不同，不直接比条数多少；"
            + "记录少的星期几中位数易被单次测量左右，"
            + "差多与作息、活动量和佩戴有关，不证明身体变化、"
            + "不代表心脏好坏，也不判断哪天更好。"
        text += heartPhase13NotesText(
            outsideWindowPoints: outsideWindowPoints)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateWeekdayCalendar {
        let scan = heartPhase13Scan(points, now: now, calendar: calendar)
        let days = HeartWeekday.allCases.enumerated().map { index, weekday in
            Day(weekday: weekday,
                daysInWindow: scan.daysInWindow[index],
                recordedDays: scan.recordedDays[index],
                pointCount: scan.values[index].count,
                medianValue: heartPhase13Median(scan.values[index]))
        }
        return HeartRateWeekdayCalendar(
            days: days,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints)
    }
}

// MARK: - 血氧星期几

/// 近 90 个完整日血氧记录逐星期中位数与最低值；
/// 日汇总零点锚点按归日计入。
public struct OxygenWeekdayCalendar: Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        public let weekday: HeartWeekday
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public let minValue: Double?
        public var id: String { weekday.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(weekday.label)：暂无记录，"
                    + "暂不能判断该星期血氧"
                    + "（没记录不代表那几天血氧正常）"
            }
            var text = String(
                format: "%@：有记录 %d/%d 天 · %d 条 · 中位数 %.1f%%",
                weekday.label, recordedDays, daysInWindow,
                pointCount, medianValue)
            if let minValue {
                text += String(format: " · 最低 %.1f%%", minValue)
            }
            return text
        }
    }

    public let days: [Day]
    public let windowPoints: Int
    public let outsideWindowPoints: Int

    public var summaryLine: String {
        var text: String
        if windowPoints > 0 {
            text = "近 90 个完整日的血氧记录按周一至周日分开，"
                + "日汇总点按归日计入；只按星期几分，"
                + "节假日与调休不识别。"
            text += heartPhase13ComparisonText(
                days: days, median: { $0.medianValue },
                unit: "%", decimals: 1)
            text += heartPhase13MissingText(days)
        } else {
            text = "近 90 个完整日暂无血氧记录，"
                + "暂不能判断星期几分布；"
                + "没有记录不代表血氧正常，只是没测或没同步。"
        }
        text += "最低值只是该星期记录里的最低一条；"
            + "各星期天数不同，不直接比条数多少，"
            + "记录少的星期几中位数易被单次测量左右，"
            + "差不证明身体变化，只和自己的历史比，"
            + "不套外部阈值判断。"
        text += heartPhase13NotesText(
            outsideWindowPoints: outsideWindowPoints)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenWeekdayCalendar {
        let scan = heartPhase13Scan(points, now: now, calendar: calendar)
        let days = HeartWeekday.allCases.enumerated().map { index, weekday in
            Day(weekday: weekday,
                daysInWindow: scan.daysInWindow[index],
                recordedDays: scan.recordedDays[index],
                pointCount: scan.values[index].count,
                medianValue: heartPhase13Median(scan.values[index]),
                minValue: scan.values[index].min())
        }
        return OxygenWeekdayCalendar(
            days: days,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints)
    }
}

// MARK: - 汇总文案辅助（两卡共用）

private protocol HeartPhase13DayLine {
    var weekday: HeartWeekday { get }
    var recordedDays: Int { get }
}

extension HeartRateWeekdayCalendar.Day: HeartPhase13DayLine {}
extension OxygenWeekdayCalendar.Day: HeartPhase13DayLine {}

/// 最高与最低中位数相差只描述不判哪天更好；
/// 并列按周一至周日顺序列全，相差用未四舍五入中位数。
private func heartPhase13ComparisonText<T: HeartPhase13DayLine>(
    days: [T], median: (T) -> Double?, unit: String,
    decimals: Int) -> String {
    let present = days.compactMap { day -> (T, Double)? in
        guard let value = median(day) else { return nil }
        return (day, value)
    }
    guard present.count >= 2,
          let highest = present.map(\.1).max(),
          let lowest = present.map(\.1).min() else {
        return "只有一个星期有记录，暂不能比较各星期中位数。"
    }
    let format = "%.\(decimals)f"
    let gap = unit == "%" ? "" : " "
    let difference = highest - lowest
    if String(format: format, difference)
        == String(format: format, 0.0) {
        return "各星期中位数相同（"
            + String(format: format, highest) + "\(gap)\(unit)）。"
    }
    let highestLabels = present.filter { $0.1 == highest }
        .map { $0.0.weekday.label }.joined(separator: "、")
    let lowestLabels = present.filter { $0.1 == lowest }
        .map { $0.0.weekday.label }.joined(separator: "、")
    return "最高\(highestLabels) "
        + String(format: format, highest) + "\(gap)\(unit)、"
        + "最低\(lowestLabels) "
        + String(format: format, lowest) + "\(gap)\(unit)，"
        + "相差约 " + String(format: format, difference)
        + "\(gap)\(unit)。"
}

private func heartPhase13MissingText(
    _ days: [some HeartPhase13DayLine]) -> String {
    let missing = days.filter { $0.recordedDays == 0 }
        .map { $0.weekday.label }
    guard !missing.isEmpty else { return "" }
    return "\(missing.joined(separator: "、"))暂无记录"
        + "（没记录不代表那几天正常）。"
}

private func heartPhase13NotesText(outsideWindowPoints: Int) -> String {
    guard outsideWindowPoints > 0 else { return "" }
    return "\(outsideWindowPoints) 条记录在近 90 个完整日"
        + "窗口外（含今天与未来），未计入。"
}
