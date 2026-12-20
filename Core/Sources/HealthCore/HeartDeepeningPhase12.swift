import Foundation

// Build 132 线A：心脏十二期（心率工作日周末、血氧工作日周末）。
// 窗口为近 90 个完整日，今天不进窗口，未来与窗口外单列；
// 周一至周五为工作日，周六、周日为周末，只按星期几分，
// 法定节假日与调休不识别，假期落在周一至周五仍算工作日，
// 文案明示。
//
// 与十一期时段的区别：本期只看记录落在哪个日期，当前
// 心率/血氧趋势输入虽是零点锚定的日汇总点，但归日日期
// 明确，按该日是工作日还是周末正常计入，不排除、也不
// 需要带真实时刻，真实页面可直接给出分布。两边天数不同，
// 不直接比记录条数多少，看各自中位数与有记录天数。
//
// 口径不变：工作日与周末差多与作息、活动量和佩戴有关，
// 不证明身体变化、不代表心脏好坏、不判断哪边更好；
// 某边没记录不代表那几天正常，无记录不填零、不套外部
// 阈值；血氧最低值只是该边记录里的最低一条。

private func heartPhase12Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 工作日/周末划分与全景、压力十二期一致；显式判定
/// 周六、周日，不依赖 locale 的周末定义。
public enum HeartDayKind: String, CaseIterable, Equatable, Hashable,
    Sendable {
    case weekday
    case weekend

    public var label: String {
        switch self {
        case .weekday: return "工作日（周一至周五）"
        case .weekend: return "周末（周六、周日）"
        }
    }

    public var shortLabel: String {
        switch self {
        case .weekday: return "工作日"
        case .weekend: return "周末"
        }
    }

    static func of(date: Date, calendar: Calendar) -> HeartDayKind {
        let weekday = calendar.component(.weekday, from: date)
        return (weekday == 1 || weekday == 7) ? .weekend : .weekday
    }
}

/// 近 90 个完整日记录点按工作日/周末归组的结果；
/// 零点日汇总点按归日计入，窗口外（含今天与未来）单列。
private struct HeartPhase12Scan {
    /// 逐边记录点的值（工作日、周末固定序）。
    let values: [[Double]]
    /// 逐边有记录天数（同日多点算一天）。
    let recordedDays: [Int]
    /// 窗口内逐边日历天数（两边天数不同）。
    let daysInWindow: [Int]
    let windowPoints: Int
    let outsideWindowPoints: Int
}

private func heartPhase12Scan(_ points: [TrendPoint], now: Date,
                              calendar: Calendar) -> HeartPhase12Scan {
    let today = calendar.startOfDay(for: now)
    let windowStart = calendar.date(byAdding: .day, value: -90,
                                    to: today) ?? today
    var daysInWindow = [0, 0]
    for offset in 0..<90 {
        guard let day = calendar.date(byAdding: .day, value: offset,
                                      to: windowStart) else { continue }
        let kind = HeartDayKind.of(date: day, calendar: calendar)
        daysInWindow[HeartDayKind.allCases.firstIndex(of: kind) ?? 0] += 1
    }
    var values: [[Double]] = [[], []]
    var days: [Set<Date>] = [[], []]
    var windowPoints = 0
    var outside = 0
    for point in points where point.value.isFinite && point.value > 0 {
        let day = calendar.startOfDay(for: point.recordedAt)
        guard day >= windowStart && day < today else {
            outside += 1
            continue
        }
        windowPoints += 1
        let kind = HeartDayKind.of(date: day, calendar: calendar)
        let index = HeartDayKind.allCases.firstIndex(of: kind) ?? 0
        values[index].append(point.value)
        days[index].insert(day)
    }
    return HeartPhase12Scan(values: values,
                            recordedDays: days.map(\.count),
                            daysInWindow: daysInWindow,
                            windowPoints: windowPoints,
                            outsideWindowPoints: outside)
}

// MARK: - 心率工作日周末

/// 近 90 个完整日心率记录逐边中位数；
/// 日汇总零点锚点按归日计入。
public struct HeartRateWeekdayWeekendCalendar: Sendable {
    public struct Side: Equatable, Sendable, Identifiable {
        public let kind: HeartDayKind
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: String { kind.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(kind.label)：暂无记录，"
                    + "暂不能判断该边心率"
                    + "（没记录不代表那几天心率正常）"
            }
            return String(
                format: "%@：有记录 %d/%d 天 · %d 条 · 中位数 %.0f 次/分",
                kind.label, recordedDays, daysInWindow,
                pointCount, medianValue)
        }
    }

    public let sides: [Side]
    public let windowPoints: Int
    public let outsideWindowPoints: Int

    public var summaryLine: String {
        var text: String
        if windowPoints > 0 {
            text = "近 90 个完整日的心率记录按工作日与周末分边，"
                + "日汇总点按归日计入；只按星期几分，"
                + "节假日与调休不识别。"
            text += heartPhase12ComparisonText(
                sides: sides, median: { $0.medianValue },
                unit: "次/分", decimals: 0)
            text += heartPhase12MissingText(sides)
        } else {
            text = "近 90 个完整日暂无心率记录，"
                + "暂不能判断工作日与周末分布；"
                + "没有记录不代表心率正常，只是没测或没同步。"
        }
        text += "两边天数不同，不直接比条数多少；差多与作息、"
            + "活动量和佩戴有关，不证明身体变化、"
            + "不代表心脏好坏，也不判断哪边更好。"
        text += heartPhase12NotesText(
            outsideWindowPoints: outsideWindowPoints)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateWeekdayWeekendCalendar {
        let scan = heartPhase12Scan(points, now: now, calendar: calendar)
        let sides = HeartDayKind.allCases.enumerated().map { index, kind in
            Side(kind: kind,
                 daysInWindow: scan.daysInWindow[index],
                 recordedDays: scan.recordedDays[index],
                 pointCount: scan.values[index].count,
                 medianValue: heartPhase12Median(scan.values[index]))
        }
        return HeartRateWeekdayWeekendCalendar(
            sides: sides,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints)
    }
}

// MARK: - 血氧工作日周末

/// 近 90 个完整日血氧记录逐边中位数与最低值；
/// 日汇总零点锚点按归日计入。
public struct OxygenWeekdayWeekendCalendar: Sendable {
    public struct Side: Equatable, Sendable, Identifiable {
        public let kind: HeartDayKind
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public let minValue: Double?
        public var id: String { kind.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(kind.label)：暂无记录，"
                    + "暂不能判断该边血氧"
                    + "（没记录不代表那几天血氧正常）"
            }
            var text = String(
                format: "%@：有记录 %d/%d 天 · %d 条 · 中位数 %.1f%%",
                kind.label, recordedDays, daysInWindow,
                pointCount, medianValue)
            if let minValue {
                text += String(format: " · 最低 %.1f%%", minValue)
            }
            return text
        }
    }

    public let sides: [Side]
    public let windowPoints: Int
    public let outsideWindowPoints: Int

    public var summaryLine: String {
        var text: String
        if windowPoints > 0 {
            text = "近 90 个完整日的血氧记录按工作日与周末分边，"
                + "日汇总点按归日计入；只按星期几分，"
                + "节假日与调休不识别。"
            text += heartPhase12ComparisonText(
                sides: sides, median: { $0.medianValue },
                unit: "%", decimals: 1)
            text += heartPhase12MissingText(sides)
        } else {
            text = "近 90 个完整日暂无血氧记录，"
                + "暂不能判断工作日与周末分布；"
                + "没有记录不代表血氧正常，只是没测或没同步。"
        }
        text += "最低值只是该边记录里的最低一条；两边天数不同，"
            + "不直接比条数多少，差不证明身体变化，"
            + "只和自己的历史比，不套外部阈值判断。"
        text += heartPhase12NotesText(
            outsideWindowPoints: outsideWindowPoints)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenWeekdayWeekendCalendar {
        let scan = heartPhase12Scan(points, now: now, calendar: calendar)
        let sides = HeartDayKind.allCases.enumerated().map { index, kind in
            Side(kind: kind,
                 daysInWindow: scan.daysInWindow[index],
                 recordedDays: scan.recordedDays[index],
                 pointCount: scan.values[index].count,
                 medianValue: heartPhase12Median(scan.values[index]),
                 minValue: scan.values[index].min())
        }
        return OxygenWeekdayWeekendCalendar(
            sides: sides,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints)
    }
}

// MARK: - 汇总文案辅助（两卡共用）

private protocol HeartPhase12SideLine {
    var kind: HeartDayKind { get }
    var recordedDays: Int { get }
}

extension HeartRateWeekdayWeekendCalendar.Side: HeartPhase12SideLine {}
extension OxygenWeekdayWeekendCalendar.Side: HeartPhase12SideLine {}

private func heartPhase12ComparisonText<T: HeartPhase12SideLine>(
    sides: [T], median: (T) -> Double?, unit: String,
    decimals: Int) -> String {
    guard sides.count == 2,
          let weekday = median(sides[0]),
          let weekend = median(sides[1]) else {
        return "只有一边有记录，暂不能比较两边中位数。"
    }
    let format = "%.\(decimals)f"
    let gap = unit == "%" ? "" : " "
    let difference = abs(weekday - weekend)
    if String(format: format, difference)
        == String(format: format, 0.0) {
        return "工作日与周末中位数相同（"
            + String(format: format, weekday) + "\(gap)\(unit)）。"
    }
    let higher = weekday > weekend ? "工作日" : "周末"
    return "\(higher)中位数高约 "
        + String(format: format, difference) + "\(gap)\(unit)"
        + "（工作日 " + String(format: format, weekday) + "\(gap)\(unit)、"
        + "周末 " + String(format: format, weekend) + "\(gap)\(unit)）。"
}

private func heartPhase12MissingText(
    _ sides: [some HeartPhase12SideLine]) -> String {
    let missing = sides.filter { $0.recordedDays == 0 }
        .map { $0.kind.label }
    guard !missing.isEmpty else { return "" }
    return "\(missing.joined(separator: "、"))暂无记录"
        + "（没记录不代表那几天正常）。"
}

private func heartPhase12NotesText(outsideWindowPoints: Int) -> String {
    guard outsideWindowPoints > 0 else { return "" }
    return "\(outsideWindowPoints) 条记录在近 90 个完整日"
        + "窗口外（含今天与未来），未计入。"
}
