import Foundation

/// Build 144 线A：报告十四期纯逻辑。
/// 完整度月份（近 365 个完整日四类日指标逐月
/// 类·天完整度）与归档月份（同窗口逐月构成
/// 核对）。一月至十二月逐月列，不同年份的同月
/// 合并（如去年十二月与今年十二月同组）；今天
/// 不进窗口。
///
/// 与八期月历的区别：不再按近 6 个完整自然月
/// 加本月至今的时间顺序列，而是按月份本身
/// 一月至十二月固定序合并跨年同月。各月天数
/// 不同，分母逐月分开算，类·天与次数不直接
/// 比多少，看各自完整度百分比与有记录天数；
/// 日汇总点虽锚定当日零点，但归日日期明确，
/// 按该日所在月份正常计入，不排除、也不需要
/// 带真实时刻。页面睡眠只读近 186 天、其余
/// 三类读近 731 天，较早月份的睡眠落在读取
/// 窗外，完整度与归档会被低估，文案明示。
/// 完整度只说明记录覆盖，不是健康分数，完整
/// 度低只说明记录少、不等于身体差；某月没
/// 记录不等于身体异常，缺失不等于正常；归档
/// 只核对分布、不判可归档，不生成新文件、
/// 不上传。把脉按真实测量日期分月，只展示、
/// 不作归档门槛。
public enum ReportDeepeningPhase14 {

    public static let windowDays = 365

    /// 一月至十二月固定序；显式按 month 组件判定，
    /// 不依赖 locale 的月份名称。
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

        static func of(date: Date, calendar: Calendar) -> Month {
            Month(rawValue: calendar.component(.month, from: date))
                ?? .january
        }
    }

    // MARK: - 完整度月份

    public struct CompletenessMonth: Equatable, Sendable {
        public let month: Month
        public let daysInWindow: Int
        public let categoryDays: Int
        public let possibleCategoryDays: Int
        /// 窗口内全无记录时为 nil（暂不能判断，不报 0%）。
        public let completenessPercent: Int?
        public let recordedDays: Int
        public let line: String
    }

    public struct CompletenessMonthCalendar: Equatable, Sendable {
        /// 一月至十二月固定序。
        public let months: [CompletenessMonth]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessNote =
        "完整度月份是睡眠、步数、静息心率、HRV 四类"
        + "日指标逐月的类·天完整度，只说明记录覆盖，"
        + "不是健康分数；只算近 \(windowDays) 个完整日，"
        + "今天不进窗口。不同年份的同月合并。日汇总点"
        + "按归日日期计入。各月天数不同，分母逐月分开算，"
        + "类·天不直接比多少；睡眠只读近 186 天，较早"
        + "月份完整度会被低估。差只提示记录习惯与佩戴差异，"
        + "不证明身体变化，没记录不等于没发生，"
        + "完整度低只说明记录少、不等于身体差。"

    public static func completenessMonthCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessMonthCalendar {
        let scan = scanPoints(inputs, now: now, calendar: calendar)
        let total = Month.allCases.reduce(0) {
            $0 + scan.categoryDayTotal($1)
        }
        let months = Month.allCases.map { month -> CompletenessMonth in
            let categoryDays = scan.categoryDayTotal(month)
            let possible = 4 * (scan.daysInWindow[month] ?? 0)
            let recorded = scan.recordedDays[month]?.count ?? 0
            let percentValue = total > 0
                ? percent(categoryDays, possible) : nil
            let line: String
            if total == 0 {
                line = "\(month.label)：暂无记录，"
                    + "暂不能判断该月完整度（缺失不等于正常）。"
            } else if categoryDays == 0 {
                line = "\(month.label)：近 \(windowDays) 个完整日里"
                    + "该月没有记录，完整度 0%（缺失不等于正常）。"
            } else {
                line = "\(month.label)：完整度 \(percentValue ?? 0)%"
                    + "（记录 \(categoryDays)/\(possible) 类·天，"
                    + "\(recorded)/\(scan.daysInWindow[month] ?? 0) 天"
                    + "至少一类有记录）。"
            }
            return CompletenessMonth(
                month: month,
                daysInWindow: scan.daysInWindow[month] ?? 0,
                categoryDays: categoryDays,
                possibleCategoryDays: possible,
                completenessPercent: percentValue,
                recordedDays: recorded, line: line)
        }
        let summary: String
        if total == 0 {
            summary = "完整度月份：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断各月完整度；"
                + "这不等于没有发生。完整度只说明记录齐不齐，"
                + "不是健康分数。"
        } else {
            // 最高/最低用未四舍五入完整度比较，并列按
            // 一月至十二月顺序列全；相差只描述不判哪月更好。
            let raw = months.map { month -> Double in
                Double(month.categoryDays)
                    / Double(max(month.possibleCategoryDays, 1)) * 100
            }
            let highest = raw.max() ?? 0
            let lowest = raw.min() ?? 0
            let diff = highest - lowest
            let relation: String
            if diff < 0.05 {
                relation = "各月完整度相同"
            } else {
                let highestLabels = zip(months, raw)
                    .filter { $0.1 == highest }
                    .map { $0.0.month.label }
                    .joined(separator: "、")
                let lowestLabels = zip(months, raw)
                    .filter { $0.1 == lowest }
                    .map { $0.0.month.label }
                    .joined(separator: "、")
                relation = "最高\(highestLabels)、最低\(lowestLabels)，"
                    + "相差 \(String(format: "%.1f", diff)) 个百分点"
            }
            let missing = months.filter { $0.categoryDays == 0 }
                .map { $0.month.label }
            let missingText = missing.isEmpty ? ""
                : "\(missing.joined(separator: "、"))暂无记录"
                    + "（没记录不等于那些月份没发生）。"
            summary = "完整度月份：\(relation)；各月天数不同，"
                + "类·天不直接比多少。\(missingText)"
                + "差只提示记录习惯与佩戴差异，不代表身体状态；"
                + "完整度低只说明记录少、不等于身体差，"
                + "不是健康分数。"
        }
        return CompletenessMonthCalendar(
            months: months, windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary, note: completenessNote)
    }

    // MARK: - 归档月份

    public struct ArchiveMonth: Equatable, Sendable {
        public let month: Month
        public let daysInWindow: Int
        public let sleepDays: Int
        public let stepsDays: Int
        public let restingDays: Int
        public let hrvDays: Int
        public let recordedDays: Int
        public let pulseCount: Int
        public let line: String
    }

    public struct ArchiveMonthCalendar: Equatable, Sendable {
        /// 一月至十二月固定序。
        public let months: [ArchiveMonth]
        public let windowPoints: Int
        public let outsideWindowPoints: Int
        public let pulseOutsideWindow: Int
        public let summaryLine: String
        public let note: String
    }

    public static let archiveNote =
        "归档月份只核对近 \(windowDays) 个完整日本机已有"
        + "记录逐月的构成，不判可归档、不生成新文件、"
        + "不上传；今天不进窗口。不同年份的同月合并。"
        + "日汇总点按归日日期计入；睡眠只读近 186 天，"
        + "较早月份会被低估。各月天数不同，次数不直接"
        + "比多少。没记录不等于没发生，暂无不等于正常。"
        + "把脉按真实测量日期分月、只展示、不作归档门槛。"

    public static func archiveMonthCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveMonthCalendar {
        let scan = scanPoints(inputs, now: now, calendar: calendar)
        let total = Month.allCases.reduce(0) {
            $0 + scan.categoryDayTotal($1)
        }
        let totalPulse = Month.allCases.reduce(0) {
            $0 + (scan.pulseCounts[$1] ?? 0)
        }
        let months = Month.allCases.map { month -> ArchiveMonth in
            let counts = scan.categoryDays[month] ?? [0, 0, 0, 0]
            let recorded = scan.recordedDays[month]?.count ?? 0
            let pulse = scan.pulseCounts[month] ?? 0
            let line: String
            if total == 0 && pulse == 0 {
                line = "\(month.label)：暂无记录，"
                    + "暂不能判断该月归档构成（暂无不等于正常）。"
            } else if scan.categoryDayTotal(month) == 0 && pulse == 0 {
                line = "\(month.label)：该月暂无记录，把脉 0 次"
                    + "（缺失不等于正常）。"
            } else {
                line = "\(month.label)：睡眠 \(counts[0]) 天、"
                    + "步数 \(counts[1]) 天、静息心率 \(counts[2]) 天、"
                    + "HRV \(counts[3]) 天、把脉 \(pulse) 次"
                    + "（\(recorded)/\(scan.daysInWindow[month] ?? 0) 天"
                    + "至少一类有记录；只核对分布，不判可归档）。"
            }
            return ArchiveMonth(
                month: month,
                daysInWindow: scan.daysInWindow[month] ?? 0,
                sleepDays: counts[0], stepsDays: counts[1],
                restingDays: counts[2], hrvDays: counts[3],
                recordedDays: recorded, pulseCount: pulse, line: line)
        }
        let summary: String
        if total == 0 && totalPulse == 0 {
            summary = "归档月份：近 \(windowDays) 个完整日里"
                + "暂无记录，暂不能判断各月归档构成；"
                + "这不等于没有发生，暂无不等于正常。"
        } else if total == 0 {
            summary = "归档月份：四类日指标暂无记录，"
                + "暂不能判断各月构成；把脉 \(totalPulse) 次"
                + "按真实测量日期逐月列出，只展示、不作归档门槛。"
        } else {
            let recordedTotal = months.reduce(0) { $0 + $1.recordedDays }
            let missing = months.filter {
                $0.recordedDays == 0 && $0.pulseCount == 0
            }.map { $0.month.label }
            let missingText = missing.isEmpty ? ""
                : "\(missing.joined(separator: "、"))暂无记录"
                    + "（缺失不等于正常）。"
            summary = "归档月份：近 \(windowDays) 个完整日里"
                + "\(recordedTotal)/\(windowDays) 天至少一类有记录，"
                + "把脉共 \(totalPulse) 次；\(missingText)"
                + "各月天数不同不直接比多少，只核对分布，"
                + "不判可归档。这只说明记录覆盖，不代表健康好坏。"
        }
        return ArchiveMonthCalendar(
            months: months, windowPoints: scan.windowPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            pulseOutsideWindow: scan.pulseOutsideWindow,
            summaryLine: summary, note: archiveNote)
    }

    // MARK: - 内部计算

    private struct Scan {
        let windowPoints: Int
        let outsideWindowPoints: Int
        let daysInWindow: [Month: Int]
        let categoryDays: [Month: [Int]]
        let recordedDays: [Month: Set<Date>]
        let pulseCounts: [Month: Int]
        let pulseOutsideWindow: Int

        func categoryDayTotal(_ month: Month) -> Int {
            (categoryDays[month] ?? []).reduce(0, +)
        }
    }

    /// 窗口 [今日-365 天, 今日)；零点日汇总锚点按归日
    /// 正常计入；非有限或非正值剔除不计数
    /// （同报告一至十三期口径）。
    private static func scanPoints(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date, calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        var daysInWindow: [Month: Int] = [:]
        for offset in 0..<windowDays {
            if let day = calendar.date(byAdding: .day, value: offset,
                                       to: windowStart) {
                daysInWindow[Month.of(date: day, calendar: calendar),
                             default: 0] += 1
            }
        }
        let categories = [inputs.sleepHours, inputs.steps,
                          inputs.restingHeartRate, inputs.hrvSDNN]
        var windowPoints = 0
        var outside = 0
        var categoryDays: [Month: [Int]] = [:]
        var recordedDays: [Month: Set<Date>] = [:]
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
                let month = Month.of(date: day, calendar: calendar)
                recordedDays[month, default: []].insert(day)
                let key = "\(month.rawValue)|\(day.timeIntervalSince1970)"
                if seen.insert(key).inserted {
                    var counts = categoryDays[month] ?? [0, 0, 0, 0]
                    counts[index] += 1
                    categoryDays[month] = counts
                }
            }
        }
        var pulseCounts: [Month: Int] = [:]
        var pulseOutside = 0
        for session in inputs.pulseSessions {
            let day = calendar.startOfDay(for: session.date)
            guard day >= windowStart && day < today else {
                pulseOutside += 1
                continue
            }
            pulseCounts[Month.of(date: day, calendar: calendar),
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
