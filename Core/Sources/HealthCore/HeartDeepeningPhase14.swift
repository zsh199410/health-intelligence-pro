import Foundation

// Build 142 线A：心脏十四期（心率月份、血氧月份）。
// 窗口为近 365 个完整日，今天不进窗口，未来与窗口外单列；
// 按一月至十二月逐月分十二组，不同年份的同月合并计算，
// 文案明示。各月天数不同，分母逐月分开，不直接比记录
// 条数多少，看各自中位数与有记录天数；零点日汇总锚点
// 归日明确，按归日所在月份正常计入，不排除、也不需要
// 带真实时刻，真实页面可直接给出分布。
//
// 口径不变：月份之间差多与作息、活动量和佩戴有关，
// 不证明身体变化、不代表心脏好坏、不判断哪个月更好；
// 记录少的月份中位数易被单次测量左右；某月没记录
// 不代表那个月正常，无记录不填零、不套外部阈值；
// 血氧最低值只是该月记录里的最低一条。

private func heartPhase14Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 一月至十二月固定序；显式按 month 组件判定，
/// 不同年份的同月归同一组。
public enum HeartMonth: String, CaseIterable, Equatable, Hashable,
    Sendable {
    case january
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

    static func of(date: Date, calendar: Calendar) -> HeartMonth {
        // month: 1=一月 … 12=十二月，映射到一月起始序。
        let month = calendar.component(.month, from: date)
        let index = min(max(month - 1, 0), 11)
        return HeartMonth.allCases[index]
    }
}

/// 近 365 个完整日记录点按月份归组的结果；
/// 零点日汇总点按归日计入，窗口外（含今天与未来）单列。
private struct HeartPhase14Scan {
    /// 逐月记录点的值（一月至十二月固定序）。
    let values: [[Double]]
    /// 逐月有记录天数（同日多点算一天）。
    let recordedDays: [Int]
    /// 窗口内逐月日历天数（各月天数不同）。
    let daysInWindow: [Int]
    let windowPoints: Int
    let outsideWindowPoints: Int
}

private func heartPhase14Scan(_ points: [TrendPoint], now: Date,
                              calendar: Calendar) -> HeartPhase14Scan {
    let today = calendar.startOfDay(for: now)
    let windowStart = calendar.date(byAdding: .day, value: -365,
                                    to: today) ?? today
    var daysInWindow = [Int](repeating: 0, count: 12)
    for offset in 0..<365 {
        guard let day = calendar.date(byAdding: .day, value: offset,
                                      to: windowStart) else { continue }
        let month = HeartMonth.of(date: day, calendar: calendar)
        daysInWindow[HeartMonth.allCases.firstIndex(of: month) ?? 0] += 1
    }
    var values: [[Double]] = Array(repeating: [], count: 12)
    var days: [Set<Date>] = Array(repeating: [], count: 12)
    var windowPoints = 0
    var outside = 0
    for point in points where point.value.isFinite && point.value > 0 {
        let day = calendar.startOfDay(for: point.recordedAt)
        guard day >= windowStart && day < today else {
            outside += 1
            continue
        }
        windowPoints += 1
        let month = HeartMonth.of(date: day, calendar: calendar)
        let index = HeartMonth.allCases.firstIndex(of: month) ?? 0
        values[index].append(point.value)
        days[index].insert(day)
    }
    return HeartPhase14Scan(values: values,
                            recordedDays: days.map(\.count),
                            daysInWindow: daysInWindow,
                            windowPoints: windowPoints,
                            outsideWindowPoints: outside)
}

// MARK: - 心率月份

/// 近 365 个完整日心率记录逐月中位数；
/// 日汇总零点锚点按归日计入。
public struct HeartRateMonthCalendar: Sendable {
    public struct Month: Equatable, Sendable, Identifiable {
        public let month: HeartMonth
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: String { month.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(month.label)：暂无记录，"
                    + "暂不能判断该月心率"
                    + "（没记录不代表那个月心率正常）"
            }
            return String(
                format: "%@：有记录 %d/%d 天 · %d 条 · 中位数 %.0f 次/分",
                month.label, recordedDays, daysInWindow,
                pointCount, medianValue)
        }
    }

    public let months: [Month]
    public let windowPoints: Int
    public let outsideWindowPoints: Int

    public var summaryLine: String {
        var text: String
        if windowPoints > 0 {
            text = "近 365 个完整日的心率记录按一月至十二月分开，"
                + "不同年份的同月合并，日汇总点按归日计入。"
            text += heartPhase14ComparisonText(
                months: months, median: { $0.medianValue },
                unit: "次/分", decimals: 0)
            text += heartPhase14MissingText(months)
        } else {
            text = "近 365 个完整日暂无心率记录，"
                + "暂不能判断月份分布；"
                + "没有记录不代表心率正常，只是没测或没同步。"
        }
        text += "各月天数不同，分母逐月分开，不直接比条数多少；"
            + "记录少的月份中位数易被单次测量左右，"
            + "差多与作息、活动量和佩戴有关，不证明身体变化、"
            + "不代表心脏好坏，也不判断哪个月更好。"
        text += heartPhase14NotesText(
            outsideWindowPoints: outsideWindowPoints)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateMonthCalendar {
        let scan = heartPhase14Scan(points, now: now, calendar: calendar)
        let months = HeartMonth.allCases.enumerated().map { index, month in
            Month(month: month,
                  daysInWindow: scan.daysInWindow[index],
                  recordedDays: scan.recordedDays[index],
                  pointCount: scan.values[index].count,
                  medianValue: heartPhase14Median(scan.values[index]))
        }
        return HeartRateMonthCalendar(
            months: months,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints)
    }
}

// MARK: - 血氧月份

/// 近 365 个完整日血氧记录逐月中位数与最低值；
/// 日汇总零点锚点按归日计入。
public struct OxygenMonthCalendar: Sendable {
    public struct Month: Equatable, Sendable, Identifiable {
        public let month: HeartMonth
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public let minValue: Double?
        public var id: String { month.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(month.label)：暂无记录，"
                    + "暂不能判断该月血氧"
                    + "（没记录不代表那个月血氧正常）"
            }
            var text = String(
                format: "%@：有记录 %d/%d 天 · %d 条 · 中位数 %.1f%%",
                month.label, recordedDays, daysInWindow,
                pointCount, medianValue)
            if let minValue {
                text += String(format: " · 最低 %.1f%%", minValue)
            }
            return text
        }
    }

    public let months: [Month]
    public let windowPoints: Int
    public let outsideWindowPoints: Int

    public var summaryLine: String {
        var text: String
        if windowPoints > 0 {
            text = "近 365 个完整日的血氧记录按一月至十二月分开，"
                + "不同年份的同月合并，日汇总点按归日计入。"
            text += heartPhase14ComparisonText(
                months: months, median: { $0.medianValue },
                unit: "%", decimals: 1)
            text += heartPhase14MissingText(months)
        } else {
            text = "近 365 个完整日暂无血氧记录，"
                + "暂不能判断月份分布；"
                + "没有记录不代表血氧正常，只是没测或没同步。"
        }
        text += "最低值只是该月记录里的最低一条；"
            + "各月天数不同，分母逐月分开，不直接比条数多少，"
            + "记录少的月份中位数易被单次测量左右，"
            + "差不证明身体变化，只和自己的历史比，"
            + "不套外部阈值判断。"
        text += heartPhase14NotesText(
            outsideWindowPoints: outsideWindowPoints)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenMonthCalendar {
        let scan = heartPhase14Scan(points, now: now, calendar: calendar)
        let months = HeartMonth.allCases.enumerated().map { index, month in
            Month(month: month,
                  daysInWindow: scan.daysInWindow[index],
                  recordedDays: scan.recordedDays[index],
                  pointCount: scan.values[index].count,
                  medianValue: heartPhase14Median(scan.values[index]),
                  minValue: scan.values[index].min())
        }
        return OxygenMonthCalendar(
            months: months,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints)
    }
}

// MARK: - 汇总文案辅助（两卡共用）

private protocol HeartPhase14MonthLine {
    var month: HeartMonth { get }
    var recordedDays: Int { get }
}

extension HeartRateMonthCalendar.Month: HeartPhase14MonthLine {}
extension OxygenMonthCalendar.Month: HeartPhase14MonthLine {}

/// 最高与最低中位数相差只描述不判哪个月更好；
/// 并列按一月至十二月顺序列全，相差用未四舍五入中位数。
private func heartPhase14ComparisonText<T: HeartPhase14MonthLine>(
    months: [T], median: (T) -> Double?, unit: String,
    decimals: Int) -> String {
    let present = months.compactMap { month -> (T, Double)? in
        guard let value = median(month) else { return nil }
        return (month, value)
    }
    guard present.count >= 2,
          let highest = present.map(\.1).max(),
          let lowest = present.map(\.1).min() else {
        return "只有一个月份有记录，暂不能比较各月份中位数。"
    }
    let format = "%.\(decimals)f"
    let gap = unit == "%" ? "" : " "
    let difference = highest - lowest
    if String(format: format, difference)
        == String(format: format, 0.0) {
        return "各月份中位数相同（"
            + String(format: format, highest) + "\(gap)\(unit)）。"
    }
    let highestLabels = present.filter { $0.1 == highest }
        .map { $0.0.month.label }.joined(separator: "、")
    let lowestLabels = present.filter { $0.1 == lowest }
        .map { $0.0.month.label }.joined(separator: "、")
    return "最高\(highestLabels) "
        + String(format: format, highest) + "\(gap)\(unit)、"
        + "最低\(lowestLabels) "
        + String(format: format, lowest) + "\(gap)\(unit)，"
        + "相差约 " + String(format: format, difference)
        + "\(gap)\(unit)。"
}

private func heartPhase14MissingText(
    _ months: [some HeartPhase14MonthLine]) -> String {
    let missing = months.filter { $0.recordedDays == 0 }
        .map { $0.month.label }
    guard !missing.isEmpty else { return "" }
    return "\(missing.joined(separator: "、"))暂无记录"
        + "（没记录不代表那个月正常）。"
}

private func heartPhase14NotesText(outsideWindowPoints: Int) -> String {
    guard outsideWindowPoints > 0 else { return "" }
    return "\(outsideWindowPoints) 条记录在近 365 个完整日"
        + "窗口外（含今天与未来），未计入。"
}
