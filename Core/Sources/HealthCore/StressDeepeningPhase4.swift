import Foundation

/// Build 91 线B：压力页深化四期（负荷周历 + 轻松日占比趋势）。
///
/// 补的真实缺口：
/// - 恢复依据历史/债务/速度都只看最近 14 天，看不出偏负荷是
///   这一两周的事还是持续了两个月；这里按最近 8 个自然周逐周
///   数偏负荷/偏轻松/平常/不一致天数。
/// - 偏轻松天数只报 14 天计数，看不出轻松日是在变多还是变少；
///   这里比近 4 个完整周与此前 4 个完整周的轻松日占比。
///
/// 口径不变：只数逐日一致性结论的天数，不生成压力分或恢复分；
/// 可判断日 = 偏负荷+偏轻松+不一致+平常范围，依据不足与无记录
/// 不进分母、单独报；没记录不等于没有负荷，轻松日占比高也
/// 不等于身体好，只是信号构成的描述。本周未过完单列，
/// 不与整周比、也不进占比趋势。

// MARK: - 负荷周历（最近 8 个自然周，周一起始）

public enum StrainWeeklyCalendar {

    public struct Week: Equatable, Sendable {
        public let weekStart: Date
        public let isCurrentWeek: Bool
        /// 本周已过的天数（整周 7，本周至今为周一到今天）。
        public let elapsedDays: Int
        public let strainDays: Int
        public let easeDays: Int
        public let typicalDays: Int
        public let mixedDays: Int
        public let insufficientDays: Int
        public let noRecordDays: Int
        /// 能判断一致性的天数（占比与对照的分母）。
        public var judgedDays: Int {
            strainDays + easeDays + mixedDays + typicalDays
        }
    }

    public struct Result: Equatable, Sendable {
        /// 旧→新，最近 8 个自然周（含本周至今）。
        public let weeks: [Week]
        /// 最近一个整周与此前一个整周的偏负荷天数差
        /// （两周可判断均 ≥ 3 天才给，否则 nil 不比较）。
        public let latestFullWeekStrainDelta: Int?

        public var line: String {
            guard let current = weeks.last else {
                return "负荷周历：暂无逐日结论，谈不上周与周的对照；没有记录不等于没有负荷。"
            }
            var text = "负荷周历（只数天数，不是压力分）：本周至今偏负荷 \(current.strainDays) 天"
                + "、偏轻松 \(current.easeDays) 天（可判断 \(current.judgedDays) 天，本周还没过完，不与整周比）"
            let full = weeks.filter { !$0.isCurrentWeek }
            if let latest = full.last {
                text += "；最近一个整周偏负荷 \(latest.strainDays) 天、偏轻松 \(latest.easeDays) 天"
                    + "（可判断 \(latest.judgedDays) 天）"
            }
            if let delta = latestFullWeekStrainDelta {
                if delta > 0 {
                    text += "，比此前一个整周多 \(delta) 天偏负荷"
                } else if delta < 0 {
                    text += "，比此前一个整周少 \(-delta) 天偏负荷"
                } else {
                    text += "，与此前一个整周偏负荷天数相同"
                }
            } else {
                text += "；整周可判断天数不足（每周至少 3 天），先不做周与周的对照"
            }
            text += "。依据不足或无记录的日子不进分母，也不当作轻松日。"
            return text
        }
    }

    /// 输入为逐日一致性结论（压力页取最近 63 天，覆盖本周至今
    /// 加 8 个整周）；未来日期不计，窗口外缺失的日子按无记录计。
    public static func evaluate(days: [RecoveryHistory.Day], now: Date,
                                calendar: Calendar = .current) -> Result {
        var cal = calendar
        cal.firstWeekday = 2
        let today = cal.startOfDay(for: now)
        let verdictByDay = Dictionary(
            days.filter { cal.startOfDay(for: $0.date) <= today }
                .map { (cal.startOfDay(for: $0.date), $0.verdict) },
            uniquingKeysWith: { _, latest in latest })
        guard let currentWeekStart = cal.dateInterval(of: .weekOfYear, for: today)?.start
        else { return Result(weeks: [], latestFullWeekStrainDelta: nil) }
        var weeks: [Week] = []
        for offset in stride(from: 7, through: 0, by: -1) {
            guard let start = cal.date(byAdding: .day, value: -7 * offset,
                                       to: currentWeekStart) else { continue }
            let elapsed = offset == 0
                ? (cal.dateComponents([.day], from: start, to: today).day ?? 0) + 1
                : 7
            var strain = 0, ease = 0, typical = 0, mixed = 0
            var insufficient = 0, noRecord = 0
            for dayOffset in 0..<elapsed {
                guard let date = cal.date(byAdding: .day, value: dayOffset, to: start)
                else { continue }
                switch verdictByDay[date] ?? nil {
                case .consistentStrain: strain += 1
                case .consistentEase: ease += 1
                case .allTypical: typical += 1
                case .mixed: mixed += 1
                case .insufficient: insufficient += 1
                case nil: noRecord += 1
                }
            }
            weeks.append(Week(weekStart: start, isCurrentWeek: offset == 0,
                              elapsedDays: elapsed, strainDays: strain,
                              easeDays: ease, typicalDays: typical,
                              mixedDays: mixed, insufficientDays: insufficient,
                              noRecordDays: noRecord))
        }
        let full = weeks.filter { !$0.isCurrentWeek }
        var delta: Int? = nil
        if full.count >= 2 {
            let latest = full[full.count - 1]
            let prior = full[full.count - 2]
            if latest.judgedDays >= 3, prior.judgedDays >= 3 {
                delta = latest.strainDays - prior.strainDays
            }
        }
        return Result(weeks: weeks, latestFullWeekStrainDelta: delta)
    }
}

// MARK: - 轻松日占比趋势（近 4 完整周 vs 此前 4 完整周）

public enum EaseShareTrend {

    public struct Result: Equatable, Sendable {
        public let recentEaseDays: Int
        public let recentJudgedDays: Int
        public let priorEaseDays: Int
        public let priorJudgedDays: Int
        /// 轻松日占可判断日的百分比（该段可判断 < 7 天为 nil）。
        public let recentSharePercent: Double?
        public let priorSharePercent: Double?
        /// 百分点差（两段都够才给）。
        public let shareDeltaPoints: Double?

        public var line: String {
            guard let recent = recentSharePercent, let prior = priorSharePercent,
                  let delta = shareDeltaPoints else {
                return "轻松日占比：近 4 个完整周可判断 \(recentJudgedDays) 天"
                    + "（偏轻松 \(recentEaseDays) 天）、此前 4 个完整周可判断 \(priorJudgedDays) 天"
                    + "（偏轻松 \(priorEaseDays) 天）；每段至少要 7 个可判断日才比占比，"
                    + "现在还不够，先不下结论。没记录不等于没有负荷，本周未过完不进这组对照。"
            }
            var text = "轻松日占比（偏轻松占可判断日，不是恢复分）：近 4 个完整周 "
                + "\(recentEaseDays)/\(recentJudgedDays) 天，约 \(fmt(recent))%；"
                + "此前 4 个完整周 \(priorEaseDays)/\(priorJudgedDays) 天，约 \(fmt(prior))%"
            if abs(delta) <= 5 {
                text += "，相差 \(fmt(abs(delta))) 个百分点，基本接近"
            } else if delta > 0 {
                text += "，轻松日占比多了约 \(fmt(delta)) 个百分点"
            } else {
                text += "，轻松日占比少了约 \(fmt(-delta)) 个百分点"
            }
            text += "。占比只描述信号构成，不等于身体好坏；依据不足与无记录日不进分母。"
            return text
        }

        private func fmt(_ value: Double) -> String {
            String(format: "%.0f", value)
        }
    }

    /// 本周（未过完）不进窗；未来日期不计。
    public static func evaluate(days: [RecoveryHistory.Day], now: Date,
                                calendar: Calendar = .current) -> Result {
        var cal = calendar
        cal.firstWeekday = 2
        let today = cal.startOfDay(for: now)
        guard let currentWeekStart = cal.dateInterval(of: .weekOfYear, for: today)?.start,
              let recentStart = cal.date(byAdding: .day, value: -28, to: currentWeekStart),
              let priorStart = cal.date(byAdding: .day, value: -56, to: currentWeekStart)
        else {
            return Result(recentEaseDays: 0, recentJudgedDays: 0,
                          priorEaseDays: 0, priorJudgedDays: 0,
                          recentSharePercent: nil, priorSharePercent: nil,
                          shareDeltaPoints: nil)
        }
        var recentEase = 0, recentJudged = 0, priorEase = 0, priorJudged = 0
        for day in days {
            let date = cal.startOfDay(for: day.date)
            guard date < currentWeekStart, date >= priorStart,
                  let verdict = day.verdict else { continue }
            let judged: Bool
            switch verdict {
            case .consistentStrain, .consistentEase, .mixed, .allTypical:
                judged = true
            case .insufficient:
                judged = false
            }
            guard judged else { continue }
            if date >= recentStart {
                recentJudged += 1
                if verdict == .consistentEase { recentEase += 1 }
            } else {
                priorJudged += 1
                if verdict == .consistentEase { priorEase += 1 }
            }
        }
        let recentShare = recentJudged >= 7
            ? Double(recentEase) / Double(recentJudged) * 100 : nil
        let priorShare = priorJudged >= 7
            ? Double(priorEase) / Double(priorJudged) * 100 : nil
        let delta: Double? = if let recentShare, let priorShare {
            recentShare - priorShare
        } else { nil }
        return Result(recentEaseDays: recentEase, recentJudgedDays: recentJudged,
                      priorEaseDays: priorEase, priorJudgedDays: priorJudged,
                      recentSharePercent: recentShare,
                      priorSharePercent: priorShare,
                      shareDeltaPoints: delta)
    }
}
