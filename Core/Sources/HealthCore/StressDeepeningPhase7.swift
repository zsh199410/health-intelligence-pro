import Foundation

/// Build 106 线B：压力页深化七期（负荷周历·工作日周末拆分 +
/// 恢复周历·恢复间隔）。
///
/// 与四期负荷周历、五期恢复周历的区别：那两期只逐周数偏负荷/
/// 恢复天数；这里负荷按工作日（周一至周五）与周末（周六、周日）
/// 拆开看偏负荷构成，恢复则数「没有恢复日的周」与 8 个完整周内
/// 最长一段没有恢复日的日子，看恢复是不是断档。
///
/// 口径不变：只数逐日一致性结论的天数，不生成压力分或恢复分；
/// 可判断日 = 偏负荷+偏轻松+不一致+平常范围，依据不足与无记录
/// 不进分母；工作日/周末差只描述信号构成，不证明工作或休息是
/// 原因；没有记录不等于没有负荷或没有恢复，更不是诊断。本周
/// 还没过完，单列不与整周比。页面只读近 370 天逐日结论。

// MARK: - 负荷周历（工作日 / 周末拆分，8 个完整周 + 本周至今）

public enum StrainWeekdayWeekendCalendar {

    public struct Week: Equatable, Sendable {
        public let weekStart: Date
        public let isCurrentWeek: Bool
        public let elapsedDays: Int
        public let weekdayStrainDays: Int
        public let weekdayJudgedDays: Int
        public let weekendStrainDays: Int
        public let weekendJudgedDays: Int
        public var strainDays: Int { weekdayStrainDays + weekendStrainDays }
        public var judgedDays: Int { weekdayJudgedDays + weekendJudgedDays }
    }

    public struct Result: Equatable, Sendable {
        /// 旧→新，8 个完整周加本周至今共 9 条。
        public let weeks: [Week]
        public let futureExcluded: Int

        /// 最近 4 个完整周 vs 此前 4 个完整周的工作日偏负荷占比。
        public var recentWeekdaySharePercent: Double? {
            share(weeks: Array(weeks.dropLast().suffix(4)), weekend: false)
        }
        public var priorWeekdaySharePercent: Double? {
            share(weeks: Array(weeks.dropLast().prefix(4)), weekend: false)
        }
        public var recentWeekendSharePercent: Double? {
            share(weeks: Array(weeks.dropLast().suffix(4)), weekend: true)
        }
        public var priorWeekendSharePercent: Double? {
            share(weeks: Array(weeks.dropLast().prefix(4)), weekend: true)
        }

        private func share(weeks: [Week], weekend: Bool) -> Double? {
            let strain = weeks.reduce(0) {
                $0 + (weekend ? $1.weekendStrainDays : $1.weekdayStrainDays)
            }
            let judged = weeks.reduce(0) {
                $0 + (weekend ? $1.weekendJudgedDays : $1.weekdayJudgedDays)
            }
            // 工作日四周最多 20 天、周末最多 8 天；至少一半可判断
            // 才给占比，避免一两天就下构成结论。
            let minimum = weekend ? 4 : 10
            guard judged >= minimum else { return nil }
            return Double(strain) / Double(judged) * 100
        }

        public var line: String {
            guard let current = weeks.last else {
                return "负荷周历（工作日周末拆分）：暂无逐日结论；"
                    + "没有记录不等于没有负荷。"
            }
            var text = "负荷周历（工作日与周末拆分，偏负荷占可判断日，"
                + "不是压力分）：本周至今偏负荷 \(current.strainDays) 天"
                + "（可判断 \(current.judgedDays)/\(current.elapsedDays) 天，"
                + "本周还没过完，不与整周比）"
            text += comparison(name: "工作日",
                               recent: recentWeekdaySharePercent,
                               prior: priorWeekdaySharePercent)
            text += comparison(name: "周末",
                               recent: recentWeekendSharePercent,
                               prior: priorWeekendSharePercent)
            text += "。依据不足与无记录日不进分母；工作日与周末的差"
                + "只描述信号构成，不证明工作或休息是原因，"
                + "没有记录不等于没有负荷。"
            if futureExcluded > 0 {
                text += "有 \(futureExcluded) 天记录时间在未来，未计入。"
            }
            return text
        }

        private func comparison(name: String, recent: Double?,
                                prior: Double?) -> String {
            guard let recent, let prior else {
                return "；\(name)可判断天数还不够，先不对照"
            }
            let delta = recent - prior
            let head = "；最近 4 个完整周\(name)偏负荷约占 \(fmt(recent))%，"
                + "此前 4 周约占 \(fmt(prior))%"
            if abs(delta) < 5 { return head + "，基本接近" }
            return head + (delta > 0
                ? "，最近 4 周高约 \(fmt(delta)) 个百分点"
                : "，最近 4 周低约 \(fmt(-delta)) 个百分点")
        }

        private func fmt(_ value: Double) -> String {
            String(format: "%.0f", value)
        }
    }

    /// 周一起始；未来日期不计，同日多条取最后一条。
    public static func evaluate(days: [RecoveryHistory.Day], now: Date,
                                calendar: Calendar = .current) -> Result {
        let shared = WeeklyVerdicts(days: days, now: now, calendar: calendar)
        let weeks = shared.weekStarts.enumerated().map { index, start -> Week in
            let elapsed = shared.elapsedDays[index]
            var weekdayStrain = 0, weekdayJudged = 0
            var weekendStrain = 0, weekendJudged = 0
            for dayOffset in 0..<elapsed {
                guard let date = shared.calendar.date(
                    byAdding: .day, value: dayOffset, to: start) else { continue }
                let isWeekend = dayOffset >= 5
                switch shared.verdictByDay[date] ?? nil {
                case .consistentStrain:
                    if isWeekend { weekendStrain += 1; weekendJudged += 1 }
                    else { weekdayStrain += 1; weekdayJudged += 1 }
                case .consistentEase, .allTypical, .mixed:
                    if isWeekend { weekendJudged += 1 }
                    else { weekdayJudged += 1 }
                case .insufficient, nil:
                    break
                }
            }
            return Week(weekStart: start, isCurrentWeek: index == 8,
                        elapsedDays: elapsed,
                        weekdayStrainDays: weekdayStrain,
                        weekdayJudgedDays: weekdayJudged,
                        weekendStrainDays: weekendStrain,
                        weekendJudgedDays: weekendJudged)
        }
        return Result(weeks: weeks, futureExcluded: shared.futureExcluded)
    }
}

// MARK: - 恢复周历（恢复间隔，8 个完整周 + 本周至今）

public enum RecoveryGapWeeklyCalendar {

    public struct Week: Equatable, Sendable {
        public let weekStart: Date
        public let isCurrentWeek: Bool
        public let elapsedDays: Int
        /// 恢复日 = 信号一致偏轻松的天数。
        public let easeDays: Int
        public let strainDays: Int
        public let judgedDays: Int
    }

    public struct Result: Equatable, Sendable {
        /// 旧→新，8 个完整周加本周至今共 9 条。
        public let weeks: [Week]
        /// 8 个完整周里没有恢复日的周数（近 4 周 / 此前 4 周）。
        public let recentZeroEaseWeeks: Int
        public let priorZeroEaseWeeks: Int
        /// 8 个完整周内最长一段没有恢复日的天数（无记录、依据
        /// 不足或他态都算没有恢复日；整段无恢复日为 56）。
        public let longestNoEaseStretchDays: Int
        /// 最近一个恢复日距今天数；窗口内没有为 nil。
        public let latestEaseAgeDays: Int?
        public let futureExcluded: Int

        public var line: String {
            guard let current = weeks.last else {
                return "恢复周历（恢复间隔）：暂无逐日结论；"
                    + "没有记录不等于没有恢复。"
            }
            var text = "恢复周历（恢复间隔，恢复日指信号一致偏轻松，"
                + "只数天数，不是恢复分）：本周至今恢复 \(current.easeDays) 天"
                + "（可判断 \(current.judgedDays)/\(current.elapsedDays) 天，"
                + "本周还没过完，不与整周比）；最近 4 个完整周里"
                + " \(recentZeroEaseWeeks) 周没有恢复日，此前 4 周"
                + "\(priorZeroEaseWeeks) 周"
            if longestNoEaseStretchDays > 0 {
                text += "；8 个完整周里最长一段 \(longestNoEaseStretchDays) 天"
                    + "没有恢复日"
            }
            if let age = latestEaseAgeDays {
                text += age == 0 ? "；最近一个恢复日是今天"
                    : "；最近一个恢复日是 \(age) 天前"
            } else {
                text += "；这段时间还没有出现恢复日"
            }
            text += "。没有记录或依据不足的日子不算恢复日，"
                + "也不等于没有恢复；间隔只描述信号构成，"
                + "不代表身体状态好坏。"
            if futureExcluded > 0 {
                text += "有 \(futureExcluded) 天记录时间在未来，未计入。"
            }
            return text
        }
    }

    /// 周一起始；未来日期不计，同日多条取最后一条；窗口外缺失
    /// 的日子按没有恢复日计并明示口径。
    public static func evaluate(days: [RecoveryHistory.Day], now: Date,
                                calendar: Calendar = .current) -> Result {
        let shared = WeeklyVerdicts(days: days, now: now, calendar: calendar)
        var weeks: [Week] = []
        var noEaseStretch = 0
        var longestNoEase = 0
        var latestEaseAge: Int?
        for (index, start) in shared.weekStarts.enumerated() {
            let elapsed = shared.elapsedDays[index]
            var ease = 0, strain = 0, judged = 0
            for dayOffset in 0..<elapsed {
                guard let date = shared.calendar.date(
                    byAdding: .day, value: dayOffset, to: start) else { continue }
                switch shared.verdictByDay[date] ?? nil {
                case .consistentEase:
                    ease += 1; judged += 1
                    if index < 8 { noEaseStretch = 0 }
                    let age = shared.calendar.dateComponents(
                        [.day], from: date, to: shared.today).day ?? 0
                    latestEaseAge = min(latestEaseAge ?? age, age)
                case .consistentStrain:
                    strain += 1; judged += 1
                    if index < 8 {
                        noEaseStretch += 1
                        longestNoEase = max(longestNoEase, noEaseStretch)
                    }
                case .allTypical, .mixed:
                    judged += 1
                    if index < 8 {
                        noEaseStretch += 1
                        longestNoEase = max(longestNoEase, noEaseStretch)
                    }
                case .insufficient, nil:
                    if index < 8 {
                        noEaseStretch += 1
                        longestNoEase = max(longestNoEase, noEaseStretch)
                    }
                }
            }
            weeks.append(Week(weekStart: start, isCurrentWeek: index == 8,
                              elapsedDays: elapsed, easeDays: ease,
                              strainDays: strain, judgedDays: judged))
        }
        let full = weeks.dropLast()
        return Result(
            weeks: weeks,
            recentZeroEaseWeeks: full.suffix(4).filter { $0.easeDays == 0 }.count,
            priorZeroEaseWeeks: full.prefix(4).filter { $0.easeDays == 0 }.count,
            longestNoEaseStretchDays: longestNoEase,
            latestEaseAgeDays: latestEaseAge,
            futureExcluded: shared.futureExcluded)
    }
}

// MARK: - 共用周窗

private struct WeeklyVerdicts {
    let calendar: Calendar
    let today: Date
    let weekStarts: [Date]
    let elapsedDays: [Int]
    let verdictByDay: [Date: RecoveryComposition.Verdict?]
    let futureExcluded: Int

    init(days: [RecoveryHistory.Day], now: Date, calendar: Calendar) {
        var cal = calendar
        cal.firstWeekday = 2
        self.calendar = cal
        today = cal.startOfDay(for: now)
        var future = 0
        var byDay: [Date: RecoveryComposition.Verdict?] = [:]
        for day in days {
            let date = cal.startOfDay(for: day.date)
            if date > today {
                future += 1
            } else {
                byDay[date] = day.verdict
            }
        }
        verdictByDay = byDay
        futureExcluded = future
        guard let currentStart = cal.dateInterval(of: .weekOfYear,
                                                  for: today)?.start else {
            weekStarts = []
            elapsedDays = []
            return
        }
        var starts: [Date] = []
        var elapsed: [Int] = []
        for offset in stride(from: 8, through: 0, by: -1) {
            guard let start = cal.date(byAdding: .day, value: -7 * offset,
                                       to: currentStart) else { continue }
            starts.append(start)
            elapsed.append(offset == 0
                ? (cal.dateComponents([.day], from: start, to: today).day ?? 0) + 1
                : 7)
        }
        weekStarts = starts
        elapsedDays = elapsed
    }
}
