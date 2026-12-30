import Foundation

/// Build 96 线B：压力页深化五期（负荷季节趋势 + 恢复周历）。
///
/// 补的真实缺口：
/// - 负荷周历只看最近 8 周，看不出偏负荷是不是随季节走；
///   这里按最近五个自然季数偏负荷占可判断日的比例。
/// - 轻松日占比只给两段对照，看不出恢复日在一周里是怎么
///   分布的、连续轻松最长能到几天；这里逐周列恢复日
///   （信号一致偏轻松）与偏负荷天数，并数连续恢复日。
///
/// 口径不变：只数逐日一致性结论的天数，不生成压力分或恢复分；
/// 可判断日 = 偏负荷+偏轻松+不一致+平常范围，依据不足与无记录
/// 不进分母、单独报；没记录不等于没有负荷，偏负荷占比随季节
/// 变化也只描述信号构成，不证明季节是原因，更不是诊断。
/// 本季未过完、页面只读近 370 天逐日结论，更早季节可能只有
/// 部分记录，占比只按已读到的可判断日算并明示。

// MARK: - 负荷季节趋势（最近五个自然季）

public enum StrainSeasonalTrend {

    public struct Season: Equatable, Sendable {
        /// 如「2026年冬（12–2月）」，冬以起始的 12 月年份命名。
        public let label: String
        public let isCurrentSeason: Bool
        public let strainDays: Int
        public let easeDays: Int
        public let typicalDays: Int
        public let mixedDays: Int
        public let insufficientDays: Int
        /// 输入中该季无记录（verdict 为 nil）的天数；输入窗外
        /// 的日子不在这里冒充无记录。
        public let noRecordDays: Int
        public var judgedDays: Int {
            strainDays + easeDays + mixedDays + typicalDays
        }
        /// 偏负荷占可判断日的百分比（可判断 < 14 天为 nil，
        /// 样本太少不给占比、不参与对照）。
        public var strainSharePercent: Double? {
            judgedDays >= 14
                ? Double(strainDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct Result: Equatable, Sendable {
        /// 旧→新，去年同季到本季共五个自然季。
        public let seasons: [Season]
        public let futureExcluded: Int

        public var line: String {
            guard let current = seasons.last else {
                return "负荷季节趋势：暂无逐日结论；没有记录不等于没有负荷。"
            }
            var text = "负荷季节趋势（偏负荷占可判断日，不是压力分）：本季"
                + "偏负荷 \(current.strainDays) 天、偏轻松 \(current.easeDays) 天"
                + "（可判断 \(current.judgedDays) 天，本季还没过完）"
            if seasons.count == 5 {
                text += comparison(current: current, other: seasons[3],
                                   otherName: "上一季")
                text += comparison(current: current, other: seasons[0],
                                   otherName: "去年同季")
            }
            text += "。每季至少 14 个可判断日才比占比；依据不足与无记录日"
                + "不进分母，页面只读近 370 天，更早季节可能只有部分记录，"
                + "没有记录不等于当时没有负荷。占比随季节变化只描述信号构成，"
                + "不证明季节是原因。"
            if futureExcluded > 0 {
                text += "有 \(futureExcluded) 天记录时间在未来，未计入。"
            }
            return text
        }

        private func comparison(current: Season, other: Season,
                                otherName: String) -> String {
            guard let currentShare = current.strainSharePercent,
                  let otherShare = other.strainSharePercent else {
                return "；与\(otherName)比，可判断天数还不够（本季 "
                    + "\(current.judgedDays) 天、\(otherName) \(other.judgedDays) 天，"
                    + "各需至少 14 天），先不对照"
            }
            let delta = currentShare - otherShare
            let head = "；本季偏负荷约占 \(fmt(currentShare))%，\(otherName)约占 "
                + "\(fmt(otherShare))%"
            if abs(delta) < 5 {
                return head + "，基本接近"
            }
            return head + (delta > 0
                ? "，本季高约 \(fmt(delta)) 个百分点"
                : "，本季低约 \(fmt(-delta)) 个百分点")
        }

        private func fmt(_ value: Double) -> String {
            String(format: "%.0f", value)
        }
    }

    /// 自然季：春 3–5 月、夏 6–8 月、秋 9–11 月、冬 12–2 月
    /// （与把脉五期、心电四期同口径）。未来日期不计，同日多条
    /// 取最后一条；五季之外的旧记录不计。
    public static func evaluate(days: [RecoveryHistory.Day], now: Date,
                                calendar: Calendar = .current) -> Result {
        let today = calendar.startOfDay(for: now)
        let currentStart = seasonStart(of: today, calendar: calendar)
        var starts: [Date] = []
        for offset in stride(from: 4, through: 0, by: -1) {
            if let start = calendar.date(byAdding: .month,
                                         value: -3 * offset, to: currentStart) {
                starts.append(start)
            }
        }
        var counts: [Date: [Int]] = [:] // strain/ease/typical/mixed/insufficient/nil
        var futureExcluded = 0
        let verdictByDay = Dictionary(
            days.map { (calendar.startOfDay(for: $0.date), $0.verdict) },
            uniquingKeysWith: { _, latest in latest })
        for (date, verdict) in verdictByDay {
            if date > today {
                futureExcluded += 1
                continue
            }
            let start = seasonStart(of: date, calendar: calendar)
            guard starts.contains(start) else { continue }
            var bucket = counts[start] ?? [0, 0, 0, 0, 0, 0]
            switch verdict {
            case .consistentStrain: bucket[0] += 1
            case .consistentEase: bucket[1] += 1
            case .allTypical: bucket[2] += 1
            case .mixed: bucket[3] += 1
            case .insufficient: bucket[4] += 1
            case nil: bucket[5] += 1
            }
            counts[start] = bucket
        }
        let seasons = starts.map { start -> Season in
            let bucket = counts[start] ?? [0, 0, 0, 0, 0, 0]
            return Season(label: seasonLabel(start: start, calendar: calendar),
                          isCurrentSeason: start == currentStart,
                          strainDays: bucket[0], easeDays: bucket[1],
                          typicalDays: bucket[2], mixedDays: bucket[3],
                          insufficientDays: bucket[4], noRecordDays: bucket[5])
        }
        return Result(seasons: seasons, futureExcluded: futureExcluded)
    }

    private static func seasonStart(of date: Date,
                                    calendar: Calendar) -> Date {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let startYear: Int
        let startMonth: Int
        switch month {
        case 12: startYear = year; startMonth = 12
        case 1, 2: startYear = year - 1; startMonth = 12
        case 3...5: startYear = year; startMonth = 3
        case 6...8: startYear = year; startMonth = 6
        default: startYear = year; startMonth = 9
        }
        return calendar.date(from: DateComponents(year: startYear,
                                                  month: startMonth, day: 1))
            ?? calendar.startOfDay(for: date)
    }

    private static func seasonLabel(start: Date,
                                    calendar: Calendar) -> String {
        let year = calendar.component(.year, from: start)
        switch calendar.component(.month, from: start) {
        case 3: return "\(year)年春（3–5月）"
        case 6: return "\(year)年夏（6–8月）"
        case 9: return "\(year)年秋（9–11月）"
        default: return "\(year)年冬（12–2月）"
        }
    }
}

// MARK: - 恢复周历（8 个完整周 + 本周至今）

public enum RecoveryWeeklyCalendar {

    public struct Week: Equatable, Sendable {
        public let weekStart: Date
        public let isCurrentWeek: Bool
        /// 本周已过的天数（整周 7，本周至今为周一到今天）。
        public let elapsedDays: Int
        /// 恢复日 = 信号一致偏轻松的天数。
        public let easeDays: Int
        public let strainDays: Int
        public let judgedDays: Int
    }

    public struct Result: Equatable, Sendable {
        /// 旧→新，8 个完整周加本周至今共 9 条。
        public let weeks: [Week]
        /// 8 个完整周里恢复日合计与「一周至少 2 个恢复日」的周数。
        public let fullWeeksEaseDays: Int
        public let fullWeeksWithTwoEaseDays: Int
        /// 8 个完整周内最长连续恢复日（缺测、依据不足或他态都中断，
        /// 不跨本周至今续算）。
        public let longestEaseStreak: Int
        public let futureExcluded: Int

        public var line: String {
            guard let current = weeks.last else {
                return "恢复周历：暂无逐日结论；没有记录不等于没有恢复。"
            }
            var text = "恢复周历（恢复日指信号一致偏轻松，只数天数，"
                + "不是恢复分）：本周至今恢复 \(current.easeDays) 天、"
                + "偏负荷 \(current.strainDays) 天（可判断 "
                + "\(current.judgedDays)/\(current.elapsedDays) 天，"
                + "本周还没过完，不与整周比）；此前 8 个完整周共恢复 "
                + "\(fullWeeksEaseDays) 天，其中 \(fullWeeksWithTwoEaseDays) 周"
                + "一周至少有 2 个恢复日"
            if longestEaseStreak >= 2 {
                text += "，最长连续恢复 \(longestEaseStreak) 天"
            } else if fullWeeksEaseDays > 0 {
                text += "，恢复日还没连成 2 天以上"
            } else {
                text += "，这 8 周还没有出现恢复日"
            }
            text += "。没有记录或依据不足的日子不算恢复日，也不等于没有恢复；"
                + "连续天数只描述信号构成，不代表身体状态好坏。"
            if futureExcluded > 0 {
                text += "有 \(futureExcluded) 天记录时间在未来，未计入。"
            }
            return text
        }
    }

    /// 周一起始；未来日期不计，窗口外缺失的日子按无记录计
    /// （不进可判断、也中断连续恢复）。
    public static func evaluate(days: [RecoveryHistory.Day], now: Date,
                                calendar: Calendar = .current) -> Result {
        var cal = calendar
        cal.firstWeekday = 2
        let today = cal.startOfDay(for: now)
        var futureExcluded = 0
        var verdictByDay: [Date: RecoveryComposition.Verdict?] = [:]
        for day in days {
            let date = cal.startOfDay(for: day.date)
            if date > today {
                futureExcluded += 1
            } else {
                verdictByDay[date] = day.verdict
            }
        }
        guard let currentWeekStart = cal.dateInterval(of: .weekOfYear,
                                                      for: today)?.start
        else {
            return Result(weeks: [], fullWeeksEaseDays: 0,
                          fullWeeksWithTwoEaseDays: 0, longestEaseStreak: 0,
                          futureExcluded: futureExcluded)
        }
        var weeks: [Week] = []
        var streak = 0
        var longest = 0
        for offset in stride(from: 8, through: 0, by: -1) {
            guard let start = cal.date(byAdding: .day, value: -7 * offset,
                                       to: currentWeekStart) else { continue }
            let elapsed = offset == 0
                ? (cal.dateComponents([.day], from: start, to: today).day ?? 0) + 1
                : 7
            var ease = 0, strain = 0, judged = 0
            for dayOffset in 0..<elapsed {
                guard let date = cal.date(byAdding: .day, value: dayOffset,
                                          to: start) else { continue }
                let verdict = verdictByDay[date] ?? nil
                switch verdict {
                case .consistentEase:
                    ease += 1; judged += 1
                    if offset > 0 {
                        streak += 1
                        longest = max(longest, streak)
                    }
                case .consistentStrain:
                    strain += 1; judged += 1
                    if offset > 0 { streak = 0 }
                case .allTypical, .mixed:
                    judged += 1
                    if offset > 0 { streak = 0 }
                case .insufficient, nil:
                    if offset > 0 { streak = 0 }
                }
            }
            weeks.append(Week(weekStart: start, isCurrentWeek: offset == 0,
                              elapsedDays: elapsed, easeDays: ease,
                              strainDays: strain, judgedDays: judged))
        }
        let full = weeks.filter { !$0.isCurrentWeek }
        return Result(
            weeks: weeks,
            fullWeeksEaseDays: full.reduce(0) { $0 + $1.easeDays },
            fullWeeksWithTwoEaseDays: full.filter { $0.easeDays >= 2 }.count,
            longestEaseStreak: longest,
            futureExcluded: futureExcluded)
    }
}
