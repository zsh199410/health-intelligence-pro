import Foundation

/// Build 126 线B：压力页深化十一期（负荷时段 + 恢复时段）。
///
/// 与十期年度的区别：不再拉长时间，而是看逐日结论落在
/// 一天里的哪个时段（晨 6–12 时、午 12–18 时、晚
/// 18–24 时、夜 0–6 时，与全景十一期同时段口径），
/// 窗口为近 90 个完整日，今天还没过完不进窗口。
///
/// 重要诚实口径：当前逐日结论（RecoveryHistory.Day）的
/// 日期锚定在当日零点，结论本身是整天三项信号的构成，
/// 并不带实际测量时刻。这类零点锚定的逐日结论一律
/// 单列为「只有日期、无时刻信息」并排除在时段分布
/// 之外，绝不算作夜间负荷或夜间恢复；只有带真实时刻
/// 的逐日结论才进时段统计。因此当前页面多半会如实
/// 显示暂不能判断时段分布，同时给出这段时间整天的
/// 偏负荷 / 恢复构成——这不等于没有负荷或没有恢复，
/// 更不等于夜间测的。将来若逐日结论带上真实时刻，
/// 本逻辑可直接给出真实时段分布。同日多条结论只取
/// 最晚一条带时刻的，避免同一天重复计数；同日既有
/// 锚点又有带时刻结论时以带时刻的为准。
///
/// 口径不变：只数逐日一致性结论的天数，不生成压力分
/// 或恢复分；可判断日 = 偏负荷+偏轻松+不一致+平常
/// 范围，依据不足与无记录不进分母；时段差只描述
/// 信号构成，不证明身体变化；某时段没记录不等于
/// 那个时段没有负荷或没有恢复，更不是诊断。
public enum StressDeepeningPhase11 {

    /// 统计窗口：近 90 个完整日（算到昨日）。
    public static let windowDays = 90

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

        /// 按本地小时归时段；零点整的日期锚点不在此判定，
        /// 由调用方先行单列排除。
        static func of(hour: Int) -> Daypart {
            switch hour {
            case 6..<12: return .morning
            case 12..<18: return .afternoon
            case 18..<24: return .evening
            default: return .night
            }
        }
    }

    // MARK: - 负荷时段

    public struct StrainDaypart: Equatable, Sendable {
        public let daypart: Daypart
        public let strainDays: Int
        public let judgedDays: Int
        public var strainSharePercent: Double? {
            judgedDays > 0
                ? Double(strainDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct StrainDaypartCalendar: Equatable, Sendable {
        /// 固定顺序：晨、午、晚、夜。
        public let dayparts: [StrainDaypart]
        /// 窗口内带真实时刻、已进时段统计的天数。
        public let timestampedDays: Int
        /// 窗口内只有日期锚点、无时刻信息的天数（已排除）。
        public let dayAnchoredDays: Int
        /// 锚点天里可判断与偏负荷的天数（只能看整天构成）。
        public let anchoredJudgedDays: Int
        public let anchoredStrainDays: Int
        /// 窗口外的结论条数（早于窗口、今天与未来，已排除）。
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = dayparts.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal + anchoredJudgedDays > 0 else {
                return ["负荷时段：近 \(windowDays) 个完整日里还没有"
                    + "可判断的逐日结论；没有记录不等于没有负荷。"]
                    + tailLines(dayAnchoredDays: dayAnchoredDays,
                                outsideWindow: outsideWindow)
            }
            var lines: [String] = []
            if judgedTotal == 0 {
                lines.append("负荷时段：近 \(windowDays) 个完整日里"
                    + "逐日结论都只有日期、没有时刻信息，"
                    + "暂不能判断偏负荷落在哪个时段；"
                    + "这不等于没有负荷，更不等于夜间负荷。")
                lines.append("这段时间整天构成：可判断 "
                    + "\(anchoredJudgedDays) 天、偏负荷 "
                    + "\(anchoredStrainDays) 天（约占 "
                    + "\(fmt(share(anchoredStrainDays, anchoredJudgedDays)))%），"
                    + "只能看整天构成，不能拆到晨午晚夜。")
            } else {
                lines.append("负荷时段（近 \(windowDays) 个完整日里"
                    + "带时刻的逐日结论逐时段偏负荷占可判断日，"
                    + "不是压力分）：")
            }
            for part in dayparts {
                if let share = part.strainSharePercent {
                    lines.append("\(part.daypart.label)：偏负荷 "
                        + "\(part.strainDays) 天（可判断 "
                        + "\(part.judgedDays) 天，约占 \(fmt(share))%）。")
                } else if judgedTotal == 0 {
                    lines.append("\(part.daypart.label)：暂无带时刻的"
                        + "逐日结论，暂不能判断该时段偏负荷占比"
                        + "（逐日结论无时刻信息，不算夜间）。")
                } else {
                    lines.append("\(part.daypart.label)：暂无可判断的"
                        + "带时刻逐日结论（没记录不等于该时段"
                        + "没有负荷）。")
                }
            }
            if judgedTotal > 0 {
                let strainTotal = dayparts.reduce(0) { $0 + $1.strainDays }
                if strainTotal > 0,
                   let top = dayparts.max(by: {
                       $0.strainDays < $1.strainDays }) {
                    lines.append("带时刻的偏负荷天数最多落在"
                        + "\(top.daypart.label)（\(top.strainDays) 天）。")
                }
                let missing = dayparts.filter { $0.judgedDays == 0 }
                    .map(\.daypart.label)
                if !missing.isEmpty {
                    lines.append("\(missing.joined(separator: "、"))"
                        + "暂无可判断记录，缺段不等于该时段"
                        + "没有负荷。")
                }
            }
            lines.append("依据不足与无记录日不进分母；时段差只描述"
                + "信号构成，不证明身体变化，没有记录不等于"
                + "没有负荷。")
            lines += tailLines(dayAnchoredDays: dayAnchoredDays,
                               outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func strainDaypartCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> StrainDaypartCalendar {
        let scan = scanDays(days: days, now: now, calendar: calendar)
        return StrainDaypartCalendar(
            dayparts: Daypart.allCases.map { part in
                StrainDaypart(daypart: part,
                              strainDays: scan.counts[part]?.strain ?? 0,
                              judgedDays: scan.counts[part]?.judged ?? 0)
            },
            timestampedDays: scan.timestampedDays,
            dayAnchoredDays: scan.dayAnchoredDays,
            anchoredJudgedDays: scan.anchored.judged,
            anchoredStrainDays: scan.anchored.strain,
            outsideWindow: scan.outsideWindow)
    }

    // MARK: - 恢复时段

    public struct RecoveryDaypart: Equatable, Sendable {
        public let daypart: Daypart
        /// 恢复日 = 信号一致偏轻松的天数。
        public let easeDays: Int
        public let strainDays: Int
        public let judgedDays: Int
        public var easeSharePercent: Double? {
            judgedDays > 0
                ? Double(easeDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct RecoveryDaypartCalendar: Equatable, Sendable {
        /// 固定顺序：晨、午、晚、夜。
        public let dayparts: [RecoveryDaypart]
        /// 窗口内带真实时刻、已进时段统计的天数。
        public let timestampedDays: Int
        /// 窗口内只有日期锚点、无时刻信息的天数（已排除）。
        public let dayAnchoredDays: Int
        /// 锚点天里可判断与恢复的天数（只能看整天构成）。
        public let anchoredJudgedDays: Int
        public let anchoredEaseDays: Int
        /// 窗口外的结论条数（早于窗口、今天与未来，已排除）。
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = dayparts.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal + anchoredJudgedDays > 0 else {
                return ["恢复时段：近 \(windowDays) 个完整日里还没有"
                    + "可判断的逐日结论；没有记录不等于没有恢复。"]
                    + tailLines(dayAnchoredDays: dayAnchoredDays,
                                outsideWindow: outsideWindow)
            }
            var lines: [String] = []
            if judgedTotal == 0 {
                lines.append("恢复时段：近 \(windowDays) 个完整日里"
                    + "逐日结论都只有日期、没有时刻信息，"
                    + "暂不能判断恢复落在哪个时段；"
                    + "这不等于没有恢复，更不等于夜间恢复。")
                lines.append("这段时间整天构成：可判断 "
                    + "\(anchoredJudgedDays) 天、恢复 "
                    + "\(anchoredEaseDays) 天（约占 "
                    + "\(fmt(share(anchoredEaseDays, anchoredJudgedDays)))%），"
                    + "只能看整天构成，不能拆到晨午晚夜。")
            } else {
                lines.append("恢复时段（近 \(windowDays) 个完整日里"
                    + "带时刻的逐日结论逐时段恢复日占可判断日，"
                    + "恢复日指信号一致偏轻松，不是恢复分）：")
            }
            for part in dayparts {
                if let share = part.easeSharePercent {
                    lines.append("\(part.daypart.label)：恢复 "
                        + "\(part.easeDays) 天、偏负荷 "
                        + "\(part.strainDays) 天（可判断 "
                        + "\(part.judgedDays) 天，恢复约占 "
                        + "\(fmt(share))%）。")
                } else if judgedTotal == 0 {
                    lines.append("\(part.daypart.label)：暂无带时刻的"
                        + "逐日结论，暂不能判断该时段恢复占比"
                        + "（逐日结论无时刻信息，不算夜间）。")
                } else {
                    lines.append("\(part.daypart.label)：暂无可判断的"
                        + "带时刻逐日结论（没记录不等于该时段"
                        + "没有恢复）。")
                }
            }
            if judgedTotal > 0 {
                let easeTotal = dayparts.reduce(0) { $0 + $1.easeDays }
                if easeTotal > 0,
                   let top = dayparts.max(by: {
                       $0.easeDays < $1.easeDays }) {
                    lines.append("带时刻的恢复天数最多落在"
                        + "\(top.daypart.label)（\(top.easeDays) 天）。")
                }
                let missing = dayparts.filter { $0.judgedDays == 0 }
                    .map(\.daypart.label)
                if !missing.isEmpty {
                    lines.append("\(missing.joined(separator: "、"))"
                        + "暂无可判断记录，缺段不等于该时段"
                        + "没有恢复。")
                }
            }
            lines.append("没有记录或依据不足的日子不算恢复日，"
                + "也不等于没有恢复；时段差只描述信号构成，"
                + "不代表身体状态好坏。")
            lines += tailLines(dayAnchoredDays: dayAnchoredDays,
                               outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func recoveryDaypartCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> RecoveryDaypartCalendar {
        let scan = scanDays(days: days, now: now, calendar: calendar)
        return RecoveryDaypartCalendar(
            dayparts: Daypart.allCases.map { part in
                RecoveryDaypart(daypart: part,
                                easeDays: scan.counts[part]?.ease ?? 0,
                                strainDays: scan.counts[part]?.strain ?? 0,
                                judgedDays: scan.counts[part]?.judged ?? 0)
            },
            timestampedDays: scan.timestampedDays,
            dayAnchoredDays: scan.dayAnchoredDays,
            anchoredJudgedDays: scan.anchored.judged,
            anchoredEaseDays: scan.anchored.ease,
            outsideWindow: scan.outsideWindow)
    }

    // MARK: - 内部计算

    private struct Counts {
        var strain = 0
        var ease = 0
        var judged = 0

        mutating func add(_ verdict: RecoveryComposition.Verdict?) {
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
                break
            }
        }
    }

    private struct Scan {
        let counts: [Daypart: Counts]
        let timestampedDays: Int
        let dayAnchoredDays: Int
        let anchored: Counts
        let outsideWindow: Int
    }

    /// 扫一遍逐日结论：窗口为近 90 个完整日
    /// [今日-90 天, 今日)，今天、未来与窗口外单列；
    /// 同日多条只取最晚一条带时刻的，同日既有锚点
    /// 又有带时刻结论时以带时刻的为准；只有零点锚点
    /// 的日子单列为无时刻信息，不进时段、绝不算夜间。
    private static func scanDays(days: [RecoveryHistory.Day], now: Date,
                                 calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        var outside = 0
        var anchoredByDay: [Date: RecoveryHistory.Day] = [:]
        var timestampedByDay: [Date: RecoveryHistory.Day] = [:]
        for entry in days {
            let day = calendar.startOfDay(for: entry.date)
            guard day >= windowStart && day < today else {
                outside += 1
                continue
            }
            if entry.date == day {
                anchoredByDay[day] = entry
            } else if let existing = timestampedByDay[day] {
                if entry.date >= existing.date {
                    timestampedByDay[day] = entry
                }
            } else {
                timestampedByDay[day] = entry
            }
        }
        var counts: [Daypart: Counts] = [:]
        for entry in timestampedByDay.values {
            let hour = calendar.component(.hour, from: entry.date)
            counts[Daypart.of(hour: hour), default: Counts()]
                .add(entry.verdict)
        }
        var anchored = Counts()
        var anchoredDays = 0
        for (day, entry) in anchoredByDay
        where timestampedByDay[day] == nil {
            anchoredDays += 1
            anchored.add(entry.verdict)
        }
        return Scan(counts: counts,
                    timestampedDays: timestampedByDay.count,
                    dayAnchoredDays: anchoredDays,
                    anchored: anchored,
                    outsideWindow: outside)
    }

    private static func share(_ numerator: Int,
                              _ denominator: Int) -> Double {
        denominator > 0
            ? Double(numerator) / Double(denominator) * 100 : 0
    }

    private static func fmt(_ value: Double) -> String {
        String(format: "%.0f", value)
    }

    private static func tailLines(dayAnchoredDays: Int,
                                  outsideWindow: Int) -> [String] {
        var lines: [String] = []
        if dayAnchoredDays > 0 {
            lines.append("另有 \(dayAnchoredDays) 天逐日结论只有"
                + "日期、没有时刻信息，已排除在时段分布外。")
        }
        if outsideWindow > 0 {
            lines.append("另有 \(outsideWindow) 条逐日结论不在近 "
                + "\(windowDays) 个完整日窗口内（含今天），未计入。")
        }
        return lines
    }
}
