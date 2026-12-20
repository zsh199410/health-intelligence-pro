import Foundation

/// Build 133 线A：今日页十二期纯逻辑（步数工作日周末 +
/// 能量工作日周末）。窗口为近 90 个完整日，今天不进窗口，
/// 未来与窗口外单列；周一至周五为工作日，周六、周日为
/// 周末，只按星期几分，法定节假日与调休不识别，假期
/// 落在周一至周五仍算工作日，文案明示。
///
/// 与十一期时段的区别：本期只看记录落在哪个日期，当前
/// 步数/活动能量趋势输入虽是零点锚定的日汇总点，但归日
/// 日期明确，按该日是工作日还是周末正常计入，不排除、
/// 也不需要带真实时刻，真实页面可直接给出分布。两边
/// 天数不同，不直接比记录条数多少，看各自中位数与
/// 有记录天数。
///
/// 口径不变：步数与活动能量均为每日累计量；工作日与
/// 周末差多与天气、作息、佩戴和是否带手机有关，不证明
/// 身体变化、不代表活动够不够、不判断哪边更好；某边
/// 没记录不代表那几天没活动，无记录不填零，只和自己的
/// 历史比。
public enum TodayDeepeningPhase12 {

    /// 工作日/周末划分与全景、压力、心脏十二期一致；
    /// 显式判定周六、周日，不依赖 locale 的周末定义。
    public enum DayKind: String, CaseIterable, Equatable, Hashable,
        Sendable {
        case weekday
        case weekend

        public var label: String {
            switch self {
            case .weekday: return "工作日（周一至周五）"
            case .weekend: return "周末（周六、周日）"
            }
        }

        static func of(date: Date, calendar: Calendar) -> DayKind {
            let weekday = calendar.component(.weekday, from: date)
            return (weekday == 1 || weekday == 7) ? .weekend : .weekday
        }
    }

    // MARK: - 步数工作日周末

    public struct StepsSide: Equatable, Sendable, Identifiable {
        public let kind: DayKind
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: String { kind.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(kind.label)：暂无记录，"
                    + "暂不能判断该边步数"
                    + "（没记录不代表那几天没活动）"
            }
            return "\(kind.label)：有记录 \(recordedDays)/\(daysInWindow) 天 · "
                + "\(pointCount) 条 · 中位数 "
                + "\(formatNumber(medianValue)) 步"
        }
    }

    public struct StepsWeekdayWeekendCalendar: Equatable, Sendable {
        /// 工作日、周末固定序。
        public let sides: [StepsSide]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
    }

    /// 近 90 个完整日步数记录逐边中位数；
    /// 日汇总零点锚点按归日计入。
    public static func stepsWeekdayWeekendCalendar(
        points: [TrendPoint], now: Date, calendar: Calendar)
        -> StepsWeekdayWeekendCalendar {
        let scan = dayKindScan(points, now: now, calendar: calendar)
        let sides = DayKind.allCases.enumerated().map { index, kind in
            StepsSide(kind: kind,
                      daysInWindow: scan.daysInWindow[index],
                      recordedDays: scan.recordedDays[index],
                      pointCount: scan.values[index].count,
                      medianValue: median(scan.values[index]))
        }
        var summary: String
        if scan.windowPoints > 0 {
            summary = "步数工作日周末：近 90 个完整日的步数记录按工作日与周末分边，日汇总点按归日计入；只按星期几分，节假日与调休不识别。"
            summary += comparisonText(sides.map {
                (kind: $0.kind, medianValue: $0.medianValue)
            }, unit: "步")
            summary += missingText(sides.map {
                (kind: $0.kind, recordedDays: $0.recordedDays)
            })
        } else {
            summary = "步数工作日周末：近 90 个完整日暂无步数记录，暂不能判断工作日与周末分布；没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "步数是每日累计量；两边天数不同，不直接比条数多少，差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够，也不判断哪边更好。"
        summary += notesText(outsideWindowPoints: scan.outsideWindowPoints)
        return StepsWeekdayWeekendCalendar(
            sides: sides,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary)
    }

    // MARK: - 能量工作日周末

    public struct EnergySide: Equatable, Sendable, Identifiable {
        public let kind: DayKind
        public let daysInWindow: Int
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public var id: String { kind.rawValue }
        public var lineText: String {
            guard let medianValue else {
                return "\(kind.label)：暂无记录，"
                    + "暂不能判断该边活动能量"
                    + "（没记录不代表那几天没活动）"
            }
            return "\(kind.label)：有记录 \(recordedDays)/\(daysInWindow) 天 · "
                + "\(pointCount) 条 · 中位数 "
                + "\(formatNumber(medianValue)) 千卡"
        }
    }

    public struct EnergyWeekdayWeekendCalendar: Equatable, Sendable {
        /// 工作日、周末固定序。
        public let sides: [EnergySide]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
    }

    /// 近 90 个完整日活动能量记录逐边中位数；
    /// 日汇总零点锚点按归日计入。
    public static func energyWeekdayWeekendCalendar(
        points: [TrendPoint], now: Date, calendar: Calendar)
        -> EnergyWeekdayWeekendCalendar {
        let scan = dayKindScan(points, now: now, calendar: calendar)
        let sides = DayKind.allCases.enumerated().map { index, kind in
            EnergySide(kind: kind,
                       daysInWindow: scan.daysInWindow[index],
                       recordedDays: scan.recordedDays[index],
                       pointCount: scan.values[index].count,
                       medianValue: median(scan.values[index]))
        }
        var summary: String
        if scan.windowPoints > 0 {
            summary = "能量工作日周末：近 90 个完整日的活动能量记录按工作日与周末分边，日汇总点按归日计入；只按星期几分，节假日与调休不识别。"
            summary += comparisonText(sides.map {
                (kind: $0.kind, medianValue: $0.medianValue)
            }, unit: "千卡")
            summary += missingText(sides.map {
                (kind: $0.kind, recordedDays: $0.recordedDays)
            })
        } else {
            summary = "能量工作日周末：近 90 个完整日暂无活动能量记录，暂不能判断工作日与周末分布；没有记录不等于没活动，只是没测或没同步。"
        }
        summary += "活动能量是每日累计量；两边天数不同，不直接比条数多少，差多与天气、作息和佩戴有关，不证明身体变化、不代表活动够不够，也不判断哪边更好。"
        summary += notesText(outsideWindowPoints: scan.outsideWindowPoints)
        return EnergyWeekdayWeekendCalendar(
            sides: sides,
            windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary)
    }

    // MARK: - 内部

    /// 近 90 个完整日记录点按工作日/周末归组的结果；
    /// 零点日汇总点按归日计入，窗口外（含今天与未来）单列。
    private struct DayKindScan {
        /// 逐边记录点的值（工作日、周末固定序）。
        let values: [[Double]]
        /// 逐边有记录天数（同日多点算一天）。
        let recordedDays: [Int]
        /// 窗口内逐边日历天数（两边天数不同）。
        let daysInWindow: [Int]
        let windowPoints: Int
        let outsideWindowPoints: Int
    }

    private static func dayKindScan(_ points: [TrendPoint], now: Date,
                                    calendar: Calendar) -> DayKindScan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -90,
                                        to: today) ?? today
        var daysInWindow = [0, 0]
        for offset in 0..<90 {
            guard let day = calendar.date(byAdding: .day, value: offset,
                                          to: windowStart) else { continue }
            let kind = DayKind.of(date: day, calendar: calendar)
            daysInWindow[DayKind.allCases.firstIndex(of: kind) ?? 0] += 1
        }
        var values: [[Double]] = [[], []]
        var days: [Set<Date>] = [[], []]
        var windowPoints = 0
        var outside = 0
        for point in points where point.value.isFinite && point.value >= 0 {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day >= windowStart && day < today else {
                outside += 1
                continue
            }
            windowPoints += 1
            let kind = DayKind.of(date: day, calendar: calendar)
            let index = DayKind.allCases.firstIndex(of: kind) ?? 0
            values[index].append(point.value)
            days[index].insert(day)
        }
        return DayKindScan(values: values,
                           recordedDays: days.map(\.count),
                           daysInWindow: daysInWindow,
                           windowPoints: windowPoints,
                           outsideWindowPoints: outside)
    }

    private static func comparisonText(
        _ sides: [(kind: DayKind, medianValue: Double?)],
        unit: String) -> String {
        guard sides.count == 2,
              let weekday = sides[0].medianValue,
              let weekend = sides[1].medianValue else {
            return "只有一边有记录，暂不能比较两边中位数。"
        }
        let difference = abs(weekday - weekend)
        if formatNumber(difference) == "0" {
            return "工作日与周末中位数相同（\(formatNumber(weekday)) \(unit)）。"
        }
        let higher = weekday > weekend ? "工作日" : "周末"
        return "\(higher)中位数高约 \(formatNumber(difference)) \(unit)"
            + "（工作日 \(formatNumber(weekday)) \(unit)、"
            + "周末 \(formatNumber(weekend)) \(unit)）。"
    }

    private static func missingText(
        _ sides: [(kind: DayKind, recordedDays: Int)]) -> String {
        let missing = sides.filter { $0.recordedDays == 0 }
            .map { $0.kind.label }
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
