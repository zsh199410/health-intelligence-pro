import Foundation

// Build 127 线A：心脏十一期（心率时段、血氧时段）。
// 时段口径与全景/压力十一期一致：晨 6–12 时、午 12–18 时、
// 晚 18–24 时、夜 0–6 时，窗口为近 90 个完整日，今天不进
// 窗口，未来与窗口外单列。
//
// 重要口径（日汇总锚点诚实口径）：当前心率/血氧趋势输入是
// 每日汇总点，时间戳锚定在当日零点（趋势统计的 startDate），
// 并不代表实际测量时刻。这类零点锚点一律单列为「日汇总点
// （无时段信息）」并排除在时段分布之外，绝不算作夜间记录；
// 只有带真实时刻的记录点才进时段统计。因此当前页面多半会
// 如实显示暂无可分时段的记录点、暂不能判断时段分布，这
// 不等于没有记录、更不等于夜间测的。将来若喂入原始采样点，
// 本逻辑可直接给出真实时段分布。时段差多与活动量、作息和
// 佩戴有关，不证明身体变化、不代表心脏好坏；某时段没记录
// 不代表那个时段正常，无记录不填零、不套外部阈值。

private func heartPhase11Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 时段划分与全景十一期一致；零点整的日汇总锚点不在此判定，
/// 由扫描先行单列排除。
public enum HeartDaypart: String, CaseIterable, Equatable, Hashable,
    Sendable {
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

    static func of(hour: Int) -> HeartDaypart {
        switch hour {
        case 6..<12: return .morning
        case 12..<18: return .afternoon
        case 18..<24: return .evening
        default: return .night
        }
    }
}

/// 近 90 个完整日带时刻记录点按时段归组的结果；
/// 零点锚点、窗口外（含今天与未来）分别计数。
private struct HeartPhase11Scan {
    /// 逐时段带时刻记录点的值（晨、午、晚、夜固定序）。
    let values: [[Double]]
    /// 逐时段有记录天数（同日同时段多点算一天）。
    let recordedDays: [Int]
    let timestampedPoints: Int
    let dayAnchoredPoints: Int
    let outsideWindowPoints: Int
}

private func heartPhase11Scan(_ points: [TrendPoint], now: Date,
                              calendar: Calendar) -> HeartPhase11Scan {
    let today = calendar.startOfDay(for: now)
    let windowStart = calendar.date(byAdding: .day, value: -90,
                                    to: today) ?? today
    var values: [[Double]] = [[], [], [], []]
    var days: [Set<Date>] = [[], [], [], []]
    var timestamped = 0
    var anchored = 0
    var outside = 0
    for point in points where point.value.isFinite && point.value > 0 {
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
        let hour = calendar.component(.hour, from: point.recordedAt)
        let index = HeartDaypart.allCases.firstIndex(
            of: HeartDaypart.of(hour: hour)) ?? 3
        values[index].append(point.value)
        days[index].insert(day)
    }
    return HeartPhase11Scan(values: values,
                            recordedDays: days.map(\.count),
                            timestampedPoints: timestamped,
                            dayAnchoredPoints: anchored,
                            outsideWindowPoints: outside)
}

// MARK: - 心率时段

/// 近 90 个完整日带时刻心率记录点逐时段中位数；
/// 日汇总零点锚点单列排除，绝不算夜间。
public struct HeartRateDaypartCalendar: Sendable {
    public struct Daypart: Equatable, Sendable, Identifiable {
        public let part: HeartDaypart
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: String { part.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(part.label)：暂无带时刻的记录点，"
                    + "暂不能判断该时段心率"
                    + "（日汇总点无时段信息，不算夜间记录）"
            }
            return String(
                format: "%@：有记录 %d 天 · %d 条 · 中位数 %.0f 次/分",
                part.label, recordedDays, pointCount, medianValue)
        }
    }

    public let dayparts: [Daypart]
    public let timestampedPoints: Int
    public let dayAnchoredPoints: Int
    public let outsideWindowPoints: Int

    public var summaryLine: String {
        var text: String
        if timestampedPoints > 0 {
            text = "近 90 个完整日带时刻的心率记录按晨、午、晚、夜"
                + "分段，只看记录落在何时、数值中位多少。"
            text += heartPhase11MissingText(dayparts)
        } else {
            text = "近 90 个完整日暂无带时刻的心率记录点，"
                + "暂不能判断时段分布；这不等于没有记录，"
                + "更不等于夜间测的。没有记录不代表心率正常，"
                + "只是没测或没同步。"
        }
        text += "时段差多与活动量、作息和佩戴有关，不证明身体变化、"
            + "不代表心脏好坏，对照看相近时段。"
        text += heartPhase11NotesText(dayAnchoredPoints: dayAnchoredPoints,
                                      outsideWindowPoints: outsideWindowPoints)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateDaypartCalendar {
        let scan = heartPhase11Scan(points, now: now, calendar: calendar)
        let dayparts = HeartDaypart.allCases.enumerated().map { index, part in
            Daypart(part: part,
                    recordedDays: scan.recordedDays[index],
                    pointCount: scan.values[index].count,
                    medianValue: heartPhase11Median(scan.values[index]))
        }
        return HeartRateDaypartCalendar(
            dayparts: dayparts,
            timestampedPoints: scan.timestampedPoints,
            dayAnchoredPoints: scan.dayAnchoredPoints,
            outsideWindowPoints: scan.outsideWindowPoints)
    }
}

// MARK: - 血氧时段

/// 近 90 个完整日带时刻血氧记录点逐时段中位数与最低值；
/// 日汇总零点锚点单列排除，绝不算夜间。
public struct OxygenDaypartCalendar: Sendable {
    public struct Daypart: Equatable, Sendable, Identifiable {
        public let part: HeartDaypart
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public let minValue: Double?
        public var id: String { part.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(part.label)：暂无带时刻的记录点，"
                    + "暂不能判断该时段血氧"
                    + "（日汇总点无时段信息，不算夜间记录）"
            }
            var text = String(
                format: "%@：有记录 %d 天 · %d 条 · 中位数 %.1f%%",
                part.label, recordedDays, pointCount, medianValue)
            if let minValue {
                text += String(format: " · 最低 %.1f%%", minValue)
            }
            return text
        }
    }

    public let dayparts: [Daypart]
    public let timestampedPoints: Int
    public let dayAnchoredPoints: Int
    public let outsideWindowPoints: Int

    public var summaryLine: String {
        var text: String
        if timestampedPoints > 0 {
            text = "近 90 个完整日带时刻的血氧记录按晨、午、晚、夜"
                + "分段，只看记录落在何时、数值中位多少。"
            text += heartPhase11MissingText(dayparts)
        } else {
            text = "近 90 个完整日暂无带时刻的血氧记录点，"
                + "暂不能判断时段分布；这不等于没有记录，"
                + "更不等于夜间测的。没有记录不代表血氧正常，"
                + "只是没测或没同步。"
        }
        text += "最低值只是该时段记录里的最低一条，不是夜间最低值；"
            + "时段差不证明身体变化，只和自己的历史比，"
            + "不套外部阈值判断。"
        text += heartPhase11NotesText(dayAnchoredPoints: dayAnchoredPoints,
                                      outsideWindowPoints: outsideWindowPoints)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenDaypartCalendar {
        let scan = heartPhase11Scan(points, now: now, calendar: calendar)
        let dayparts = HeartDaypart.allCases.enumerated().map { index, part in
            Daypart(part: part,
                    recordedDays: scan.recordedDays[index],
                    pointCount: scan.values[index].count,
                    medianValue: heartPhase11Median(scan.values[index]),
                    minValue: scan.values[index].min())
        }
        return OxygenDaypartCalendar(
            dayparts: dayparts,
            timestampedPoints: scan.timestampedPoints,
            dayAnchoredPoints: scan.dayAnchoredPoints,
            outsideWindowPoints: scan.outsideWindowPoints)
    }
}

// MARK: - 汇总文案辅助（两卡共用）

private protocol HeartPhase11DaypartLine {
    var part: HeartDaypart { get }
    var recordedDays: Int { get }
}

extension HeartRateDaypartCalendar.Daypart: HeartPhase11DaypartLine {}
extension OxygenDaypartCalendar.Daypart: HeartPhase11DaypartLine {}

private func heartPhase11MissingText(
    _ dayparts: [some HeartPhase11DaypartLine]) -> String {
    let missing = dayparts.filter { $0.recordedDays == 0 }
        .map { $0.part.label }
    guard !missing.isEmpty else { return "" }
    return "\(missing.joined(separator: "、"))暂无带时刻的记录"
        + "（没记录不代表那个时段正常）。"
}

private func heartPhase11NotesText(dayAnchoredPoints: Int,
                                   outsideWindowPoints: Int) -> String {
    var text = ""
    if dayAnchoredPoints > 0 {
        text += "另有 \(dayAnchoredPoints) 个日汇总点时间戳锚定在"
            + "当日零点、无时段信息，已排除在时段分布外。"
    }
    if outsideWindowPoints > 0 {
        text += "\(outsideWindowPoints) 条记录在近 90 个完整日"
            + "窗口外（含今天与未来），未计入时段。"
    }
    return text
}
