import Foundation

/// Build 141 线B：压力页深化十四期（负荷月份 +
/// 恢复月份）。窗口为近 365 个完整日，今天还没
/// 过完不进窗口；按一月至十二月逐月分开看，
/// 不同年份的同一个月合并计算（如去年十二月与
/// 今年十二月同组）。各月天数不同，占比各自以
/// 该月可判断日为分母，分母逐月分开算，不直接
/// 比偏负荷或恢复天数多少，文案明示。
///
/// 与八期月历的区别：八期是近 6 个完整自然月
/// 逐月列、本月至今单列；本期把近 365 个完整日
/// 按月份归组，跨年的同一个月合并，看的是
/// 一年里各月份的信号构成。零点锚定的逐日结论
/// 归日日期明确，按该日所在月份正常计入，
/// 不排除、也不需要带真实时刻（月份口径，与
/// 时段口径不同）；同日多条结论只取最晚一条，
/// 避免同一天重复计数。
///
/// 口径不变：只数逐日一致性结论的天数，不生成
/// 压力分或恢复分；逐日结论是心率变异性、静息
/// 心率与睡眠信号的估算，不是压力诊断；可判断
/// 日 = 偏负荷+偏轻松+不一致+平常范围，依据
/// 不足与无记录不进分母。月份之间差只描述信号
/// 构成，并可能与作息、活动量和佩戴有关，
/// 不证明身体变化、不判断哪个月更好；某月没
/// 记录不等于那个月没有负荷或没有恢复，也不
/// 等于正常，更不是诊断。记录少的月份占比易被
/// 单日结论左右，文案明示。
public enum StressDeepeningPhase14 {

    /// 统计窗口：近 365 个完整日（算到昨日）。
    public static let windowDays = 365

    /// 月份（一月至十二月，跨年同月合并）。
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

        /// 按本地月份归类（Calendar month：一月为 1）。
        static func of(date: Date, calendar: Calendar) -> Month {
            Month(rawValue: calendar.component(.month, from: date))
                ?? .january
        }
    }

    // MARK: - 负荷月份

    public struct StrainMonth: Equatable, Sendable {
        public let month: Month
        /// 窗口内该月出现的天数（各月天数不同）。
        public let daysInWindow: Int
        /// 该月有逐日结论的天数（同日多条只算一天）。
        public let conclusionDays: Int
        public let strainDays: Int
        public let judgedDays: Int
        /// 依据不足或无有效结论的天数，不进分母。
        public let unjudgedDays: Int
        public var strainSharePercent: Double? {
            judgedDays > 0
                ? Double(strainDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct StrainMonthCalendar: Equatable, Sendable {
        /// 固定顺序：一月至十二月。
        public let months: [StrainMonth]
        /// 窗口外结论条数（早于窗口、今天与未来，已排除）。
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = months.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["负荷月份：近 \(windowDays) 个完整日里"
                    + "还没有可判断的逐日结论，暂不能判断各月"
                    + "偏负荷占比；没有记录不等于没有负荷，"
                    + "也不等于正常。"]
                    + tailLines(outsideWindow: outsideWindow)
            }
            var lines = ["负荷月份（近 \(windowDays) 个完整日，"
                + "逐月偏负荷占该月可判断日，不同年份的同一个月"
                + "合并计算，不是压力分；逐日结论是心率变异性、"
                + "静息心率与睡眠信号的估算）："]
            for month in months {
                if let share = month.strainSharePercent {
                    lines.append("\(month.month.label)：偏负荷 "
                        + "\(month.strainDays) 天（可判断 "
                        + "\(month.judgedDays) 天，约占 \(fmt(share))%；"
                        + "窗口内该月 \(month.daysInWindow) 天）。")
                } else {
                    lines.append("\(month.month.label)：暂无可判断的"
                        + "逐日结论，暂不能判断偏负荷占比"
                        + "（没记录不等于那个月没有负荷，"
                        + "也不等于正常）。")
                }
            }
            lines.append(comparisonLine(
                months: months,
                share: { $0.strainSharePercent },
                subject: "偏负荷占比"))
            lines.append("依据不足与无记录日不进分母；各月天数"
                + "不同，已按各自可判断日算占比，天数和占比"
                + "不直接比多少，记录少的月份占比易被单日结论"
                + "左右。差只描述信号构成，可能与作息、活动量"
                + "和佩戴有关，不证明身体变化，也不判断哪个月"
                + "更好。")
            lines += tailLines(outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func strainMonthCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> StrainMonthCalendar {
        let scan = scanDays(days: days, now: now, calendar: calendar)
        return StrainMonthCalendar(
            months: Month.allCases.map { month in
                let counts = scan.counts[month] ?? Counts()
                return StrainMonth(
                    month: month,
                    daysInWindow: scan.daysInWindow[month] ?? 0,
                    conclusionDays: counts.conclusionDays,
                    strainDays: counts.strain,
                    judgedDays: counts.judged,
                    unjudgedDays: counts.unjudged)
            },
            outsideWindow: scan.outsideWindow)
    }

    // MARK: - 恢复月份

    public struct RecoveryMonth: Equatable, Sendable {
        public let month: Month
        /// 窗口内该月出现的天数（各月天数不同）。
        public let daysInWindow: Int
        /// 该月有逐日结论的天数（同日多条只算一天）。
        public let conclusionDays: Int
        /// 恢复日 = 信号一致偏轻松的天数。
        public let easeDays: Int
        public let strainDays: Int
        public let judgedDays: Int
        /// 依据不足或无有效结论的天数，不进分母。
        public let unjudgedDays: Int
        public var easeSharePercent: Double? {
            judgedDays > 0
                ? Double(easeDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct RecoveryMonthCalendar: Equatable, Sendable {
        /// 固定顺序：一月至十二月。
        public let months: [RecoveryMonth]
        /// 窗口外结论条数（早于窗口、今天与未来，已排除）。
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = months.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["恢复月份：近 \(windowDays) 个完整日里"
                    + "还没有可判断的逐日结论，暂不能判断各月"
                    + "恢复占比；没有记录不等于没有恢复，"
                    + "也不等于正常。"]
                    + tailLines(outsideWindow: outsideWindow)
            }
            var lines = ["恢复月份（近 \(windowDays) 个完整日，"
                + "逐月恢复日占该月可判断日，不同年份的同一个月"
                + "合并计算，恢复日指信号一致偏轻松，不是恢复分；"
                + "逐日结论是心率变异性、静息心率与睡眠信号的"
                + "估算）："]
            for month in months {
                if let share = month.easeSharePercent {
                    lines.append("\(month.month.label)：恢复 "
                        + "\(month.easeDays) 天、偏负荷 "
                        + "\(month.strainDays) 天（可判断 "
                        + "\(month.judgedDays) 天，恢复约占 "
                        + "\(fmt(share))%；窗口内该月 "
                        + "\(month.daysInWindow) 天）。")
                } else {
                    lines.append("\(month.month.label)：暂无可判断的"
                        + "逐日结论，暂不能判断恢复占比"
                        + "（没记录不等于那个月没有恢复，"
                        + "也不等于正常）。")
                }
            }
            lines.append(comparisonLine(
                months: months,
                share: { $0.easeSharePercent },
                subject: "恢复占比"))
            lines.append("没有记录或依据不足的日子不算恢复日，"
                + "也不等于没有恢复；各月天数不同，天数和占比"
                + "不直接比多少，差只描述信号构成，不代表身体"
                + "状态好坏。")
            lines += tailLines(outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func recoveryMonthCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> RecoveryMonthCalendar {
        let scan = scanDays(days: days, now: now, calendar: calendar)
        return RecoveryMonthCalendar(
            months: Month.allCases.map { month in
                let counts = scan.counts[month] ?? Counts()
                return RecoveryMonth(
                    month: month,
                    daysInWindow: scan.daysInWindow[month] ?? 0,
                    conclusionDays: counts.conclusionDays,
                    easeDays: counts.ease,
                    strainDays: counts.strain,
                    judgedDays: counts.judged,
                    unjudgedDays: counts.unjudged)
            },
            outsideWindow: scan.outsideWindow)
    }

    // MARK: - 内部计算

    private struct Counts {
        var conclusionDays = 0
        var strain = 0
        var ease = 0
        var judged = 0
        var unjudged = 0

        mutating func add(_ verdict: RecoveryComposition.Verdict?) {
            conclusionDays += 1
            switch verdict {
            case .consistentStrain:
                strain += 1
                judged += 1
            case .consistentEase:
                ease += 1
                judged += 1
            case .allTypical, .mixed:
                judged += 1
            case .insufficient, nil:
                unjudged += 1
            }
        }
    }

    private struct Scan {
        let counts: [Month: Counts]
        let daysInWindow: [Month: Int]
        let outsideWindow: Int
    }

    /// 扫一遍逐日结论：窗口为近 365 个完整日
    /// [今日-365 天, 今日)，今天、未来与窗口外单列；
    /// 同日多条只取最晚一条。零点锚点归日明确，
    /// 按该日所在月份正常计入。
    private static func scanDays(days: [RecoveryHistory.Day], now: Date,
                                 calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        var daysInWindow: [Month: Int] = [:]
        for offset in 0..<windowDays {
            guard let day = calendar.date(byAdding: .day,
                                          value: offset,
                                          to: windowStart) else { continue }
            daysInWindow[Month.of(date: day, calendar: calendar),
                         default: 0] += 1
        }
        var outside = 0
        var latestByDay: [Date: RecoveryHistory.Day] = [:]
        for entry in days {
            let day = calendar.startOfDay(for: entry.date)
            guard day >= windowStart && day < today else {
                outside += 1
                continue
            }
            if let existing = latestByDay[day] {
                if entry.date >= existing.date {
                    latestByDay[day] = entry
                }
            } else {
                latestByDay[day] = entry
            }
        }
        var counts: [Month: Counts] = [:]
        for (day, entry) in latestByDay {
            counts[Month.of(date: day, calendar: calendar),
                   default: Counts()].add(entry.verdict)
        }
        return Scan(counts: counts, daysInWindow: daysInWindow,
                    outsideWindow: outside)
    }

    /// 最高/最低月份并列按一月至十二月顺序列全，相差用
    /// 未四舍五入占比之差；只有一个月份可判断时不比较。
    private static func comparisonLine<T>(
        months: [T], share: (T) -> Double?, subject: String
    ) -> String {
        let judged: [(label: String, share: Double)] =
            zip(Month.allCases, months).compactMap { month, entry in
                share(entry).map { (label: month.label, share: $0) }
            }
        guard judged.count > 1 else {
            return "只有一个月份有可判断记录，暂不能比较各月"
                + "\(subject)；缺月不等于那个月没有相应信号。"
        }
        let highest = judged.map(\.share).max() ?? 0
        let lowest = judged.map(\.share).min() ?? 0
        if fmt(highest - lowest) == "0" {
            return "各月\(subject)相同（约占 \(fmt(highest))%）。"
        }
        let highestLabels = judged.filter { $0.share == highest }
            .map(\.label).joined(separator: "、")
        let lowestLabels = judged.filter { $0.share == lowest }
            .map(\.label).joined(separator: "、")
        return "\(subject)最高的是\(highestLabels)"
            + "（约占 \(fmt(highest))%）、最低的是\(lowestLabels)"
            + "（约占 \(fmt(lowest))%），相差约 "
            + "\(fmt(highest - lowest)) 个百分点。"
    }

    private static func fmt(_ value: Double) -> String {
        String(format: "%.0f", value)
    }

    private static func tailLines(outsideWindow: Int) -> [String] {
        guard outsideWindow > 0 else { return [] }
        return ["另有 \(outsideWindow) 条逐日结论不在近 "
            + "\(windowDays) 个完整日窗口内（含今天），未计入。"]
    }
}
