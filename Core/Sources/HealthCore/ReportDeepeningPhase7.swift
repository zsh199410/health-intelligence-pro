import Foundation

/// Build 109 线A：报告七期纯逻辑。
/// 完整度周历（8 个完整自然周 + 本周至今完整日的四类日指标覆盖
/// 完整度逐周）与归档周历（同窗口逐周可归档构成）。
/// 口径同报告一至六期：周一起始，只算完整日（今天未走完不计，
/// 本周只算到昨日、不与整周直接比）；无记录不按零、不等于没发生，
/// 暂无不等于正常；覆盖完整度只说明记录覆盖，不是健康分数，
/// 不判断好坏、不作诊断、无合成总分。归档只核对本机已有记录，
/// 不生成新文件、不上传；把脉次数只展示、不作归档门槛。
public enum ReportDeepeningPhase7 {

    // MARK: - 共用周窗口

    /// 周窗口：8 个完整自然周 + 本周至今（旧到新）。
    private struct WeekWindow {
        let start: Date
        /// 完整日截止（不含）：整周为下周一，本周为今天零点。
        let completeEnd: Date
        let isCurrentWeek: Bool
        let completeDayCount: Int
        let label: String
    }

    private static func weekWindows(now: Date, calendar: Calendar) -> [WeekWindow] {
        let today = calendar.startOfDay(for: now)
        // 周一起始：weekday 周日=1…周六=7，距周一偏移 (weekday+5)%7。
        let weekday = calendar.component(.weekday, from: today)
        let offset = (weekday + 5) % 7
        let thisWeekStart = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
        return (0...8).reversed().map { weeksAgo in
            let start = calendar.date(byAdding: .day, value: -7 * weeksAgo,
                                      to: thisWeekStart) ?? thisWeekStart
            let isCurrent = weeksAgo == 0
            let end = isCurrent ? today
                : (calendar.date(byAdding: .day, value: 7, to: start) ?? start)
            let dayCount = max(0, calendar.dateComponents(
                [.day], from: start, to: end).day ?? 0)
            let month = calendar.component(.month, from: start)
            let day = calendar.component(.day, from: start)
            let label = isCurrent ? "本周（\(month)月\(day)日起）"
                : "\(month)月\(day)日那周"
            return WeekWindow(start: start, completeEnd: end,
                              isCurrentWeek: isCurrent,
                              completeDayCount: dayCount, label: label)
        }
    }

    private static func recordedDays(
        _ values: [WeeklyHealthSummary.DayValue],
        in window: WeekWindow, calendar: Calendar) -> Int {
        var days = Set<Date>()
        for value in values where value.value.isFinite && value.value > 0 {
            let day = calendar.startOfDay(for: value.date)
            if day >= window.start && day < window.completeEnd { days.insert(day) }
        }
        return days.count
    }

    private static func categoryDays(
        _ inputs: WeeklyHealthSummary.Inputs,
        in window: WeekWindow, calendar: Calendar) -> [Int] {
        [inputs.sleepHours, inputs.steps,
         inputs.restingHeartRate, inputs.hrvSDNN]
            .map { recordedDays($0, in: window, calendar: calendar) }
    }

    private static func futureCount(
        _ inputs: WeeklyHealthSummary.Inputs, now: Date) -> Int {
        [inputs.sleepHours, inputs.steps,
         inputs.restingHeartRate, inputs.hrvSDNN]
            .reduce(0) { $0 + $1.filter { $0.date > now }.count }
    }

    // MARK: - 完整度周历

    public struct CompletenessWeek: Identifiable, Equatable, Sendable {
        public let weekStart: Date
        public let label: String
        public let isCurrentWeek: Bool
        /// 该周完整天数（整周 7，本周为周一到昨日的完整日数）。
        public let completeDayCount: Int
        /// 四类日指标有记录天数占该周完整天数的平均占比（0–1，逐类封顶）。
        public let coverageRatio: Double
        public var coveragePercent: Int {
            Int((coverageRatio * 100).rounded())
        }
        /// 至少一类有记录的天数。
        public let recordedDays: Int
        public let line: String
        public var id: Date { weekStart }
    }

    public struct CompletenessWeeklyCalendar: Equatable, Sendable {
        /// 8 个完整自然周 + 本周至今，旧到新。
        public let weeks: [CompletenessWeek]
        public let futureExcluded: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessWeeklyNote =
        "覆盖完整度是睡眠、步数、静息心率、HRV 四类日指标有记录天数"
        + "占该周完整天数的平均占比，只说明记录覆盖，不是健康分数；"
        + "周一起始，只算完整日，今天未走完不计，本周只算到昨日、"
        + "不能与整周直接比。周与周的差不证明身体变化；没记录不等于"
        + "没发生，覆盖低不等于不正常。"

    /// 完整度相差多少个百分点才说有变化（同五、六期口径）。
    public static let weeklyChangeThresholdPercent = 5

    public static func completenessWeeklyCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessWeeklyCalendar {
        let windows = weekWindows(now: now, calendar: calendar)
        let weeks = windows.map { window -> CompletenessWeek in
            let counts = categoryDays(inputs, in: window, calendar: calendar)
            var recordedDaySet = Set<Date>()
            for values in [inputs.sleepHours, inputs.steps,
                           inputs.restingHeartRate, inputs.hrvSDNN] {
                for value in values where value.value.isFinite && value.value > 0 {
                    let day = calendar.startOfDay(for: value.date)
                    if day >= window.start && day < window.completeEnd {
                        recordedDaySet.insert(day)
                    }
                }
            }
            let ratio: Double
            if window.completeDayCount > 0 {
                ratio = counts.reduce(0.0) {
                    $0 + min(1.0, Double($1) / Double(window.completeDayCount))
                } / Double(counts.count)
            } else {
                ratio = 0
            }
            let percent = Int((ratio * 100).rounded())
            let line: String
            if window.completeDayCount == 0 {
                line = "\(window.label)：本周还没有完整日，先不算完整度。"
            } else if recordedDaySet.isEmpty {
                line = "\(window.label)：\(window.completeDayCount) 个完整日"
                    + "暂无可读取记录，覆盖完整度 0%；暂无不等于正常。"
            } else {
                line = "\(window.label)：覆盖完整度 \(percent)%"
                    + "（\(window.completeDayCount) 个完整日里 "
                    + "\(recordedDaySet.count) 天至少一类有记录）。"
            }
            return CompletenessWeek(
                weekStart: window.start, label: window.label,
                isCurrentWeek: window.isCurrentWeek,
                completeDayCount: window.completeDayCount,
                coverageRatio: ratio, recordedDays: recordedDaySet.count,
                line: line)
        }

        let complete = Array(weeks.dropLast())
        func pooledPercent(_ slice: ArraySlice<CompletenessWeek>) -> Int {
            let days = slice.reduce(0) { $0 + $1.completeDayCount }
            guard days > 0 else { return 0 }
            let weighted = slice.reduce(0.0) {
                $0 + $1.coverageRatio * Double($1.completeDayCount)
            }
            return Int((weighted / Double(days) * 100).rounded())
        }
        let summary: String
        if complete.allSatisfy({ $0.recordedDays == 0 }) {
            summary = "最近 8 个完整周暂无可读取记录，"
                + "先逐周列出；暂无不等于正常。"
        } else {
            let recent = pooledPercent(complete.suffix(4))
            let prior = pooledPercent(complete.prefix(4))
            let diff = recent - prior
            if diff >= weeklyChangeThresholdPercent {
                summary = "最近 4 个完整周覆盖完整度 \(recent)%，"
                    + "比此前 4 周（\(prior)%）高约 \(diff) 个百分点。"
                    + "这只说明记录覆盖变化，不代表健康变好或变差。"
            } else if diff <= -weeklyChangeThresholdPercent {
                summary = "最近 4 个完整周覆盖完整度 \(recent)%，"
                    + "比此前 4 周（\(prior)%）低约 \(-diff) 个百分点。"
                    + "这只说明记录覆盖变化，不代表健康变好或变差。"
            } else {
                summary = "最近 4 个完整周覆盖完整度 \(recent)%，"
                    + "与此前 4 周（\(prior)%）基本接近。"
                    + "这只说明记录覆盖，不代表健康好坏。"
            }
        }
        let futureExcluded = futureCount(inputs, now: now)
        return CompletenessWeeklyCalendar(
            weeks: weeks, futureExcluded: futureExcluded,
            summaryLine: futureExcluded > 0
                ? summary + "另有 \(futureExcluded) 条记录时间在未来，未计入。"
                : summary,
            note: completenessWeeklyNote)
    }

    // MARK: - 归档周历

    public struct WeekArchive: Identifiable, Equatable, Sendable {
        public let weekStart: Date
        public let label: String
        public let isCurrentWeek: Bool
        public let sleepDays: Int
        public let stepsDays: Int
        public let restingDays: Int
        public let hrvDays: Int
        /// 把脉次数（只展示，不作归档门槛，没测不挡归档）。
        public let pulseCount: Int
        public let status: ReportDeepeningPhase3.ArchiveStatus
        public let line: String
        public var id: Date { weekStart }
    }

    public struct ArchiveWeeklyCalendar: Equatable, Sendable {
        /// 8 个完整自然周 + 本周至今，旧到新。
        public let weeks: [WeekArchive]
        public let summaryLine: String
        public let note: String
    }

    public static let archiveWeeklyNote =
        "归档周历只核对本机已有记录的覆盖情况，不生成新文件、不上传；"
        + "周一起始，只算完整日，本周未过完不判可归档、不能与整周"
        + "直接比。没记录不等于没发生，暂无不等于正常。"
        + "把脉次数只展示、不作归档门槛。"

    /// 单类日指标在一个完整周里至少需要的有记录天数（约半周）。
    public static let minimumDaysPerCategoryPerWeek = 4
    /// 四类日指标里至少几类达标才算可归档（同月度口径）。
    public static let minimumCategoriesForWeeklyArchive = 3

    public static func archiveWeeklyCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveWeeklyCalendar {
        let windows = weekWindows(now: now, calendar: calendar)
        let weeks = windows.map { window -> WeekArchive in
            let counts = categoryDays(inputs, in: window, calendar: calendar)
            let pulseCount = inputs.pulseSessions.filter {
                $0.date >= window.start && $0.date < window.completeEnd
            }.count
            let covered = counts.filter {
                $0 >= minimumDaysPerCategoryPerWeek
            }.count
            let status: ReportDeepeningPhase3.ArchiveStatus
            if !window.isCurrentWeek
                && covered >= minimumCategoriesForWeeklyArchive {
                status = .ready
            } else if counts.contains(where: { $0 > 0 }) || pulseCount > 0 {
                status = .partial
            } else {
                status = .missing
            }
            let line: String
            if status == .missing {
                line = window.isCurrentWeek
                    ? "\(window.label)：本周完整日里暂无可读取记录；暂无不等于正常。"
                    : "\(window.label)：暂无可读取记录，先不下结论；暂无不等于正常。"
            } else {
                line = "\(window.label)：\(status.label) · 睡眠 \(counts[0]) 天、"
                    + "步数 \(counts[1]) 天、静息心率 \(counts[2]) 天、"
                    + "HRV \(counts[3]) 天、把脉 \(pulseCount) 次"
                    + (window.isCurrentWeek
                        ? "（算到昨日完整日，周末再归档）。"
                        : "（四类日指标 \(covered) 类满 "
                            + "\(minimumDaysPerCategoryPerWeek) 天）。")
            }
            return WeekArchive(
                weekStart: window.start, label: window.label,
                isCurrentWeek: window.isCurrentWeek,
                sleepDays: counts[0], stepsDays: counts[1],
                restingDays: counts[2], hrvDays: counts[3],
                pulseCount: pulseCount, status: status, line: line)
        }

        let complete = Array(weeks.dropLast())
        let summary: String
        if complete.allSatisfy({ $0.status == .missing }) {
            summary = "最近 8 个完整周暂无可归档或部分周，"
                + "先逐周列出；暂无不等于正常。"
        } else {
            let recentReady = complete.suffix(4)
                .filter { $0.status == .ready }.count
            let priorReady = complete.prefix(4)
                .filter { $0.status == .ready }.count
            let comparison: String
            if recentReady > priorReady {
                comparison = "比此前 4 周多 \(recentReady - priorReady) 个"
            } else if recentReady < priorReady {
                comparison = "比此前 4 周少 \(priorReady - recentReady) 个"
            } else {
                comparison = "与此前 4 周一样多"
            }
            summary = "最近 4 个完整周里 \(recentReady) 个可归档，"
                + comparison + "。这只说明记录覆盖，不代表健康好坏。"
        }
        return ArchiveWeeklyCalendar(
            weeks: weeks, summaryLine: summary, note: archiveWeeklyNote)
    }
}
