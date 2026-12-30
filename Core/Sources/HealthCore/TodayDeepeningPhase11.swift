import Foundation

/// Build 128 线A：今日页十一期纯逻辑（步数时段 + 能量时段）。
/// 时段口径与全景/压力/心脏十一期一致：晨 6–12 时、
/// 午 12–18 时、晚 18–24 时、夜 0–6 时，窗口为近 90 个
/// 完整日，今天不进窗口，未来与窗口外单列。
///
/// 重要口径（日汇总锚点诚实口径）：当前步数/活动能量趋势
/// 输入是每日汇总点，时间戳锚定在当日零点（趋势统计的
/// startDate），并不代表实际活动时刻。这类零点锚点一律单列
/// 为「日汇总点（无时段信息）」并排除在时段分布之外，绝不
/// 算作夜间活动；只有带真实时刻的记录点才进时段统计。
/// 因此当前页面多半会如实显示暂无可分时段的记录点、暂不能
/// 判断时段分布，这不等于没有活动、更不等于夜间活动的。
/// 将来若喂入原始采样点，本逻辑可直接给出真实时段分布。
/// 步数与活动能量均为每日累计量，带时刻读数的口径未必是
/// 该时段新增量，时段间不直接比多少，只看记录落在何时；
/// 时段差多与天气、作息、佩戴和是否带手机有关，不证明
/// 身体变化、不代表活动够不够；某时段没记录不代表那个
/// 时段没活动，无记录不填零，只和自己的历史比。
public enum TodayDeepeningPhase11 {

    /// 时段划分与全景十一期一致；零点整的日汇总锚点不在此
    /// 判定，由扫描先行单列排除。
    public enum Daypart: String, CaseIterable, Equatable, Hashable,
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

        static func of(hour: Int) -> Daypart {
            switch hour {
            case 6..<12: return .morning
            case 12..<18: return .afternoon
            case 18..<24: return .evening
            default: return .night
            }
        }
    }

    // MARK: - 步数时段

    public struct StepsDaypart: Equatable, Sendable, Identifiable {
        public let part: Daypart
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: String { part.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(part.label)：暂无带时刻的记录点，"
                    + "暂不能判断该时段步数"
                    + "（日汇总点无时段信息，不算夜间活动）"
            }
            return "\(part.label)：有记录 \(recordedDays) 天 · "
                + "\(pointCount) 条 · 中位数 "
                + "\(formatNumber(medianValue)) 步"
        }
    }

    public struct StepsDaypartCalendar: Equatable, Sendable {
        /// 晨、午、晚、夜固定序。
        public let dayparts: [StepsDaypart]
        public let timestampedPoints: Int
        public let dayAnchoredPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
    }

    /// 近 90 个完整日带时刻步数记录点逐时段中位数；
    /// 日汇总零点锚点单列排除，绝不算夜间。
    public static func stepsDaypartCalendar(points: [TrendPoint],
                                            now: Date,
                                            calendar: Calendar)
        -> StepsDaypartCalendar {
        let scan = daypartScan(points, now: now, calendar: calendar)
        let dayparts = Daypart.allCases.enumerated().map { index, part in
            StepsDaypart(part: part,
                         recordedDays: scan.recordedDays[index],
                         pointCount: scan.values[index].count,
                         medianValue: median(scan.values[index]))
        }
        var summary: String
        if scan.timestampedPoints > 0 {
            summary = "步数时段：近 90 个完整日带时刻的步数记录按晨、午、晚、夜分段，只看记录落在何时、数值中位多少。"
            summary += missingText(dayparts.map {
                (part: $0.part, recordedDays: $0.recordedDays)
            })
        } else {
            summary = "步数时段：近 90 个完整日暂无带时刻的步数记录点，暂不能判断时段分布；这不等于没有活动，更不等于夜间活动的。没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "步数是每日累计量，带时刻读数未必是该时段新增量，时段间不直接比多少；时段差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够。"
        summary += notesText(dayAnchoredPoints: scan.dayAnchoredPoints,
                             outsideWindowPoints: scan.outsideWindowPoints)
        return StepsDaypartCalendar(
            dayparts: dayparts,
            timestampedPoints: scan.timestampedPoints,
            dayAnchoredPoints: scan.dayAnchoredPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary)
    }

    // MARK: - 能量时段

    public struct EnergyDaypart: Equatable, Sendable, Identifiable {
        public let part: Daypart
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: String { part.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(part.label)：暂无带时刻的记录点，"
                    + "暂不能判断该时段活动能量"
                    + "（日汇总点无时段信息，不算夜间活动）"
            }
            return "\(part.label)：有记录 \(recordedDays) 天 · "
                + "\(pointCount) 条 · 中位数 "
                + "\(formatNumber(medianValue)) 千卡"
        }
    }

    public struct EnergyDaypartCalendar: Equatable, Sendable {
        /// 晨、午、晚、夜固定序。
        public let dayparts: [EnergyDaypart]
        public let timestampedPoints: Int
        public let dayAnchoredPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
    }

    /// 近 90 个完整日带时刻活动能量记录点逐时段中位数；
    /// 日汇总零点锚点单列排除，绝不算夜间。
    public static func energyDaypartCalendar(points: [TrendPoint],
                                             now: Date,
                                             calendar: Calendar)
        -> EnergyDaypartCalendar {
        let scan = daypartScan(points, now: now, calendar: calendar)
        let dayparts = Daypart.allCases.enumerated().map { index, part in
            EnergyDaypart(part: part,
                          recordedDays: scan.recordedDays[index],
                          pointCount: scan.values[index].count,
                          medianValue: median(scan.values[index]))
        }
        var summary: String
        if scan.timestampedPoints > 0 {
            summary = "能量时段：近 90 个完整日带时刻的活动能量记录按晨、午、晚、夜分段，只看记录落在何时、数值中位多少。"
            summary += missingText(dayparts.map {
                (part: $0.part, recordedDays: $0.recordedDays)
            })
        } else {
            summary = "能量时段：近 90 个完整日暂无带时刻的活动能量记录点，暂不能判断时段分布；这不等于没有活动，更不等于夜间活动的。没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "活动能量是每日累计量，带时刻读数未必是该时段新增量，时段间不直接比多少；时段差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够。"
        summary += notesText(dayAnchoredPoints: scan.dayAnchoredPoints,
                             outsideWindowPoints: scan.outsideWindowPoints)
        return EnergyDaypartCalendar(
            dayparts: dayparts,
            timestampedPoints: scan.timestampedPoints,
            dayAnchoredPoints: scan.dayAnchoredPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary)
    }

    // MARK: - 内部

    /// 近 90 个完整日带时刻记录点按时段归组的结果；
    /// 零点锚点、窗口外（含今天与未来）分别计数。
    private struct DaypartScan {
        /// 逐时段带时刻记录点的值（晨、午、晚、夜固定序）。
        let values: [[Double]]
        /// 逐时段有记录天数（同日同时段多点算一天）。
        let recordedDays: [Int]
        let timestampedPoints: Int
        let dayAnchoredPoints: Int
        let outsideWindowPoints: Int
    }

    private static func daypartScan(_ points: [TrendPoint], now: Date,
                                    calendar: Calendar) -> DaypartScan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -90,
                                        to: today) ?? today
        var values: [[Double]] = [[], [], [], []]
        var days: [Set<Date>] = [[], [], [], []]
        var timestamped = 0
        var anchored = 0
        var outside = 0
        for point in points where point.value.isFinite && point.value >= 0 {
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
            let index = Daypart.allCases.firstIndex(
                of: Daypart.of(hour: hour)) ?? 3
            values[index].append(point.value)
            days[index].insert(day)
        }
        return DaypartScan(values: values,
                           recordedDays: days.map(\.count),
                           timestampedPoints: timestamped,
                           dayAnchoredPoints: anchored,
                           outsideWindowPoints: outside)
    }

    private static func missingText(
        _ dayparts: [(part: Daypart, recordedDays: Int)]) -> String {
        let missing = dayparts.filter { $0.recordedDays == 0 }
            .map { $0.part.label }
        guard !missing.isEmpty else { return "" }
        return "\(missing.joined(separator: "、"))暂无带时刻的记录"
            + "（没记录不代表那个时段没活动）。"
    }

    private static func notesText(dayAnchoredPoints: Int,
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
