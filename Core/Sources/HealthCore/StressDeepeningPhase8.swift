import Foundation

/// Build 111 线B：压力页深化八期（负荷月历 + 恢复月历）。
///
/// 与七期周历的区别：七期逐周看工作日/周末构成与恢复间隔；
/// 这里逐月看 6 个完整自然月 + 本月至今，负荷看偏负荷占可判断
/// 日的逐月走向，恢复看恢复日占比、没有恢复日的月份与 6 个
/// 完整月内最长一段没有恢复日的日子。
///
/// 口径不变：只数逐日一致性结论的天数，不生成压力分或恢复分；
/// 可判断日 = 偏负荷+偏轻松+不一致+平常范围，依据不足与无记录
/// 不进分母；逐月差只描述信号构成，不证明身体变化；没有记录
/// 不等于没有负荷或没有恢复，更不是诊断。本月还没过完，单列
/// 不与整月比。页面只读近 370 天逐日结论，覆盖这 7 个月窗口。
public enum StressDeepeningPhase8 {

    // MARK: - 共用月窗

    private struct MonthWindow {
        let starts: [Date]
        let elapsedDays: [Int]
        let verdictByDay: [Date: RecoveryComposition.Verdict?]
        let futureExcluded: Int
        let outsideWindow: Int
        let today: Date
        let calendar: Calendar
    }

    private static func window(days: [RecoveryHistory.Day], now: Date,
                               calendar: Calendar) -> MonthWindow {
        let today = calendar.startOfDay(for: now)
        let currentStart = calendar.dateInterval(of: .month, for: today)?.start
            ?? today
        let starts = (0...6).compactMap {
            calendar.date(byAdding: .month, value: $0 - 6, to: currentStart)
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
                return calendar.component(.day, from: today)
            }
            return calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        }
        return MonthWindow(starts: starts, elapsedDays: elapsed,
                           verdictByDay: byDay, futureExcluded: future,
                           outsideWindow: outside, today: today,
                           calendar: calendar)
    }

    private static func label(start: Date, isCurrent: Bool,
                              calendar: Calendar) -> String {
        let year = calendar.component(.year, from: start)
        let month = calendar.component(.month, from: start)
        let base = String(year) + "年" + String(month) + "月"
        return isCurrent ? "本月至今（" + base + "）" : base
    }

    private struct MonthCounts {
        var strain = 0
        var ease = 0
        var judged = 0
    }

    private static func counts(_ window: MonthWindow) -> [MonthCounts] {
        window.starts.enumerated().map { index, start in
            var result = MonthCounts()
            for offset in 0..<window.elapsedDays[index] {
                guard let date = window.calendar.date(
                    byAdding: .day, value: offset, to: start) else { continue }
                switch window.verdictByDay[date] ?? nil {
                case .consistentStrain:
                    result.strain += 1
                    result.judged += 1
                case .consistentEase:
                    result.ease += 1
                    result.judged += 1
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

    private static func shareText(name: String, recentNumerator: Int,
                                  recentJudged: Int, priorNumerator: Int,
                                  priorJudged: Int) -> String {
        // 三个月约 90 天，两边各满 30 个可判断日才对照，
        // 避免记录太少就下逐月构成结论。
        guard recentJudged >= 30, priorJudged >= 30 else {
            return "近 3 个完整月与此前 3 个月的可判断天数还不够"
                + "（两边各满 30 天后才对照），先不下结论。"
        }
        let prior = Double(priorNumerator) / Double(priorJudged) * 100
        let recent = Double(recentNumerator) / Double(recentJudged) * 100
        let delta = recent - prior
        let head = "近 3 个完整月\(name)约占 \(fmt(recent))%，"
            + "此前 3 个月约占 \(fmt(prior))%"
        if abs(delta) < 5 { return head + "，基本接近。" }
        return head + (delta > 0
            ? "，最近 3 个月高约 \(fmt(delta)) 个百分点。"
            : "，最近 3 个月低约 \(fmt(-delta)) 个百分点。")
    }

    private static func tailLines(futureExcluded: Int,
                                  outsideWindow: Int) -> [String] {
        var lines: [String] = []
        if outsideWindow > 0 {
            lines.append("更早的 \(outsideWindow) 天记录不在这 7 个月"
                + "窗口内，未计入月历。")
        }
        if futureExcluded > 0 {
            lines.append("有 \(futureExcluded) 天记录时间在未来，未计入。")
        }
        return lines
    }

    // MARK: - 负荷月历

    public struct StrainMonth: Equatable, Sendable {
        public let label: String
        public let isCurrentMonth: Bool
        public let elapsedDays: Int
        public let strainDays: Int
        public let judgedDays: Int
        public var strainSharePercent: Double? {
            judgedDays > 0
                ? Double(strainDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct StrainMonthlyCalendar: Equatable, Sendable {
        /// 旧→新，6 个完整月加本月至今共 7 条。
        public let months: [StrainMonth]
        public let futureExcluded: Int
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = months.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["负荷月历：最近 6 个完整月和本月至今还没有可判断的"
                    + "逐日结论；没有记录不等于没有负荷。"]
                    + tailLines(futureExcluded: futureExcluded,
                                outsideWindow: outsideWindow)
            }
            var lines = ["负荷月历（6 个完整月逐月偏负荷占可判断日，"
                + "本月至今单列，不是压力分）："]
            for month in months {
                if let share = month.strainSharePercent {
                    lines.append("\(month.label)：偏负荷 \(month.strainDays) 天"
                        + "（可判断 \(month.judgedDays)/\(month.elapsedDays) 天，"
                        + "约占 \(fmt(share))%）。")
                } else {
                    lines.append("\(month.label)：暂无可判断记录"
                        + "（没有记录不等于没有负荷）。")
                }
            }
            let full = Array(months.dropLast())
            lines.append(shareText(
                name: "偏负荷",
                recentNumerator: full.suffix(3).reduce(0) { $0 + $1.strainDays },
                recentJudged: full.suffix(3).reduce(0) { $0 + $1.judgedDays },
                priorNumerator: full.prefix(3).reduce(0) { $0 + $1.strainDays },
                priorJudged: full.prefix(3).reduce(0) { $0 + $1.judgedDays }))
            lines.append("本月还没过完，单独列出不与整月比；依据不足与"
                + "无记录日不进分母；逐月差只描述信号构成，"
                + "不证明身体变化，没有记录不等于没有负荷。")
            lines += tailLines(futureExcluded: futureExcluded,
                               outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func strainMonthlyCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> StrainMonthlyCalendar {
        let shared = window(days: days, now: now, calendar: calendar)
        let monthly = counts(shared)
        let months = shared.starts.enumerated().map { index, start in
            StrainMonth(
                label: label(start: start,
                             isCurrent: index == shared.starts.count - 1,
                             calendar: calendar),
                isCurrentMonth: index == shared.starts.count - 1,
                elapsedDays: shared.elapsedDays[index],
                strainDays: monthly[index].strain,
                judgedDays: monthly[index].judged)
        }
        return StrainMonthlyCalendar(months: months,
                                     futureExcluded: shared.futureExcluded,
                                     outsideWindow: shared.outsideWindow)
    }

    // MARK: - 恢复月历

    public struct RecoveryMonth: Equatable, Sendable {
        public let label: String
        public let isCurrentMonth: Bool
        public let elapsedDays: Int
        /// 恢复日 = 信号一致偏轻松的天数。
        public let easeDays: Int
        public let strainDays: Int
        public let judgedDays: Int
        public var easeSharePercent: Double? {
            judgedDays > 0
                ? Double(easeDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct RecoveryMonthlyCalendar: Equatable, Sendable {
        /// 旧→新，6 个完整月加本月至今共 7 条。
        public let months: [RecoveryMonth]
        /// 有可判断记录却没有恢复日的完整月数（近 3 月 / 此前 3 月）；
        /// 整月无可判断记录不算没有恢复日，只算没记录。
        public let recentZeroEaseMonths: Int
        public let priorZeroEaseMonths: Int
        /// 6 个完整月内最长一段没有恢复日的天数（无记录、依据
        /// 不足或他态都算没有恢复日）。
        public let longestNoEaseStretchDays: Int
        /// 最近一个恢复日距今天数；窗口内没有为 nil。
        public let latestEaseAgeDays: Int?
        public let futureExcluded: Int
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = months.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["恢复月历：最近 6 个完整月和本月至今还没有可判断的"
                    + "逐日结论；没有记录不等于没有恢复。"]
                    + tailLines(futureExcluded: futureExcluded,
                                outsideWindow: outsideWindow)
            }
            var lines = ["恢复月历（6 个完整月逐月恢复日占可判断日，"
                + "恢复日指信号一致偏轻松，本月至今单列，不是恢复分）："]
            for month in months {
                if let share = month.easeSharePercent {
                    var line = "\(month.label)：恢复 \(month.easeDays) 天、"
                        + "偏负荷 \(month.strainDays) 天"
                        + "（可判断 \(month.judgedDays)/\(month.elapsedDays) 天，"
                        + "恢复约占 \(fmt(share))%）"
                    if !month.isCurrentMonth, month.easeDays == 0 {
                        line += "，这个月没有恢复日"
                    }
                    lines.append(line + "。")
                } else {
                    lines.append("\(month.label)：暂无可判断记录"
                        + "（没有记录不等于没有恢复）。")
                }
            }
            let full = Array(months.dropLast())
            lines.append(shareText(
                name: "恢复日",
                recentNumerator: full.suffix(3).reduce(0) { $0 + $1.easeDays },
                recentJudged: full.suffix(3).reduce(0) { $0 + $1.judgedDays },
                priorNumerator: full.prefix(3).reduce(0) { $0 + $1.easeDays },
                priorJudged: full.prefix(3).reduce(0) { $0 + $1.judgedDays }))
            lines.append("最近 3 个完整月里 \(recentZeroEaseMonths) 个月"
                + "没有恢复日，此前 3 个月 \(priorZeroEaseMonths) 个月"
                + "（整月没记录不算没有恢复日）。")
            if longestNoEaseStretchDays > 0 {
                lines.append("6 个完整月里最长一段 "
                    + "\(longestNoEaseStretchDays) 天没有恢复日"
                    + "（没记录或依据不足的日子也算在内）。")
            }
            if let age = latestEaseAgeDays {
                lines.append(age == 0 ? "最近一个恢复日是今天。"
                    : "最近一个恢复日是 \(age) 天前。")
            } else {
                lines.append("这段时间还没有出现恢复日。")
            }
            lines.append("本月还没过完，单独列出不与整月比；没有记录或"
                + "依据不足的日子不算恢复日，也不等于没有恢复；"
                + "逐月差只描述信号构成，不代表身体状态好坏。")
            lines += tailLines(futureExcluded: futureExcluded,
                               outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func recoveryMonthlyCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> RecoveryMonthlyCalendar {
        let shared = window(days: days, now: now, calendar: calendar)
        let monthly = counts(shared)
        let months = shared.starts.enumerated().map { index, start in
            RecoveryMonth(
                label: label(start: start,
                             isCurrent: index == shared.starts.count - 1,
                             calendar: calendar),
                isCurrentMonth: index == shared.starts.count - 1,
                elapsedDays: shared.elapsedDays[index],
                easeDays: monthly[index].ease,
                strainDays: monthly[index].strain,
                judgedDays: monthly[index].judged)
        }
        var stretch = 0
        var longest = 0
        var latestAge: Int?
        for (index, start) in shared.starts.enumerated() {
            for offset in 0..<shared.elapsedDays[index] {
                guard let date = shared.calendar.date(
                    byAdding: .day, value: offset, to: start) else { continue }
                if (shared.verdictByDay[date] ?? nil) == .consistentEase {
                    if index < 6 { stretch = 0 }
                    let age = shared.calendar.dateComponents(
                        [.day], from: date, to: shared.today).day ?? 0
                    latestAge = min(latestAge ?? age, age)
                } else if index < 6 {
                    stretch += 1
                    longest = max(longest, stretch)
                }
            }
        }
        let full = Array(months.dropLast())
        func zeroEase(_ slice: ArraySlice<RecoveryMonth>) -> Int {
            slice.filter { $0.judgedDays > 0 && $0.easeDays == 0 }.count
        }
        return RecoveryMonthlyCalendar(
            months: months,
            recentZeroEaseMonths: zeroEase(full.suffix(3)),
            priorZeroEaseMonths: zeroEase(full.prefix(3)),
            longestNoEaseStretchDays: longest,
            latestEaseAgeDays: latestAge,
            futureExcluded: shared.futureExcluded,
            outsideWindow: shared.outsideWindow)
    }
}
