import Foundation

/// Build 121 线B：压力页深化十期（负荷年度 + 恢复年度）。
///
/// 与九期季度的区别：九期逐季看 3 个完整自然季度 + 本季至今；
/// 这里拉长到年度尺度，只列上一个完整自然年 + 本年至今，
/// 并拆年内四季，负荷看偏负荷占可判断日的逐年构成，恢复看
/// 恢复日占比、本年至今最长一段没有恢复日的日子与最近恢复日。
/// 只列两年，是因为页面只读近 370 天逐日结论，上一年大半
/// 落在读窗外、计数会被明显低估，再早的年份不硬凑；本年
/// 还没过完，两年之间不直接比多少，汇总与逐年行均明示。
/// 最长无恢复段只算本年至今，避免上一年读窗外的空白被
/// 误读成整段没有恢复。
///
/// 口径不变：只数逐日一致性结论的天数，不生成压力分或恢复分；
/// 可判断日 = 偏负荷+偏轻松+不一致+平常范围，依据不足与无记录
/// 不进分母；逐年差只描述信号构成，不证明身体变化；没有记录
/// 不等于没有负荷或没有恢复，更不是诊断。
public enum StressDeepeningPhase10 {

    // MARK: - 共用年窗

    private struct YearWindow {
        let starts: [Date]
        let elapsedDays: [Int]
        let verdictByDay: [Date: RecoveryComposition.Verdict?]
        let futureExcluded: Int
        let outsideWindow: Int
        let today: Date
        let calendar: Calendar
    }

    private static func window(days: [RecoveryHistory.Day], now: Date,
                               calendar: Calendar) -> YearWindow {
        let today = calendar.startOfDay(for: now)
        let year = calendar.component(.year, from: today)
        let currentStart = calendar.date(from: DateComponents(
            year: year, month: 1, day: 1)) ?? today
        let previousStart = calendar.date(from: DateComponents(
            year: year - 1, month: 1, day: 1)) ?? currentStart
        let starts = [previousStart, currentStart]
        var future = 0
        var outside = 0
        var byDay: [Date: RecoveryComposition.Verdict?] = [:]
        for day in days {
            let date = calendar.startOfDay(for: day.date)
            if date > today {
                future += 1
            } else if date < previousStart {
                outside += 1
            } else {
                byDay[date] = day.verdict
            }
        }
        let previousElapsed = max(0, calendar.dateComponents(
            [.day], from: previousStart, to: currentStart).day ?? 0)
        let currentElapsed = max(0, (calendar.dateComponents(
            [.day], from: currentStart, to: today).day ?? 0) + 1)
        return YearWindow(starts: starts,
                          elapsedDays: [previousElapsed, currentElapsed],
                          verdictByDay: byDay, futureExcluded: future,
                          outsideWindow: outside, today: today,
                          calendar: calendar)
    }

    private static func label(start: Date, isCurrent: Bool,
                              calendar: Calendar) -> String {
        let year = calendar.component(.year, from: start)
        return isCurrent ? "本年至今（\(year)年）" : "\(year)年（完整年）"
    }

    private struct YearCounts {
        var strain = 0
        var ease = 0
        var judged = 0
        var strainByQuarter = [0, 0, 0, 0]
        var easeByQuarter = [0, 0, 0, 0]
    }

    private static func counts(_ window: YearWindow) -> [YearCounts] {
        window.starts.enumerated().map { index, start in
            var result = YearCounts()
            for offset in 0..<window.elapsedDays[index] {
                guard let date = window.calendar.date(
                    byAdding: .day, value: offset, to: start) else { continue }
                let quarterIndex = min(3, max(0,
                    (window.calendar.component(.month, from: date) - 1) / 3))
                switch window.verdictByDay[date] ?? nil {
                case .consistentStrain:
                    result.strain += 1
                    result.judged += 1
                    result.strainByQuarter[quarterIndex] += 1
                case .consistentEase:
                    result.ease += 1
                    result.judged += 1
                    result.easeByQuarter[quarterIndex] += 1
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

    private static func tailLines(futureExcluded: Int,
                                  outsideWindow: Int) -> [String] {
        var lines: [String] = []
        if outsideWindow > 0 {
            lines.append("更早的 \(outsideWindow) 天记录不在这两年"
                + "窗口内，未计入年度。")
        }
        if futureExcluded > 0 {
            lines.append("有 \(futureExcluded) 天记录时间在未来，未计入。")
        }
        return lines
    }

    private static func quarterSplitText(_ values: [Int]) -> String {
        "年内四季依次 \(values[0])、\(values[1])、"
            + "\(values[2])、\(values[3]) 天"
    }

    private static func windowNote(isCurrentYear: Bool) -> String {
        isCurrentYear
            ? "；本年还没过完，单独列出不与整年比"
            : "；上一年大半落在近 370 天读取窗外，会被明显低估"
    }

    // MARK: - 负荷年度

    public struct StrainYear: Equatable, Sendable {
        public let label: String
        public let isCurrentYear: Bool
        public let elapsedDays: Int
        public let strainDays: Int
        public let judgedDays: Int
        public let strainByQuarter: [Int]
        public var strainSharePercent: Double? {
            judgedDays > 0
                ? Double(strainDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct StrainAnnualCalendar: Equatable, Sendable {
        /// 旧→新，上一个完整自然年加本年至今共 2 条。
        public let years: [StrainYear]
        public let futureExcluded: Int
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = years.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["负荷年度：上一年和本年至今还没有可判断的"
                    + "逐日结论；没有记录不等于没有负荷。"]
                    + tailLines(futureExcluded: futureExcluded,
                                outsideWindow: outsideWindow)
            }
            var lines = ["负荷年度（上一年与本年至今逐年偏负荷占可判断日，"
                + "本年至今单列，不是压力分）："]
            for year in years {
                if let share = year.strainSharePercent {
                    lines.append("\(year.label)：偏负荷 \(year.strainDays) 天"
                        + "（可判断 \(year.judgedDays)/\(year.elapsedDays) 天，"
                        + "约占 \(fmt(share))%，"
                        + quarterSplitText(year.strainByQuarter) + "）"
                        + windowNote(isCurrentYear: year.isCurrentYear) + "。")
                } else {
                    lines.append("\(year.label)：暂无可判断记录"
                        + "（没有记录不等于没有负荷）"
                        + windowNote(isCurrentYear: year.isCurrentYear) + "。")
                }
            }
            lines.append("上一年大半落在近 370 天读取窗外会被明显低估，"
                + "本年还没过完，两年不直接比多少；依据不足与"
                + "无记录日不进分母；逐年差只描述信号构成，"
                + "不证明身体变化，没有记录不等于没有负荷。")
            lines += tailLines(futureExcluded: futureExcluded,
                               outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func strainAnnualCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> StrainAnnualCalendar {
        let shared = window(days: days, now: now, calendar: calendar)
        let yearly = counts(shared)
        let years = shared.starts.enumerated().map { index, start in
            StrainYear(
                label: label(start: start,
                             isCurrent: index == shared.starts.count - 1,
                             calendar: calendar),
                isCurrentYear: index == shared.starts.count - 1,
                elapsedDays: shared.elapsedDays[index],
                strainDays: yearly[index].strain,
                judgedDays: yearly[index].judged,
                strainByQuarter: yearly[index].strainByQuarter)
        }
        return StrainAnnualCalendar(years: years,
                                    futureExcluded: shared.futureExcluded,
                                    outsideWindow: shared.outsideWindow)
    }

    // MARK: - 恢复年度

    public struct RecoveryYear: Equatable, Sendable {
        public let label: String
        public let isCurrentYear: Bool
        public let elapsedDays: Int
        /// 恢复日 = 信号一致偏轻松的天数。
        public let easeDays: Int
        public let strainDays: Int
        public let judgedDays: Int
        public let easeByQuarter: [Int]
        public var easeSharePercent: Double? {
            judgedDays > 0
                ? Double(easeDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct RecoveryAnnualCalendar: Equatable, Sendable {
        /// 旧→新，上一个完整自然年加本年至今共 2 条。
        public let years: [RecoveryYear]
        /// 本年至今最长一段没有恢复日的天数（无记录、依据
        /// 不足或他态都算没有恢复日）；只算本年，避免上一年
        /// 读窗外的空白被误读成整段没有恢复。
        public let longestNoEaseStretchDays: Int
        /// 最近一个恢复日距今天数；窗口内没有为 nil。
        public let latestEaseAgeDays: Int?
        public let futureExcluded: Int
        public let outsideWindow: Int

        public var textLines: [String] {
            let judgedTotal = years.reduce(0) { $0 + $1.judgedDays }
            guard judgedTotal > 0 else {
                return ["恢复年度：上一年和本年至今还没有可判断的"
                    + "逐日结论；没有记录不等于没有恢复。"]
                    + tailLines(futureExcluded: futureExcluded,
                                outsideWindow: outsideWindow)
            }
            var lines = ["恢复年度（上一年与本年至今逐年恢复日占可判断日，"
                + "恢复日指信号一致偏轻松，本年至今单列，不是恢复分）："]
            for year in years {
                if let share = year.easeSharePercent {
                    var line = "\(year.label)：恢复 \(year.easeDays) 天、"
                        + "偏负荷 \(year.strainDays) 天"
                        + "（可判断 \(year.judgedDays)/\(year.elapsedDays) 天，"
                        + "恢复约占 \(fmt(share))%，"
                        + quarterSplitText(year.easeByQuarter) + "）"
                    if !year.isCurrentYear, year.easeDays == 0 {
                        line += "，上一年记录里没有恢复日"
                            + "（大半在读取窗外，不等于全年没有恢复）"
                    }
                    lines.append(line
                        + windowNote(isCurrentYear: year.isCurrentYear) + "。")
                } else {
                    lines.append("\(year.label)：暂无可判断记录"
                        + "（没有记录不等于没有恢复）"
                        + windowNote(isCurrentYear: year.isCurrentYear) + "。")
                }
            }
            if longestNoEaseStretchDays > 0 {
                lines.append("本年至今最长一段 "
                    + "\(longestNoEaseStretchDays) 天没有恢复日"
                    + "（没记录或依据不足的日子也算在内）。")
            }
            if let age = latestEaseAgeDays {
                lines.append(age == 0 ? "最近一个恢复日是今天。"
                    : "最近一个恢复日是 \(age) 天前。")
            } else {
                lines.append("这段时间还没有出现恢复日。")
            }
            lines.append("上一年大半落在近 370 天读取窗外会被明显低估，"
                + "本年还没过完，两年不直接比多少；没有记录或"
                + "依据不足的日子不算恢复日，也不等于没有恢复；"
                + "逐年差只描述信号构成，不代表身体状态好坏。")
            lines += tailLines(futureExcluded: futureExcluded,
                               outsideWindow: outsideWindow)
            return lines
        }
    }

    public static func recoveryAnnualCalendar(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> RecoveryAnnualCalendar {
        let shared = window(days: days, now: now, calendar: calendar)
        let yearly = counts(shared)
        let years = shared.starts.enumerated().map { index, start in
            RecoveryYear(
                label: label(start: start,
                             isCurrent: index == shared.starts.count - 1,
                             calendar: calendar),
                isCurrentYear: index == shared.starts.count - 1,
                elapsedDays: shared.elapsedDays[index],
                easeDays: yearly[index].ease,
                strainDays: yearly[index].strain,
                judgedDays: yearly[index].judged,
                easeByQuarter: yearly[index].easeByQuarter)
        }
        var stretch = 0
        var longest = 0
        var latestAge: Int?
        for (index, start) in shared.starts.enumerated() {
            let isCurrent = index == shared.starts.count - 1
            for offset in 0..<shared.elapsedDays[index] {
                guard let date = shared.calendar.date(
                    byAdding: .day, value: offset, to: start) else { continue }
                if (shared.verdictByDay[date] ?? nil) == .consistentEase {
                    if isCurrent { stretch = 0 }
                    let age = shared.calendar.dateComponents(
                        [.day], from: date, to: shared.today).day ?? 0
                    latestAge = min(latestAge ?? age, age)
                } else if isCurrent {
                    stretch += 1
                    longest = max(longest, stretch)
                }
            }
        }
        return RecoveryAnnualCalendar(
            years: years,
            longestNoEaseStretchDays: longest,
            latestEaseAgeDays: latestAge,
            futureExcluded: shared.futureExcluded,
            outsideWindow: shared.outsideWindow)
    }
}
