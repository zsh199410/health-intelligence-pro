import Foundation

/// Build 134 线A：报告十二期纯逻辑。
/// 完整度工作日周末（近 90 个完整日四类日指标逐边
/// 类·天完整度）与归档工作日周末（同窗口逐边构成
/// 核对）。周一至周五为工作日，周六、周日为周末，
/// 只按星期几分，法定节假日与调休不识别，假期落在
/// 周一至周五仍算工作日，文案明示；今天不进窗口。
///
/// 与十一期时段的区别：本期只看记录落在哪个日期，
/// 日汇总点虽锚定当日零点，但归日日期明确，按该日
/// 是工作日还是周末正常计入，不排除、也不需要带
/// 真实时刻，真实页面可直接给出分布。两边天数不同，
/// 类·天不直接比多少，看各自完整度百分比。
/// 完整度只说明记录覆盖，不是健康分数；某边没记录
/// 不等于身体异常，缺失不等于正常；归档只核对分布、
/// 不判可归档，不生成新文件、不上传。把脉按真实
/// 测量日期分边，只展示、不作归档门槛。
public enum ReportDeepeningPhase12 {

    public static let windowDays = 90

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

    // MARK: - 完整度工作日周末

    public struct CompletenessSide: Equatable, Sendable {
        public let kind: DayKind
        public let daysInWindow: Int
        public let categoryDays: Int
        public let possibleCategoryDays: Int
        /// 窗口内全无记录时为 nil（暂不能判断，不报 0%）。
        public let completenessPercent: Int?
        public let recordedDays: Int
        public let line: String
    }

    public struct CompletenessWeekdayWeekendCalendar: Equatable, Sendable {
        public let sides: [CompletenessSide]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessNote =
        "完整度工作日周末是睡眠、步数、静息心率、HRV 四类"
        + "日指标在工作日与周末各自的类·天完整度，只说明"
        + "记录覆盖，不是健康分数；只算近 \(windowDays) 个完整日，"
        + "今天不进窗口。只按星期几分，法定节假日与调休"
        + "不识别。日汇总点按归日日期计入。两边天数不同，"
        + "类·天不直接比多少；差只提示记录习惯与佩戴差异，"
        + "不证明身体变化，没记录不等于没发生，"
        + "覆盖低不等于不正常。"

    public static func completenessWeekdayWeekendCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessWeekdayWeekendCalendar {
        let scan = scanPoints(inputs, now: now, calendar: calendar)
        let total = DayKind.allCases.reduce(0) {
            $0 + scan.categoryDayTotal($1)
        }
        let sides = DayKind.allCases.map { kind -> CompletenessSide in
            let days = scan.categoryDayTotal(kind)
            let possible = 4 * (scan.daysInWindow[kind] ?? 0)
            let recorded = scan.recordedDays[kind]?.count ?? 0
            let percentValue = total > 0 ? percent(days, possible) : nil
            let line: String
            if total == 0 {
                line = "\(kind.label)：暂无记录，"
                    + "暂不能判断该边完整度（缺失不等于正常）。"
            } else if days == 0 {
                line = "\(kind.label)：近 \(windowDays) 个完整日里"
                    + "该边没有记录，完整度 0%（缺失不等于正常）。"
            } else {
                line = "\(kind.label)：完整度 \(percentValue ?? 0)%"
                    + "（记录 \(days)/\(possible) 类·天，"
                    + "\(recorded)/\(scan.daysInWindow[kind] ?? 0) 天"
                    + "至少一类有记录）。"
            }
            return CompletenessSide(
                kind: kind, daysInWindow: scan.daysInWindow[kind] ?? 0,
                categoryDays: days, possibleCategoryDays: possible,
                completenessPercent: percentValue,
                recordedDays: recorded, line: line)
        }
        let summary: String
        if total == 0 {
            summary = "完整度工作日周末：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断工作日与周末完整度；"
                + "这不等于没有发生。完整度只说明记录齐不齐，"
                + "不是健康分数。"
        } else {
            let weekday = sides[0].completenessPercent ?? 0
            let weekend = sides[1].completenessPercent ?? 0
            let rawWeekday = Double(sides[0].categoryDays)
                / Double(max(sides[0].possibleCategoryDays, 1)) * 100
            let rawWeekend = Double(sides[1].categoryDays)
                / Double(max(sides[1].possibleCategoryDays, 1)) * 100
            let diff = abs(rawWeekday - rawWeekend)
            let diffText = String(format: "%.1f", diff)
            let relation: String
            if diff < 0.05 {
                relation = "两边完整度相同"
            } else if rawWeekend > rawWeekday {
                relation = "周末高 \(diffText) 个百分点"
            } else {
                relation = "工作日高 \(diffText) 个百分点"
            }
            summary = "完整度工作日周末：工作日 \(weekday)%、"
                + "周末 \(weekend)%，\(relation)；两边天数不同，"
                + "类·天不直接比多少。差只提示记录习惯与佩戴差异，"
                + "不代表身体状态；完整度只说明记录齐不齐，"
                + "不是健康分数。"
        }
        return CompletenessWeekdayWeekendCalendar(
            sides: sides, windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary, note: completenessNote)
    }

    // MARK: - 归档工作日周末

    public struct ArchiveSide: Equatable, Sendable {
        public let kind: DayKind
        public let daysInWindow: Int
        public let sleepDays: Int
        public let stepsDays: Int
        public let restingDays: Int
        public let hrvDays: Int
        public let recordedDays: Int
        public let pulseCount: Int
        public let line: String
    }

    public struct ArchiveWeekdayWeekendCalendar: Equatable, Sendable {
        public let sides: [ArchiveSide]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let pulseOutsideWindow: Int
        public let summaryLine: String
        public let note: String
    }

    public static let archiveNote =
        "归档工作日周末只核对近 \(windowDays) 个完整日本机已有"
        + "记录在工作日与周末的构成，不判可归档、不生成"
        + "新文件、不上传；今天不进窗口。只按星期几分，"
        + "法定节假日与调休不识别。日汇总点按归日日期计入。"
        + "没记录不等于没发生，暂无不等于正常。把脉按真实"
        + "测量日期分边、只展示、不作归档门槛。"

    public static func archiveWeekdayWeekendCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveWeekdayWeekendCalendar {
        let scan = scanPoints(inputs, now: now, calendar: calendar)
        let total = DayKind.allCases.reduce(0) {
            $0 + scan.categoryDayTotal($1)
        }
        let totalPulse = DayKind.allCases.reduce(0) {
            $0 + (scan.pulseCounts[$1] ?? 0)
        }
        let sides = DayKind.allCases.map { kind -> ArchiveSide in
            let counts = scan.categoryDays[kind] ?? [0, 0, 0, 0]
            let recorded = scan.recordedDays[kind]?.count ?? 0
            let pulse = scan.pulseCounts[kind] ?? 0
            let line: String
            if total == 0 && pulse == 0 {
                line = "\(kind.label)：暂无记录，"
                    + "暂不能判断该边归档构成（暂无不等于正常）。"
            } else if scan.categoryDayTotal(kind) == 0 && pulse == 0 {
                line = "\(kind.label)：该边暂无记录，把脉 0 次"
                    + "（缺失不等于正常）。"
            } else {
                line = "\(kind.label)：睡眠 \(counts[0]) 天、"
                    + "步数 \(counts[1]) 天、静息心率 \(counts[2]) 天、"
                    + "HRV \(counts[3]) 天、把脉 \(pulse) 次"
                    + "（\(recorded)/\(scan.daysInWindow[kind] ?? 0) 天"
                    + "至少一类有记录；只核对分布，不判可归档）。"
            }
            return ArchiveSide(
                kind: kind, daysInWindow: scan.daysInWindow[kind] ?? 0,
                sleepDays: counts[0], stepsDays: counts[1],
                restingDays: counts[2], hrvDays: counts[3],
                recordedDays: recorded, pulseCount: pulse, line: line)
        }
        let summary: String
        if total == 0 && totalPulse == 0 {
            summary = "归档工作日周末：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断工作日与周末归档构成；"
                + "这不等于没有发生，暂无不等于正常。"
        } else if total == 0 {
            summary = "归档工作日周末：四类日指标暂无记录，"
                + "暂不能判断各边构成；把脉 \(totalPulse) 次"
                + "按真实测量日期逐边列出，只展示、不作归档门槛。"
        } else {
            summary = "归档工作日周末：工作日 "
                + "\(sides[0].recordedDays)/\(sides[0].daysInWindow) 天、"
                + "周末 \(sides[1].recordedDays)/\(sides[1].daysInWindow) 天"
                + "至少一类有记录，把脉共 \(totalPulse) 次；"
                + "两边天数不同不直接比多少，只核对分布，"
                + "不判可归档。这只说明记录覆盖，不代表健康好坏。"
        }
        return ArchiveWeekdayWeekendCalendar(
            sides: sides, windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            pulseOutsideWindow: scan.pulseOutsideWindow,
            summaryLine: summary, note: archiveNote)
    }

    // MARK: - 内部计算

    private struct Scan {
        let windowPoints: Int
        let outsideWindowPoints: Int
        let daysInWindow: [DayKind: Int]
        let categoryDays: [DayKind: [Int]]
        let recordedDays: [DayKind: Set<Date>]
        let pulseCounts: [DayKind: Int]
        let pulseOutsideWindow: Int

        func categoryDayTotal(_ kind: DayKind) -> Int {
            (categoryDays[kind] ?? []).reduce(0, +)
        }
    }

    /// 窗口 [今日-90 天, 今日)；零点日汇总锚点按归日
    /// 正常计入（与十一期时段排除锚点不同）；非有限或
    /// 非正值剔除不计数（同报告一至十一期口径）。
    private static func scanPoints(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date, calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        var daysInWindow: [DayKind: Int] = [.weekday: 0, .weekend: 0]
        for offset in 0..<windowDays {
            if let day = calendar.date(byAdding: .day, value: offset,
                                       to: windowStart) {
                daysInWindow[DayKind.of(date: day, calendar: calendar),
                             default: 0] += 1
            }
        }
        let categories = [inputs.sleepHours, inputs.steps,
                          inputs.restingHeartRate, inputs.hrvSDNN]
        var windowPoints = 0
        var outside = 0
        var categoryDays: [DayKind: [Int]] = [:]
        var recordedDays: [DayKind: Set<Date>] = [:]
        for (index, values) in categories.enumerated() {
            var seen: Set<String> = []
            for value in values
            where value.value.isFinite && value.value > 0 {
                let day = calendar.startOfDay(for: value.date)
                guard day >= windowStart && day < today else {
                    outside += 1
                    continue
                }
                windowPoints += 1
                let kind = DayKind.of(date: day, calendar: calendar)
                recordedDays[kind, default: []].insert(day)
                let key = "\(kind.rawValue)|\(day.timeIntervalSince1970)"
                if seen.insert(key).inserted {
                    var counts = categoryDays[kind] ?? [0, 0, 0, 0]
                    counts[index] += 1
                    categoryDays[kind] = counts
                }
            }
        }
        var pulseCounts: [DayKind: Int] = [:]
        var pulseOutside = 0
        for session in inputs.pulseSessions {
            let day = calendar.startOfDay(for: session.date)
            guard day >= windowStart && day < today else {
                pulseOutside += 1
                continue
            }
            pulseCounts[DayKind.of(date: day, calendar: calendar),
                        default: 0] += 1
        }
        return Scan(windowPoints: windowPoints,
                    outsideWindowPoints: outside,
                    daysInWindow: daysInWindow,
                    categoryDays: categoryDays,
                    recordedDays: recordedDays,
                    pulseCounts: pulseCounts,
                    pulseOutsideWindow: pulseOutside)
    }

    private static func percent(_ numerator: Int,
                                _ denominator: Int) -> Int? {
        denominator > 0
            ? Int((Double(numerator) / Double(denominator) * 100).rounded())
            : nil
    }
}
