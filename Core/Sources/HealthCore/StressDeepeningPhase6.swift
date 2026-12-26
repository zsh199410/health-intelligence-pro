import Foundation

/// Build 101 线B：压力页深化六期（负荷年龄分布 + 恢复季节趋势）。
///
/// 补的真实缺口：
/// - 负荷季节趋势按自然季看，看不出「最近一周」与「三个月前」
///   的偏负荷构成差多少；这里按记录距今天数分四档数偏负荷
///   占可判断日的比例。
/// - 恢复周历只看最近 8 周，看不出恢复日是不是随季节走；
///   这里按最近五个自然季数偏轻松占可判断日的比例，并数
///   每季最长连续恢复日。
///
/// 口径不变：只数逐日一致性结论的天数，不生成压力分或恢复分；
/// 可判断日 = 偏负荷+偏轻松+不一致+平常范围，依据不足与无记录
/// 不进分母、单独报；年龄只说明记录新不新，档间差不证明身体
/// 变化；没记录不等于没有负荷或没有恢复，占比随季节变化也只
/// 描述信号构成，不证明季节是原因，更不是诊断。页面只读近
/// 370 天逐日结论，更早的记录不在分布内并明示。

// MARK: - 负荷年龄分布（记录距今天数四档）

public enum StrainAgeDistribution {

    public struct Bucket: Equatable, Sendable {
        public let name: String
        public let strainDays: Int
        public let easeDays: Int
        public let judgedDays: Int
        /// 偏负荷占可判断日的百分比（可判断 < 7 天为 nil，
        /// 样本太少不给占比、不参与对照）。
        public var strainSharePercent: Double? {
            judgedDays >= 7
                ? Double(strainDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct Result: Equatable, Sendable {
        /// 近→远：近 7 天 / 7–29 天前 / 30–89 天前 / 90 天及以上前。
        public let buckets: [Bucket]
        public let judgedDays: Int
        /// 依据不足与无记录天数（不进分母，单独报）。
        public let insufficientDays: Int
        public let noRecordDays: Int
        /// 最近一个可判断日距今天数；无可判断日为 nil。
        public let latestJudgedAgeDays: Int?
        public let futureExcluded: Int

        public var line: String {
            guard judgedDays > 0, buckets.count == 4 else {
                return "负荷年龄分布：暂无可判断的逐日结论；"
                    + "没有记录不等于没有负荷。"
            }
            var text = "负荷年龄分布（按记录距今天数分档，偏负荷占"
                + "可判断日，不是压力分）：近 7 天偏负荷 "
                + "\(buckets[0].strainDays) 天、偏轻松 \(buckets[0].easeDays) 天"
                + "（可判断 \(buckets[0].judgedDays) 天）"
            text += comparison(recent: buckets[0], old: buckets[3])
            text += "。每档至少 7 个可判断日才比占比；依据不足 "
                + "\(insufficientDays) 天、无记录 \(noRecordDays) 天不进分母，"
                + "页面只读近 370 天，更早的记录不在分布内。年龄只说明"
                + "记录新不新，档间差不证明身体变化；没有记录不等于没有负荷。"
            if futureExcluded > 0 {
                text += "有 \(futureExcluded) 天记录时间在未来，未计入。"
            }
            return text
        }

        private func comparison(recent: Bucket, old: Bucket) -> String {
            guard let recentShare = recent.strainSharePercent,
                  let oldShare = old.strainSharePercent else {
                return "；与 90 天及以上前比，可判断天数还不够（近 7 天 "
                    + "\(recent.judgedDays) 天、90 天及以上前 \(old.judgedDays) 天，"
                    + "各需至少 7 天），先不对照"
            }
            let delta = recentShare - oldShare
            let head = "；近 7 天偏负荷约占 \(fmt(recentShare))%，"
                + "90 天及以上前约占 \(fmt(oldShare))%"
            if abs(delta) < 5 {
                return head + "，基本接近"
            }
            return head + (delta > 0
                ? "，近 7 天高约 \(fmt(delta)) 个百分点"
                : "，近 7 天低约 \(fmt(-delta)) 个百分点")
        }

        private func fmt(_ value: Double) -> String {
            String(format: "%.0f", value)
        }
    }

    private static let bucketNames = [
        "近 7 天", "7–29 天前", "30–89 天前", "90 天及以上前"
    ]

    /// 未来日期不计，同日多条取最后一条。
    public static func evaluate(days: [RecoveryHistory.Day], now: Date,
                                calendar: Calendar = .current) -> Result {
        let today = calendar.startOfDay(for: now)
        var counts = [[Int]](repeating: [0, 0, 0], count: 4) // strain/ease/judged
        var insufficient = 0
        var noRecord = 0
        var latestAge: Int?
        var futureExcluded = 0
        let verdictByDay = Dictionary(
            days.map { (calendar.startOfDay(for: $0.date), $0.verdict) },
            uniquingKeysWith: { _, latest in latest })
        for (date, verdict) in verdictByDay {
            if date > today {
                futureExcluded += 1
                continue
            }
            let age = calendar.dateComponents([.day], from: date,
                                              to: today).day ?? 0
            let index: Int
            switch age {
            case ..<7: index = 0
            case ..<30: index = 1
            case ..<90: index = 2
            default: index = 3
            }
            switch verdict {
            case .consistentStrain:
                counts[index][0] += 1; counts[index][2] += 1
                latestAge = min(latestAge ?? age, age)
            case .consistentEase:
                counts[index][1] += 1; counts[index][2] += 1
                latestAge = min(latestAge ?? age, age)
            case .allTypical, .mixed:
                counts[index][2] += 1
                latestAge = min(latestAge ?? age, age)
            case .insufficient:
                insufficient += 1
            case nil:
                noRecord += 1
            }
        }
        let buckets = (0..<4).map { index in
            Bucket(name: bucketNames[index], strainDays: counts[index][0],
                   easeDays: counts[index][1], judgedDays: counts[index][2])
        }
        return Result(buckets: buckets,
                      judgedDays: buckets.reduce(0) { $0 + $1.judgedDays },
                      insufficientDays: insufficient,
                      noRecordDays: noRecord,
                      latestJudgedAgeDays: latestAge,
                      futureExcluded: futureExcluded)
    }
}

// MARK: - 恢复季节趋势（最近五个自然季）

public enum RecoverySeasonalTrend {

    public struct Season: Equatable, Sendable {
        /// 如「2026年冬（12–2月）」，冬以起始的 12 月年份命名。
        public let label: String
        public let isCurrentSeason: Bool
        /// 恢复日 = 信号一致偏轻松的天数。
        public let easeDays: Int
        public let strainDays: Int
        public let judgedDays: Int
        /// 该季内最长连续恢复日（缺测、依据不足或他态都中断）。
        public let longestEaseStreak: Int
        /// 偏轻松占可判断日的百分比（可判断 < 14 天为 nil）。
        public var easeSharePercent: Double? {
            judgedDays >= 14
                ? Double(easeDays) / Double(judgedDays) * 100 : nil
        }
    }

    public struct Result: Equatable, Sendable {
        /// 旧→新，去年同季到本季共五个自然季。
        public let seasons: [Season]
        public let futureExcluded: Int

        public var line: String {
            guard let current = seasons.last else {
                return "恢复季节趋势：暂无逐日结论；没有记录不等于没有恢复。"
            }
            var text = "恢复季节趋势（恢复日指信号一致偏轻松，占可判断日，"
                + "不是恢复分）：本季恢复 \(current.easeDays) 天、"
                + "偏负荷 \(current.strainDays) 天（可判断 "
                + "\(current.judgedDays) 天，本季还没过完）"
            if seasons.count == 5 {
                text += comparison(current: current, other: seasons[3],
                                   otherName: "上一季")
                text += comparison(current: current, other: seasons[0],
                                   otherName: "去年同季")
            }
            if current.longestEaseStreak >= 2 {
                text += "；本季最长连续恢复 \(current.longestEaseStreak) 天"
            }
            text += "。每季至少 14 个可判断日才比占比；依据不足与无记录日"
                + "不进分母，页面只读近 370 天，更早季节可能只有部分记录，"
                + "没有记录不等于当时没有恢复。占比随季节变化只描述信号构成，"
                + "不证明季节是原因。"
            if futureExcluded > 0 {
                text += "有 \(futureExcluded) 天记录时间在未来，未计入。"
            }
            return text
        }

        private func comparison(current: Season, other: Season,
                                otherName: String) -> String {
            guard let currentShare = current.easeSharePercent,
                  let otherShare = other.easeSharePercent else {
                return "；与\(otherName)比，可判断天数还不够（本季 "
                    + "\(current.judgedDays) 天、\(otherName) \(other.judgedDays) 天，"
                    + "各需至少 14 天），先不对照"
            }
            let delta = currentShare - otherShare
            let head = "；本季偏轻松约占 \(fmt(currentShare))%，\(otherName)约占 "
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

    /// 自然季口径与负荷季节趋势一致。未来日期不计，同日多条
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
        var futureExcluded = 0
        let verdictByDay = Dictionary(
            days.map { (calendar.startOfDay(for: $0.date), $0.verdict) },
            uniquingKeysWith: { _, latest in latest })
        var bySeason: [Date: [(date: Date, verdict: RecoveryComposition.Verdict?)]] = [:]
        for (date, verdict) in verdictByDay {
            if date > today {
                futureExcluded += 1
                continue
            }
            let start = seasonStart(of: date, calendar: calendar)
            guard starts.contains(start) else { continue }
            bySeason[start, default: []].append((date, verdict))
        }
        let seasons = starts.map { start -> Season in
            let entries = (bySeason[start] ?? []).sorted { $0.date < $1.date }
            var ease = 0, strain = 0, judged = 0
            var streak = 0, longest = 0
            var previousEaseDate: Date?
            for entry in entries {
                switch entry.verdict {
                case .consistentEase:
                    ease += 1; judged += 1
                    if let previous = previousEaseDate,
                       calendar.date(byAdding: .day, value: 1, to: previous)
                        == entry.date {
                        streak += 1
                    } else {
                        streak = 1
                    }
                    longest = max(longest, streak)
                    previousEaseDate = entry.date
                case .consistentStrain:
                    strain += 1; judged += 1
                    streak = 0; previousEaseDate = nil
                case .allTypical, .mixed:
                    judged += 1
                    streak = 0; previousEaseDate = nil
                case .insufficient, nil:
                    streak = 0; previousEaseDate = nil
                }
            }
            return Season(label: seasonLabel(start: start, calendar: calendar),
                          isCurrentSeason: start == currentStart,
                          easeDays: ease, strainDays: strain,
                          judgedDays: judged, longestEaseStreak: longest)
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
