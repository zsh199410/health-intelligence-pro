import Foundation

/// Build 136 线B：压力页深化十三期（负荷星期几 +
/// 恢复星期几）。窗口为近 90 个完整日，今天还没
/// 过完不进窗口；按周一至周日逐天分开看，只按
/// 星期几分，法定节假日与调休不识别，假期落在
/// 哪天仍按那个星期几算，文案明示。
///
/// 与十二期工作日周末的区别：本期不再把周一至
/// 周五、周六周日各并成一边，而是七天逐天列，
/// 窗口内各星期出现的天数不同，占比各自以该
/// 星期可判断日为分母，不直接比偏负荷或恢复
/// 天数多少。零点锚定的逐日结论归日日期明确，
/// 按该日是星期几正常计入，不排除、也不需要带
/// 真实时刻；同日多条结论只取最晚一条，避免
/// 同一天重复计数。
///
/// 口径不变：只数逐日一致性结论的天数，不生成
/// 压力分或恢复分；可判断日 = 偏负荷+偏轻松+
/// 不一致+平常范围，依据不足与无记录不进分母。
/// 星期之间差只描述信号构成，并可能与作息、
/// 活动量和佩戴有关，不证明身体变化、不判断
/// 哪天更好；某星期没记录不等于那几天没有负荷
/// 或没有恢复，更不是诊断。记录少的星期占比
/// 易被单日结论左右，文案明示。
public enum StressDeepeningPhase13 {

    /// 统计窗口：近 90 个完整日（算到昨日）。
    public static let windowDays = 90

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

        /// 按本地星期归类（Calendar weekday：周日为 1）。
        static func of(date: Date, calendar: Calendar) -> Weekday {
            switch calendar.component(.weekday, from: date) {
            case 2: return .monday
            case 3: return .tuesday
            case 4: return .wednesday
            case 5: return .thursday
            case 6: return .friday
            case 7: return .saturday
            default: return .sunday
            }
        }
    }

    // MARK: - 负荷星期几

    public struct StrainWeekday: Equatable, Sendable {
        public let weekday: Weekday
        /// 窗口内该星期出现的天数（各星期天数不同）。
        public let daysInWindow: Int
        /// 该星期有逐日结论的天数（同日多条只算一天）。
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

    public struct StrainWeekdayCalendar: Equatable, Sendable {
        /// 固定顺序：周一至周日。
        public let weekdays: [StrainWeekday]
        /// 窗口外结论条数（早于窗口、今天与未来，已排除）。
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = weekdays.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["负荷星期几：近 \(windowDays) 个完整日里"
                    + "还没有可判断的逐日结论，暂不能判断各星期"
                    + "偏负荷占比；没有记录不等于没有负荷。"]
                    + tailLines(outsideWindow: outsideWindow)
            }
            var lines = ["负荷星期几（近 \(windowDays) 个完整日，"
                + "逐星期偏负荷占该星期可判断日，不是压力分；"
                + "只按星期几分，节假日与调休不识别）："]
            for day in weekdays {
                if let share = day.strainSharePercent {
                    lines.append("\(day.weekday.label)：偏负荷 "
                        + "\(day.strainDays) 天（可判断 "
                        + "\(day.judgedDays) 天，约占 \(fmt(share))%；"
                        + "窗口内该星期 \(day.daysInWindow) 天）。")
                } else {
                    lines.append("\(day.weekday.label)：暂无可判断的"
                        + "逐日结论，暂不能判断偏负荷占比"
                        + "（没记录不等于那几天没有负荷）。")
                }
            }
            lines.append(comparisonLine(
                weekdays: weekdays,
                share: { $0.strainSharePercent },
                subject: "偏负荷占比"))
            lines.append("依据不足与无记录日不进分母；各星期天数"
                + "不同，已按各自可判断日算占比，记录少的星期"
                + "占比易被单日结论左右。差只描述信号构成，"
                + "可能与作息、活动量和佩戴有关，不证明身体变化，"
                + "也不判断哪天更好。")
            lines += tailLines(outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func strainWeekdayCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> StrainWeekdayCalendar {
        let scan = scanDays(days: days, now: now, calendar: calendar)
        return StrainWeekdayCalendar(
            weekdays: Weekday.allCases.map { day in
                let counts = scan.counts[day] ?? Counts()
                return StrainWeekday(
                    weekday: day,
                    daysInWindow: scan.daysInWindow[day] ?? 0,
                    conclusionDays: counts.conclusionDays,
                    strainDays: counts.strain,
                    judgedDays: counts.judged,
                    unjudgedDays: counts.unjudged)
            },
            outsideWindow: scan.outsideWindow)
    }

    // MARK: - 恢复星期几

    public struct RecoveryWeekday: Equatable, Sendable {
        public let weekday: Weekday
        /// 窗口内该星期出现的天数（各星期天数不同）。
        public let daysInWindow: Int
        /// 该星期有逐日结论的天数（同日多条只算一天）。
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

    public struct RecoveryWeekdayCalendar: Equatable, Sendable {
        /// 固定顺序：周一至周日。
        public let weekdays: [RecoveryWeekday]
        /// 窗口外结论条数（早于窗口、今天与未来，已排除）。
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = weekdays.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["恢复星期几：近 \(windowDays) 个完整日里"
                    + "还没有可判断的逐日结论，暂不能判断各星期"
                    + "恢复占比；没有记录不等于没有恢复。"]
                    + tailLines(outsideWindow: outsideWindow)
            }
            var lines = ["恢复星期几（近 \(windowDays) 个完整日，"
                + "逐星期恢复日占该星期可判断日，恢复日指信号"
                + "一致偏轻松，不是恢复分；只按星期几分，"
                + "节假日与调休不识别）："]
            for day in weekdays {
                if let share = day.easeSharePercent {
                    lines.append("\(day.weekday.label)：恢复 "
                        + "\(day.easeDays) 天、偏负荷 "
                        + "\(day.strainDays) 天（可判断 "
                        + "\(day.judgedDays) 天，恢复约占 "
                        + "\(fmt(share))%；窗口内该星期 "
                        + "\(day.daysInWindow) 天）。")
                } else {
                    lines.append("\(day.weekday.label)：暂无可判断的"
                        + "逐日结论，暂不能判断恢复占比"
                        + "（没记录不等于那几天没有恢复）。")
                }
            }
            lines.append(comparisonLine(
                weekdays: weekdays,
                share: { $0.easeSharePercent },
                subject: "恢复占比"))
            lines.append("没有记录或依据不足的日子不算恢复日，"
                + "也不等于没有恢复；差只描述信号构成，"
                + "不代表身体状态好坏。")
            lines += tailLines(outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func recoveryWeekdayCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> RecoveryWeekdayCalendar {
        let scan = scanDays(days: days, now: now, calendar: calendar)
        return RecoveryWeekdayCalendar(
            weekdays: Weekday.allCases.map { day in
                let counts = scan.counts[day] ?? Counts()
                return RecoveryWeekday(
                    weekday: day,
                    daysInWindow: scan.daysInWindow[day] ?? 0,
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
        let counts: [Weekday: Counts]
        let daysInWindow: [Weekday: Int]
        let outsideWindow: Int
    }

    /// 扫一遍逐日结论：窗口为近 90 个完整日
    /// [今日-90 天, 今日)，今天、未来与窗口外单列；
    /// 同日多条只取最晚一条。零点锚点归日明确，
    /// 按该日星期几正常计入。
    private static func scanDays(days: [RecoveryHistory.Day], now: Date,
                                 calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        var daysInWindow: [Weekday: Int] = [:]
        for offset in 0..<windowDays {
            guard let day = calendar.date(byAdding: .day,
                                          value: offset,
                                          to: windowStart) else { continue }
            daysInWindow[Weekday.of(date: day, calendar: calendar),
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
        var counts: [Weekday: Counts] = [:]
        for (day, entry) in latestByDay {
            counts[Weekday.of(date: day, calendar: calendar),
                   default: Counts()].add(entry.verdict)
        }
        return Scan(counts: counts, daysInWindow: daysInWindow,
                    outsideWindow: outside)
    }

    /// 最高/最低星期并列按周一至周日顺序列全，相差用
    /// 未四舍五入占比之差；只有一个星期可判断时不比较。
    private static func comparisonLine<T>(
        weekdays: [T], share: (T) -> Double?, subject: String
    ) -> String {
        let judged: [(label: String, share: Double)] =
            zip(Weekday.allCases, weekdays).compactMap { day, entry in
                share(entry).map { (label: day.label, share: $0) }
            }
        guard judged.count > 1 else {
            return "只有一个星期有可判断记录，暂不能比较各星期"
                + "\(subject)；缺天不等于那几天没有相应信号。"
        }
        let highest = judged.map(\.share).max() ?? 0
        let lowest = judged.map(\.share).min() ?? 0
        if fmt(highest - lowest) == "0" {
            return "各星期\(subject)相同（约占 \(fmt(highest))%）。"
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
