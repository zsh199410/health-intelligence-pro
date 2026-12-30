import Foundation

/// Build 131 线B：压力页深化十二期（负荷工作日周末 +
/// 恢复工作日周末）。窗口为近 90 个完整日，今天还没
/// 过完不进窗口；周一至周五为工作日，周六、周日为
/// 周末，只按星期几分，法定节假日与调休不识别，假期
/// 落在周一至周五仍算工作日，文案明示。
///
/// 与十一期时段的区别：本期只看逐日结论落在哪个
/// 日期，零点锚定的逐日结论归日日期明确，按该日是
/// 工作日还是周末正常计入，不排除、也不需要带真实
/// 时刻；同日多条结论只取最晚一条，避免同一天重复
/// 计数。两边天数不同，占比各自以该边可判断日为
/// 分母，不直接比偏负荷或恢复天数多少。
///
/// 口径不变：只数逐日一致性结论的天数，不生成压力分
/// 或恢复分；可判断日 = 偏负荷+偏轻松+不一致+平常
/// 范围，依据不足与无记录不进分母。工作日与周末差
/// 只描述信号构成，并可能与作息、活动量和佩戴有关，
/// 不证明身体变化、不判断哪边更好；某边没记录不等于
/// 那几天没有负荷或没有恢复，更不是诊断。
public enum StressDeepeningPhase12 {

    /// 统计窗口：近 90 个完整日（算到昨日）。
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

        public var shortLabel: String {
            switch self {
            case .weekday: return "工作日"
            case .weekend: return "周末"
            }
        }

        /// 按本地星期归类；显式判定周六、周日，不依赖
        /// locale 的周末定义。
        static func of(date: Date, calendar: Calendar) -> DayKind {
            let weekday = calendar.component(.weekday, from: date)
            return (weekday == 1 || weekday == 7) ? .weekend : .weekday
        }
    }

    // MARK: - 负荷工作日周末

    public struct StrainDayKind: Equatable, Sendable {
        public let dayKind: DayKind
        /// 窗口内该边日历天数（两边天数不同）。
        public let daysInWindow: Int
        /// 该边有逐日结论的天数（同日多条只算一天）。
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

    public struct StrainDayKindCalendar: Equatable, Sendable {
        /// 固定顺序：工作日、周末。
        public let dayKinds: [StrainDayKind]
        /// 窗口外结论条数（早于窗口、今天与未来，已排除）。
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = dayKinds.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["负荷工作日周末：近 \(windowDays) 个完整日里"
                    + "还没有可判断的逐日结论，暂不能判断工作日"
                    + "与周末偏负荷占比；没有记录不等于没有负荷。"]
                    + tailLines(outsideWindow: outsideWindow)
            }
            var lines = ["负荷工作日周末（近 \(windowDays) 个完整日，"
                + "逐边偏负荷占该边可判断日，不是压力分；"
                + "只按星期几分，节假日与调休不识别）："]
            for side in dayKinds {
                if let share = side.strainSharePercent {
                    lines.append("\(side.dayKind.label)：偏负荷 "
                        + "\(side.strainDays) 天（可判断 "
                        + "\(side.judgedDays) 天，约占 \(fmt(share))%；"
                        + "窗口内该边 \(side.daysInWindow) 天）。")
                } else {
                    lines.append("\(side.dayKind.label)：暂无可判断的"
                        + "逐日结论，暂不能判断偏负荷占比"
                        + "（没记录不等于那几天没有负荷）。")
                }
            }
            lines.append(comparisonLine(
                dayKinds: dayKinds,
                share: { $0.strainSharePercent },
                subject: "偏负荷占比"))
            lines.append("依据不足与无记录日不进分母；两边天数不同，"
                + "已按各自可判断日算占比。差只描述信号构成，"
                + "可能与作息、活动量和佩戴有关，不证明身体变化，"
                + "也不判断哪边更好。")
            lines += tailLines(outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func strainDayKindCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> StrainDayKindCalendar {
        let scan = scanDays(days: days, now: now, calendar: calendar)
        return StrainDayKindCalendar(
            dayKinds: DayKind.allCases.map { kind in
                let counts = scan.counts[kind] ?? Counts()
                return StrainDayKind(
                    dayKind: kind,
                    daysInWindow: scan.daysInWindow[kind] ?? 0,
                    conclusionDays: counts.conclusionDays,
                    strainDays: counts.strain,
                    judgedDays: counts.judged,
                    unjudgedDays: counts.unjudged)
            },
            outsideWindow: scan.outsideWindow)
    }

    // MARK: - 恢复工作日周末

    public struct RecoveryDayKind: Equatable, Sendable {
        public let dayKind: DayKind
        /// 窗口内该边日历天数（两边天数不同）。
        public let daysInWindow: Int
        /// 该边有逐日结论的天数（同日多条只算一天）。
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

    public struct RecoveryDayKindCalendar: Equatable, Sendable {
        /// 固定顺序：工作日、周末。
        public let dayKinds: [RecoveryDayKind]
        /// 窗口外结论条数（早于窗口、今天与未来，已排除）。
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = dayKinds.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["恢复工作日周末：近 \(windowDays) 个完整日里"
                    + "还没有可判断的逐日结论，暂不能判断工作日"
                    + "与周末恢复占比；没有记录不等于没有恢复。"]
                    + tailLines(outsideWindow: outsideWindow)
            }
            var lines = ["恢复工作日周末（近 \(windowDays) 个完整日，"
                + "逐边恢复日占该边可判断日，恢复日指信号一致"
                + "偏轻松，不是恢复分；只按星期几分，节假日与"
                + "调休不识别）："]
            for side in dayKinds {
                if let share = side.easeSharePercent {
                    lines.append("\(side.dayKind.label)：恢复 "
                        + "\(side.easeDays) 天、偏负荷 "
                        + "\(side.strainDays) 天（可判断 "
                        + "\(side.judgedDays) 天，恢复约占 "
                        + "\(fmt(share))%；窗口内该边 "
                        + "\(side.daysInWindow) 天）。")
                } else {
                    lines.append("\(side.dayKind.label)：暂无可判断的"
                        + "逐日结论，暂不能判断恢复占比"
                        + "（没记录不等于那几天没有恢复）。")
                }
            }
            lines.append(comparisonLine(
                dayKinds: dayKinds,
                share: { $0.easeSharePercent },
                subject: "恢复占比"))
            lines.append("没有记录或依据不足的日子不算恢复日，"
                + "也不等于没有恢复；差只描述信号构成，"
                + "不代表身体状态好坏。")
            lines += tailLines(outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func recoveryDayKindCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> RecoveryDayKindCalendar {
        let scan = scanDays(days: days, now: now, calendar: calendar)
        return RecoveryDayKindCalendar(
            dayKinds: DayKind.allCases.map { kind in
                let counts = scan.counts[kind] ?? Counts()
                return RecoveryDayKind(
                    dayKind: kind,
                    daysInWindow: scan.daysInWindow[kind] ?? 0,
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
        let counts: [DayKind: Counts]
        let daysInWindow: [DayKind: Int]
        let outsideWindow: Int
    }

    /// 扫一遍逐日结论：窗口为近 90 个完整日
    /// [今日-90 天, 今日)，今天、未来与窗口外单列；
    /// 同日多条只取最晚一条。零点锚点归日明确，
    /// 按该日工作日/周末正常计入。
    private static func scanDays(days: [RecoveryHistory.Day], now: Date,
                                 calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        var daysInWindow: [DayKind: Int] = [:]
        for offset in 0..<windowDays {
            guard let day = calendar.date(byAdding: .day,
                                          value: offset,
                                          to: windowStart) else { continue }
            daysInWindow[DayKind.of(date: day, calendar: calendar),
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
        var counts: [DayKind: Counts] = [:]
        for (day, entry) in latestByDay {
            counts[DayKind.of(date: day, calendar: calendar),
                   default: Counts()].add(entry.verdict)
        }
        return Scan(counts: counts, daysInWindow: daysInWindow,
                    outsideWindow: outside)
    }

    private static func comparisonLine<T>(
        dayKinds: [T], share: (T) -> Double?, subject: String
    ) -> String {
        guard dayKinds.count == 2,
              let weekday = share(dayKinds[0]),
              let weekend = share(dayKinds[1]) else {
            return "只有一边有可判断记录，暂不能比较工作日与周末"
                + "\(subject)；缺边不等于那几天没有相应信号。"
        }
        let difference = abs(weekday - weekend)
        if fmt(difference) == "0" {
            return "工作日与周末\(subject)相同（约占 \(fmt(weekday))%）。"
        }
        let higher = weekday > weekend ? "工作日" : "周末"
        return "\(higher)\(subject)高约 \(fmt(difference)) 个百分点"
            + "（工作日约占 \(fmt(weekday))%、周末约占 "
            + "\(fmt(weekend))%）。"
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
