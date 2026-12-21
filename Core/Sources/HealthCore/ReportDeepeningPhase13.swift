import Foundation

/// Build 139 线A：报告十三期纯逻辑。
/// 完整度星期几（近 90 个完整日四类日指标逐星期
/// 类·天完整度）与归档星期几（同窗口逐星期构成
/// 核对）。周一至周日逐天列，只按星期几分，法定
/// 节假日与调休不识别，假期仍按所在星期几算，
/// 文案明示；今天不进窗口。
///
/// 与十二期工作日周末的区别：不再把周一至周五、
/// 周六周日各并成一边，而是七天逐天列，各星期在
/// 窗口内天数不同，类·天不直接比多少，看各自
/// 完整度百分比与有记录天数；日汇总点虽锚定当日
/// 零点，但归日日期明确，按该日星期几正常计入，
/// 不排除、也不需要带真实时刻，真实页面可直接
/// 给出分布。完整度只说明记录覆盖，不是健康分数；
/// 某天没记录不等于身体异常，缺失不等于正常；
/// 归档只核对分布、不判可归档，不生成新文件、
/// 不上传。把脉按真实测量日期分星期，只展示、
/// 不作归档门槛。
public enum ReportDeepeningPhase13 {

    public static let windowDays = 90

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

    // MARK: - 完整度星期几

    public struct CompletenessDay: Equatable, Sendable {
        public let weekday: Weekday
        public let daysInWindow: Int
        public let categoryDays: Int
        public let possibleCategoryDays: Int
        /// 窗口内全无记录时为 nil（暂不能判断，不报 0%）。
        public let completenessPercent: Int?
        public let recordedDays: Int
        public let line: String
    }

    public struct CompletenessWeekdayCalendar: Equatable, Sendable {
        /// 周一至周日固定序。
        public let days: [CompletenessDay]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessNote =
        "完整度星期几是睡眠、步数、静息心率、HRV 四类"
        + "日指标逐星期的类·天完整度，只说明记录覆盖，"
        + "不是健康分数；只算近 \(windowDays) 个完整日，"
        + "今天不进窗口。只按星期几分，法定节假日与调休"
        + "不识别。日汇总点按归日日期计入。各星期天数不同，"
        + "类·天不直接比多少；差只提示记录习惯与佩戴差异，"
        + "不证明身体变化，没记录不等于没发生，"
        + "覆盖低不等于不正常。"

    public static func completenessWeekdayCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessWeekdayCalendar {
        let scan = scanPoints(inputs, now: now, calendar: calendar)
        let total = Weekday.allCases.reduce(0) {
            $0 + scan.categoryDayTotal($1)
        }
        let days = Weekday.allCases.map { weekday -> CompletenessDay in
            let categoryDays = scan.categoryDayTotal(weekday)
            let possible = 4 * (scan.daysInWindow[weekday] ?? 0)
            let recorded = scan.recordedDays[weekday]?.count ?? 0
            let percentValue = total > 0
                ? percent(categoryDays, possible) : nil
            let line: String
            if total == 0 {
                line = "\(weekday.label)：暂无记录，"
                    + "暂不能判断该星期完整度（缺失不等于正常）。"
            } else if categoryDays == 0 {
                line = "\(weekday.label)：近 \(windowDays) 个完整日里"
                    + "该星期没有记录，完整度 0%（缺失不等于正常）。"
            } else {
                line = "\(weekday.label)：完整度 \(percentValue ?? 0)%"
                    + "（记录 \(categoryDays)/\(possible) 类·天，"
                    + "\(recorded)/\(scan.daysInWindow[weekday] ?? 0) 天"
                    + "至少一类有记录）。"
            }
            return CompletenessDay(
                weekday: weekday,
                daysInWindow: scan.daysInWindow[weekday] ?? 0,
                categoryDays: categoryDays,
                possibleCategoryDays: possible,
                completenessPercent: percentValue,
                recordedDays: recorded, line: line)
        }
        let summary: String
        if total == 0 {
            summary = "完整度星期几：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断各星期完整度；"
                + "这不等于没有发生。完整度只说明记录齐不齐，"
                + "不是健康分数。"
        } else {
            // 最高/最低用未四舍五入完整度比较，并列按
            // 周一至周日顺序列全；相差只描述不判哪天更好。
            let raw = days.map { day -> Double in
                Double(day.categoryDays)
                    / Double(max(day.possibleCategoryDays, 1)) * 100
            }
            let highest = raw.max() ?? 0
            let lowest = raw.min() ?? 0
            let diff = highest - lowest
            let relation: String
            if diff < 0.05 {
                relation = "各星期完整度相同"
            } else {
                let highestLabels = zip(days, raw)
                    .filter { $0.1 == highest }
                    .map { $0.0.weekday.label }
                    .joined(separator: "、")
                let lowestLabels = zip(days, raw)
                    .filter { $0.1 == lowest }
                    .map { $0.0.weekday.label }
                    .joined(separator: "、")
                relation = "最高\(highestLabels)、最低\(lowestLabels)，"
                    + "相差 \(String(format: "%.1f", diff)) 个百分点"
            }
            let missing = days.filter { $0.categoryDays == 0 }
                .map { $0.weekday.label }
            let missingText = missing.isEmpty ? ""
                : "\(missing.joined(separator: "、"))暂无记录"
                    + "（没记录不等于那几天没发生）。"
            summary = "完整度星期几：\(relation)；各星期天数不同，"
                + "类·天不直接比多少。\(missingText)"
                + "差只提示记录习惯与佩戴差异，不代表身体状态；"
                + "完整度只说明记录齐不齐，不是健康分数。"
        }
        return CompletenessWeekdayCalendar(
            days: days, windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary, note: completenessNote)
    }

    // MARK: - 归档星期几

    public struct ArchiveDay: Equatable, Sendable {
        public let weekday: Weekday
        public let daysInWindow: Int
        public let sleepDays: Int
        public let stepsDays: Int
        public let restingDays: Int
        public let hrvDays: Int
        public let recordedDays: Int
        public let pulseCount: Int
        public let line: String
    }

    public struct ArchiveWeekdayCalendar: Equatable, Sendable {
        /// 周一至周日固定序。
        public let days: [ArchiveDay]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let pulseOutsideWindow: Int
        public let summaryLine: String
        public let note: String
    }

    public static let archiveNote =
        "归档星期几只核对近 \(windowDays) 个完整日本机已有"
        + "记录逐星期的构成，不判可归档、不生成新文件、"
        + "不上传；今天不进窗口。只按星期几分，法定节假日"
        + "与调休不识别。日汇总点按归日日期计入。"
        + "没记录不等于没发生，暂无不等于正常。把脉按真实"
        + "测量日期分星期、只展示、不作归档门槛。"

    public static func archiveWeekdayCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveWeekdayCalendar {
        let scan = scanPoints(inputs, now: now, calendar: calendar)
        let total = Weekday.allCases.reduce(0) {
            $0 + scan.categoryDayTotal($1)
        }
        let totalPulse = Weekday.allCases.reduce(0) {
            $0 + (scan.pulseCounts[$1] ?? 0)
        }
        let days = Weekday.allCases.map { weekday -> ArchiveDay in
            let counts = scan.categoryDays[weekday] ?? [0, 0, 0, 0]
            let recorded = scan.recordedDays[weekday]?.count ?? 0
            let pulse = scan.pulseCounts[weekday] ?? 0
            let line: String
            if total == 0 && pulse == 0 {
                line = "\(weekday.label)：暂无记录，"
                    + "暂不能判断该星期归档构成（暂无不等于正常）。"
            } else if scan.categoryDayTotal(weekday) == 0 && pulse == 0 {
                line = "\(weekday.label)：该星期暂无记录，把脉 0 次"
                    + "（缺失不等于正常）。"
            } else {
                line = "\(weekday.label)：睡眠 \(counts[0]) 天、"
                    + "步数 \(counts[1]) 天、静息心率 \(counts[2]) 天、"
                    + "HRV \(counts[3]) 天、把脉 \(pulse) 次"
                    + "（\(recorded)/\(scan.daysInWindow[weekday] ?? 0) 天"
                    + "至少一类有记录；只核对分布，不判可归档）。"
            }
            return ArchiveDay(
                weekday: weekday,
                daysInWindow: scan.daysInWindow[weekday] ?? 0,
                sleepDays: counts[0], stepsDays: counts[1],
                restingDays: counts[2], hrvDays: counts[3],
                recordedDays: recorded, pulseCount: pulse, line: line)
        }
        let summary: String
        if total == 0 && totalPulse == 0 {
            summary = "归档星期几：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断各星期归档构成；"
                + "这不等于没有发生，暂无不等于正常。"
        } else if total == 0 {
            summary = "归档星期几：四类日指标暂无记录，"
                + "暂不能判断各星期构成；把脉 \(totalPulse) 次"
                + "按真实测量日期逐星期列出，只展示、不作归档门槛。"
        } else {
            let recordedTotal = days.reduce(0) { $0 + $1.recordedDays }
            let missing = days.filter {
                $0.recordedDays == 0 && $0.pulseCount == 0
            }.map { $0.weekday.label }
            let missingText = missing.isEmpty ? ""
                : "\(missing.joined(separator: "、"))暂无记录"
                    + "（缺失不等于正常）。"
            summary = "归档星期几：近 \(windowDays) 个完整日里"
                + "\(recordedTotal)/\(windowDays) 天至少一类有记录，"
                + "把脉共 \(totalPulse) 次；\(missingText)"
                + "各星期天数不同不直接比多少，只核对分布，"
                + "不判可归档。这只说明记录覆盖，不代表健康好坏。"
        }
        return ArchiveWeekdayCalendar(
            days: days, windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            pulseOutsideWindow: scan.pulseOutsideWindow,
            summaryLine: summary, note: archiveNote)
    }

    // MARK: - 内部计算

    private struct Scan {
        let windowPoints: Int
        let outsideWindowPoints: Int
        let daysInWindow: [Weekday: Int]
        let categoryDays: [Weekday: [Int]]
        let recordedDays: [Weekday: Set<Date>]
        let pulseCounts: [Weekday: Int]
        let pulseOutsideWindow: Int

        func categoryDayTotal(_ weekday: Weekday) -> Int {
            (categoryDays[weekday] ?? []).reduce(0, +)
        }
    }

    /// 窗口 [今日-90 天, 今日)；零点日汇总锚点按归日
    /// 正常计入；非有限或非正值剔除不计数
    /// （同报告一至十二期口径）。
    private static func scanPoints(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date, calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        var daysInWindow: [Weekday: Int] = [:]
        for offset in 0..<windowDays {
            if let day = calendar.date(byAdding: .day, value: offset,
                                       to: windowStart) {
                daysInWindow[Weekday.of(date: day, calendar: calendar),
                             default: 0] += 1
            }
        }
        let categories = [inputs.sleepHours, inputs.steps,
                          inputs.restingHeartRate, inputs.hrvSDNN]
        var windowPoints = 0
        var outside = 0
        var categoryDays: [Weekday: [Int]] = [:]
        var recordedDays: [Weekday: Set<Date>] = [:]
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
                let weekday = Weekday.of(date: day, calendar: calendar)
                recordedDays[weekday, default: []].insert(day)
                let key = "\(weekday.rawValue)|\(day.timeIntervalSince1970)"
                if seen.insert(key).inserted {
                    var counts = categoryDays[weekday] ?? [0, 0, 0, 0]
                    counts[index] += 1
                    categoryDays[weekday] = counts
                }
            }
        }
        var pulseCounts: [Weekday: Int] = [:]
        var pulseOutside = 0
        for session in inputs.pulseSessions {
            let day = calendar.startOfDay(for: session.date)
            guard day >= windowStart && day < today else {
                pulseOutside += 1
                continue
            }
            pulseCounts[Weekday.of(date: day, calendar: calendar),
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
