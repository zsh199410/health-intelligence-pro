import Foundation

/// Build 116 线B：压力页深化九期（负荷季度 + 恢复季度）。
///
/// 与八期月历的区别：八期逐月看 6 个完整自然月 + 本月至今；
/// 这里逐季看 3 个完整自然季度 + 本季至今，并拆季内三个月，
/// 负荷看偏负荷占可判断日的逐季走向，恢复看恢复日占比、
/// 没有恢复日的季度与 3 个完整季度内最长一段没有恢复日的日子。
/// 只列 3 个完整季度，是因为页面只读近 370 天逐日结论，
/// 再早的完整季度会落在读窗外、计数被低估，不硬凑。
///
/// 口径不变：只数逐日一致性结论的天数，不生成压力分或恢复分；
/// 可判断日 = 偏负荷+偏轻松+不一致+平常范围，依据不足与无记录
/// 不进分母；逐季差只描述信号构成，不证明身体变化；没有记录
/// 不等于没有负荷或没有恢复，更不是诊断。本季还没过完，单列
/// 不与整季比。
public enum StressDeepeningPhase9 {

    // MARK: - 共用季窗

    private struct QuarterWindow {
        let starts: [Date]
        let elapsedDays: [Int]
        let verdictByDay: [Date: RecoveryComposition.Verdict?]
        let futureExcluded: Int
        let outsideWindow: Int
        let today: Date
        let calendar: Calendar
    }

    private static func window(days: [RecoveryHistory.Day], now: Date,
                               calendar: Calendar) -> QuarterWindow {
        let today = calendar.startOfDay(for: now)
        let month = calendar.component(.month, from: today)
        let quarterFirstMonth = (month - 1) / 3 * 3 + 1
        let currentStart = calendar.date(from: DateComponents(
            year: calendar.component(.year, from: today),
            month: quarterFirstMonth, day: 1)) ?? today
        let starts = (0...3).compactMap {
            calendar.date(byAdding: .month, value: ($0 - 3) * 3,
                          to: currentStart)
        }
        var future = 0
        var outside = 0
        var byDay: [Date: RecoveryComposition.Verdict?] = [:]
        for day in days {
            let date = calendar.startOfDay(for: day.date)
            if date > today {
                future += 1
            } else if let first = starts.first, date < first {
                outside += 1
            } else {
                byDay[date] = day.verdict
            }
        }
        let elapsed = starts.enumerated().map { index, start -> Int in
            if index == starts.count - 1 {
                return (calendar.dateComponents(
                    [.day], from: start, to: today).day ?? 0) + 1
            }
            let next = calendar.date(byAdding: .month, value: 3, to: start)
                ?? start
            return calendar.dateComponents(
                [.day], from: start, to: next).day ?? 90
        }
        return QuarterWindow(starts: starts, elapsedDays: elapsed,
                             verdictByDay: byDay, futureExcluded: future,
                             outsideWindow: outside, today: today,
                             calendar: calendar)
    }

    private static func label(start: Date, isCurrent: Bool,
                              calendar: Calendar) -> String {
        let year = calendar.component(.year, from: start)
        let quarter = (calendar.component(.month, from: start) - 1) / 3 + 1
        let base = String(year) + "年第" + String(quarter) + "季度"
        return isCurrent ? "本季至今（" + base + "）" : base
    }

    private struct QuarterCounts {
        var strain = 0
        var ease = 0
        var judged = 0
        var strainByMonth = [0, 0, 0]
        var easeByMonth = [0, 0, 0]
    }

    private static func counts(_ window: QuarterWindow) -> [QuarterCounts] {
        window.starts.enumerated().map { index, start in
            var result = QuarterCounts()
            for offset in 0..<window.elapsedDays[index] {
                guard let date = window.calendar.date(
                    byAdding: .day, value: offset, to: start) else { continue }
                let monthIndex = min(2, max(0,
                    (window.calendar.component(.month, from: date)
                        - window.calendar.component(.month, from: start)
                        + 12) % 12))
                switch window.verdictByDay[date] ?? nil {
                case .consistentStrain:
                    result.strain += 1
                    result.judged += 1
                    result.strainByMonth[monthIndex] += 1
                case .consistentEase:
                    result.ease += 1
                    result.judged += 1
                    result.easeByMonth[monthIndex] += 1
                case .allTypical, .mixed:
                    result.judged += 1
                case .insufficient, nil:
                    break
                }
            }
            return result
        }
    }

    private static func fmt(_ value: Double) -> String {
        String(format: "%.0f", value)
    }

    /// 最近一个完整季度与上一个完整季度对照；一季约 90 天，
    /// 两边各满 30 个可判断日才对照，避免记录太少就下结论。
    private static func shareText(name: String, recentNumerator: Int,
                                  recentJudged: Int, priorNumerator: Int,
                                  priorJudged: Int) -> String {
        guard recentJudged >= 30, priorJudged >= 30 else {
            return "最近一个完整季度与上一个完整季度的可判断天数还不够"
                + "（两边各满 30 天后才对照），先不下结论。"
        }
        let prior = Double(priorNumerator) / Double(priorJudged) * 100
        let recent = Double(recentNumerator) / Double(recentJudged) * 100
        let delta = recent - prior
        let head = "最近一个完整季度\(name)约占 \(fmt(recent))%，"
            + "上一个完整季度约占 \(fmt(prior))%"
        if abs(delta) < 5 { return head + "，基本接近。" }
        return head + (delta > 0
            ? "，最近一个完整季度高约 \(fmt(delta)) 个百分点。"
            : "，最近一个完整季度低约 \(fmt(-delta)) 个百分点。")
    }

    private static func tailLines(futureExcluded: Int,
                                  outsideWindow: Int) -> [String] {
        var lines: [String] = []
        if outsideWindow > 0 {
            lines.append("更早的 \(outsideWindow) 天记录不在这 4 个季度"
                + "窗口内，未计入季度。")
        }
        if futureExcluded > 0 {
            lines.append("有 \(futureExcluded) 天记录时间在未来，未计入。")
        }
        return lines
    }

    private static func monthSplitText(_ values: [Int]) -> String {
        "季内三个月依次 \(values[0])、\(values[1])、\(values[2]) 天"
    }

    // MARK: - 负荷季度

    public struct StrainQuarter: Equatable, Sendable {
        public let label: String
        public let isCurrentQuarter: Bool
        public let elapsedDays: Int
        public let strainDays: Int
        public let judgedDays: Int
        public let strainByMonth: [Int]
        public var strainSharePercent: Double? {
            judgedDays > 0
                ? Double(strainDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct StrainQuarterlyCalendar: Equatable, Sendable {
        /// 旧→新，3 个完整季度加本季至今共 4 条。
        public let quarters: [StrainQuarter]
        public let futureExcluded: Int
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = quarters.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["负荷季度：最近 3 个完整季度和本季至今还没有可判断的"
                    + "逐日结论；没有记录不等于没有负荷。"]
                    + tailLines(futureExcluded: futureExcluded,
                                outsideWindow: outsideWindow)
            }
            var lines = ["负荷季度（3 个完整季度逐季偏负荷占可判断日，"
                + "本季至今单列，不是压力分）："]
            for quarter in quarters {
                if let share = quarter.strainSharePercent {
                    lines.append("\(quarter.label)：偏负荷 \(quarter.strainDays) 天"
                        + "（可判断 \(quarter.judgedDays)/\(quarter.elapsedDays) 天，"
                        + "约占 \(fmt(share))%，"
                        + monthSplitText(quarter.strainByMonth) + "）。")
                } else {
                    lines.append("\(quarter.label)：暂无可判断记录"
                        + "（没有记录不等于没有负荷）。")
                }
            }
            let full = Array(quarters.dropLast())
            if full.count >= 2 {
                lines.append(shareText(
                    name: "偏负荷",
                    recentNumerator: full[full.count - 1].strainDays,
                    recentJudged: full[full.count - 1].judgedDays,
                    priorNumerator: full[full.count - 2].strainDays,
                    priorJudged: full[full.count - 2].judgedDays))
            }
            lines.append("本季还没过完，单独列出不与整季比；依据不足与"
                + "无记录日不进分母；逐季差只描述信号构成，"
                + "不证明身体变化，没有记录不等于没有负荷。")
            lines += tailLines(futureExcluded: futureExcluded,
                               outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func strainQuarterlyCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> StrainQuarterlyCalendar {
        let shared = window(days: days, now: now, calendar: calendar)
        let quarterly = counts(shared)
        let quarters = shared.starts.enumerated().map { index, start in
            StrainQuarter(
                label: label(start: start,
                             isCurrent: index == shared.starts.count - 1,
                             calendar: calendar),
                isCurrentQuarter: index == shared.starts.count - 1,
                elapsedDays: shared.elapsedDays[index],
                strainDays: quarterly[index].strain,
                judgedDays: quarterly[index].judged,
                strainByMonth: quarterly[index].strainByMonth)
        }
        return StrainQuarterlyCalendar(quarters: quarters,
                                       futureExcluded: shared.futureExcluded,
                                       outsideWindow: shared.outsideWindow)
    }

    // MARK: - 恢复季度

    public struct RecoveryQuarter: Equatable, Sendable {
        public let label: String
        public let isCurrentQuarter: Bool
        public let elapsedDays: Int
        /// 恢复日 = 信号一致偏轻松的天数。
        public let easeDays: Int
        public let strainDays: Int
        public let judgedDays: Int
        public let easeByMonth: [Int]
        public var easeSharePercent: Double? {
            judgedDays > 0
                ? Double(easeDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct RecoveryQuarterlyCalendar: Equatable, Sendable {
        /// 旧→新，3 个完整季度加本季至今共 4 条。
        public let quarters: [RecoveryQuarter]
        /// 有可判断记录却没有恢复日的完整季度数；
        /// 整季无可判断记录不算没有恢复日，只算没记录。
        public let zeroEaseQuarters: Int
        /// 3 个完整季度内最长一段没有恢复日的天数（无记录、依据
        /// 不足或他态都算没有恢复日）。
        public let longestNoEaseStretchDays: Int
        /// 最近一个恢复日距今天数；窗口内没有为 nil。
        public let latestEaseAgeDays: Int?
        public let futureExcluded: Int
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = quarters.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["恢复季度：最近 3 个完整季度和本季至今还没有可判断的"
                    + "逐日结论；没有记录不等于没有恢复。"]
                    + tailLines(futureExcluded: futureExcluded,
                                outsideWindow: outsideWindow)
            }
            var lines = ["恢复季度（3 个完整季度逐季恢复日占可判断日，"
                + "恢复日指信号一致偏轻松，本季至今单列，不是恢复分）："]
            for quarter in quarters {
                if let share = quarter.easeSharePercent {
                    var line = "\(quarter.label)：恢复 \(quarter.easeDays) 天、"
                        + "偏负荷 \(quarter.strainDays) 天"
                        + "（可判断 \(quarter.judgedDays)/\(quarter.elapsedDays) 天，"
                        + "恢复约占 \(fmt(share))%，"
                        + monthSplitText(quarter.easeByMonth) + "）"
                    if !quarter.isCurrentQuarter, quarter.easeDays == 0 {
                        line += "，这个季度没有恢复日"
                    }
                    lines.append(line + "。")
                } else {
                    lines.append("\(quarter.label)：暂无可判断记录"
                        + "（没有记录不等于没有恢复）。")
                }
            }
            let full = Array(quarters.dropLast())
            if full.count >= 2 {
                lines.append(shareText(
                    name: "恢复日",
                    recentNumerator: full[full.count - 1].easeDays,
                    recentJudged: full[full.count - 1].judgedDays,
                    priorNumerator: full[full.count - 2].easeDays,
                    priorJudged: full[full.count - 2].judgedDays))
            }
            lines.append("3 个完整季度里 \(zeroEaseQuarters) 个季度"
                + "没有恢复日（整季没记录不算没有恢复日）。")
            if longestNoEaseStretchDays > 0 {
                lines.append("3 个完整季度里最长一段 "
                    + "\(longestNoEaseStretchDays) 天没有恢复日"
                    + "（没记录或依据不足的日子也算在内）。")
            }
            if let age = latestEaseAgeDays {
                lines.append(age == 0 ? "最近一个恢复日是今天。"
                    : "最近一个恢复日是 \(age) 天前。")
            } else {
                lines.append("这段时间还没有出现恢复日。")
            }
            lines.append("本季还没过完，单独列出不与整季比；没有记录或"
                + "依据不足的日子不算恢复日，也不等于没有恢复；"
                + "逐季差只描述信号构成，不代表身体状态好坏。")
            lines += tailLines(futureExcluded: futureExcluded,
                               outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func recoveryQuarterlyCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> RecoveryQuarterlyCalendar {
        let shared = window(days: days, now: now, calendar: calendar)
        let quarterly = counts(shared)
        let quarters = shared.starts.enumerated().map { index, start in
            RecoveryQuarter(
                label: label(start: start,
                             isCurrent: index == shared.starts.count - 1,
                             calendar: calendar),
                isCurrentQuarter: index == shared.starts.count - 1,
                elapsedDays: shared.elapsedDays[index],
                easeDays: quarterly[index].ease,
                strainDays: quarterly[index].strain,
                judgedDays: quarterly[index].judged,
                easeByMonth: quarterly[index].easeByMonth)
        }
        var stretch = 0
        var longest = 0
        var latestAge: Int?
        for (index, start) in shared.starts.enumerated() {
            for offset in 0..<shared.elapsedDays[index] {
                guard let date = shared.calendar.date(
                    byAdding: .day, value: offset, to: start) else { continue }
                if (shared.verdictByDay[date] ?? nil) == .consistentEase {
                    if index < 3 { stretch = 0 }
                    let age = shared.calendar.dateComponents(
                        [.day], from: date, to: shared.today).day ?? 0
                    latestAge = min(latestAge ?? age, age)
                } else if index < 3 {
                    stretch += 1
                    longest = max(longest, stretch)
                }
            }
        }
        let full = Array(quarters.dropLast())
        return RecoveryQuarterlyCalendar(
            quarters: quarters,
            zeroEaseQuarters: full.filter {
                $0.judgedDays > 0 && $0.easeDays == 0
            }.count,
            longestNoEaseStretchDays: longest,
            latestEaseAgeDays: latestAge,
            futureExcluded: shared.futureExcluded,
            outsideWindow: shared.outsideWindow)
    }
}
