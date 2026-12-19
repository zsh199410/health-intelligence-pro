import Foundation

/// Build 119 线A：报告九期纯逻辑。
/// 完整度季度（3 个完整自然季度 + 本季至今完整日的四类日指标覆盖
/// 完整度逐季，含季内三月拆分）与归档季度（同窗口逐季可归档构成）。
/// 口径同报告一至八期：只算完整日（今天未走完不计，本季只算到
/// 昨日、不与整季直接比）；无记录不按零、不等于没发生，暂无不等于
/// 正常；覆盖完整度只说明记录覆盖，不是健康分数，不判断好坏、
/// 不作诊断、无合成总分。归档只核对本机已有记录，不生成新文件、
/// 不上传；把脉次数只展示、不作归档门槛。主睡眠数据源为近 186 天
/// 月历窗，更早季度的睡眠天数可能被低估，页面须明示。
public enum ReportDeepeningPhase9 {

    // MARK: - 共用季窗口

    /// 季窗口：3 个完整自然季度 + 本季至今（旧到新）。
    private struct QuarterWindow {
        let start: Date
        /// 完整日截止（不含）：整季为下季首日，本季为今天零点。
        let completeEnd: Date
        let isCurrentQuarter: Bool
        let completeDayCount: Int
        let label: String
    }

    private static func quarterWindows(now: Date,
                                       calendar: Calendar) -> [QuarterWindow] {
        let today = calendar.startOfDay(for: now)
        let month = calendar.component(.month, from: now)
        let quarterFirstMonth = (month - 1) / 3 * 3 + 1
        var components = calendar.dateComponents([.year], from: now)
        components.month = quarterFirstMonth
        components.day = 1
        let currentStart = calendar.date(from: components) ?? today
        return (0...3).reversed().map { quartersAgo in
            let start = calendar.date(byAdding: .month,
                                      value: -3 * quartersAgo,
                                      to: currentStart) ?? currentStart
            let isCurrent = quartersAgo == 0
            let end = isCurrent ? today
                : (calendar.date(byAdding: .month, value: 3, to: start) ?? start)
            let dayCount = max(0, calendar.dateComponents(
                [.day], from: start, to: end).day ?? 0)
            let year = calendar.component(.year, from: start)
            let startMonth = calendar.component(.month, from: start)
            let quarter = (startMonth - 1) / 3 + 1
            let label = isCurrent ? "本季至今（\(year)年第\(quarter)季度）"
                : "\(year)年第\(quarter)季度"
            return QuarterWindow(start: start, completeEnd: end,
                                 isCurrentQuarter: isCurrent,
                                 completeDayCount: dayCount, label: label)
        }
    }

    private static func recordedDaySet(
        _ values: [WeeklyHealthSummary.DayValue],
        from: Date, to: Date, calendar: Calendar) -> Set<Date> {
        var days = Set<Date>()
        for value in values where value.value.isFinite && value.value > 0 {
            let day = calendar.startOfDay(for: value.date)
            if day >= from && day < to { days.insert(day) }
        }
        return days
    }

    private static func categories(
        _ inputs: WeeklyHealthSummary.Inputs)
        -> [[WeeklyHealthSummary.DayValue]] {
        [inputs.sleepHours, inputs.steps,
         inputs.restingHeartRate, inputs.hrvSDNN]
    }

    private static func categoryDays(
        _ inputs: WeeklyHealthSummary.Inputs,
        from: Date, to: Date, calendar: Calendar) -> [Int] {
        categories(inputs).map {
            recordedDaySet($0, from: from, to: to, calendar: calendar).count
        }
    }

    /// 季内三月边界（首月/次月/末月起止，末月截到完整日截止）。
    private static func monthBounds(
        _ window: QuarterWindow, calendar: Calendar) -> [(Date, Date)] {
        (0..<3).map { offset in
            let start = calendar.date(byAdding: .month, value: offset,
                                      to: window.start) ?? window.start
            let next = calendar.date(byAdding: .month, value: offset + 1,
                                     to: window.start) ?? window.completeEnd
            return (start, min(next, window.completeEnd))
        }
    }

    private static func ratio(counts: [Int], days: Int) -> Double {
        guard days > 0 else { return 0 }
        return counts.reduce(0.0) {
            $0 + min(1.0, Double($1) / Double(days))
        } / Double(counts.count)
    }

    // MARK: - 完整度季度

    public struct CompletenessQuarter: Identifiable, Equatable, Sendable {
        public let quarterStart: Date
        public let label: String
        public let isCurrentQuarter: Bool
        /// 该季完整天数（整季为当季天数，本季为季初到昨日的完整日数）。
        public let completeDayCount: Int
        /// 四类日指标有记录天数占该季完整天数的平均占比（0–1，逐类封顶）。
        public let coverageRatio: Double
        public var coveragePercent: Int {
            Int((coverageRatio * 100).rounded())
        }
        /// 季内首月/次月/末月覆盖完整度百分比；该月尚无完整日时为 nil。
        public let monthPercents: [Int?]
        /// 至少一类有记录的天数。
        public let recordedDays: Int
        public let line: String
        public var id: Date { quarterStart }
    }

    public struct CompletenessQuarterlyCalendar: Equatable, Sendable {
        /// 3 个完整自然季度 + 本季至今，旧到新。
        public let quarters: [CompletenessQuarter]
        public let futureExcluded: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessQuarterlyNote =
        "覆盖完整度是睡眠、步数、静息心率、HRV 四类日指标有记录天数"
        + "占该季完整天数的平均占比，只说明记录覆盖，不是健康分数；"
        + "只算完整日，今天未走完不计，本季只算到昨日、"
        + "不能与整季直接比。季与季的差不证明身体变化；没记录不等于"
        + "没发生，覆盖低不等于不正常。季内逐月差只提示记录习惯。"

    /// 完整度相差多少个百分点才说有变化（同五至八期口径）。
    public static let quarterlyChangeThresholdPercent = 5

    public static func completenessQuarterlyCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessQuarterlyCalendar {
        let windows = quarterWindows(now: now, calendar: calendar)
        let quarters = windows.map { window -> CompletenessQuarter in
            let counts = categoryDays(inputs, from: window.start,
                                      to: window.completeEnd,
                                      calendar: calendar)
            var recordedAll = Set<Date>()
            for values in categories(inputs) {
                recordedAll.formUnion(recordedDaySet(
                    values, from: window.start, to: window.completeEnd,
                    calendar: calendar))
            }
            let ratioAll = ratio(counts: counts, days: window.completeDayCount)
            let monthPercents: [Int?] = monthBounds(window, calendar: calendar)
                .map { start, end in
                    let days = max(0, calendar.dateComponents(
                        [.day], from: start, to: end).day ?? 0)
                    guard days > 0 else { return nil }
                    let monthCounts = categoryDays(
                        inputs, from: start, to: end, calendar: calendar)
                    return Int((ratio(counts: monthCounts, days: days)
                        * 100).rounded())
                }
            let monthText = ["首月", "次月", "末月"].enumerated()
                .compactMap { index, name in
                    monthPercents[index].map { "\(name) \($0)%" }
                }.joined(separator: "、")
            let percent = Int((ratioAll * 100).rounded())
            let line: String
            if window.completeDayCount == 0 {
                line = "\(window.label)：本季还没有完整日，先不算完整度。"
            } else if recordedAll.isEmpty {
                line = "\(window.label)：\(window.completeDayCount) 个完整日"
                    + "暂无可读取记录，覆盖完整度 0%；暂无不等于正常。"
            } else {
                line = "\(window.label)：覆盖完整度 \(percent)%"
                    + "（\(window.completeDayCount) 个完整日里 "
                    + "\(recordedAll.count) 天至少一类有记录；"
                    + "季内\(monthText)）。"
            }
            return CompletenessQuarter(
                quarterStart: window.start, label: window.label,
                isCurrentQuarter: window.isCurrentQuarter,
                completeDayCount: window.completeDayCount,
                coverageRatio: ratioAll, monthPercents: monthPercents,
                recordedDays: recordedAll.count, line: line)
        }

        let complete = Array(quarters.dropLast())
        let summary: String
        if complete.allSatisfy({ $0.recordedDays == 0 }) {
            summary = "最近 3 个完整季度暂无可读取记录，"
                + "先逐季列出；暂无不等于正常。"
        } else {
            let recent = complete[complete.count - 1].coveragePercent
            let prior = complete[complete.count - 2].coveragePercent
            let diff = recent - prior
            if diff >= quarterlyChangeThresholdPercent {
                summary = "最近一个完整季度覆盖完整度 \(recent)%，"
                    + "比上一个完整季度（\(prior)%）高约 \(diff) 个百分点。"
                    + "这只说明记录覆盖变化，不代表健康变好或变差。"
            } else if diff <= -quarterlyChangeThresholdPercent {
                summary = "最近一个完整季度覆盖完整度 \(recent)%，"
                    + "比上一个完整季度（\(prior)%）低约 \(-diff) 个百分点。"
                    + "这只说明记录覆盖变化，不代表健康变好或变差。"
            } else {
                summary = "最近一个完整季度覆盖完整度 \(recent)%，"
                    + "与上一个完整季度（\(prior)%）基本接近。"
                    + "这只说明记录覆盖，不代表健康好坏。"
            }
        }
        let futureExcluded = categories(inputs)
            .reduce(0) { $0 + $1.filter { $0.date > now }.count }
        return CompletenessQuarterlyCalendar(
            quarters: quarters, futureExcluded: futureExcluded,
            summaryLine: futureExcluded > 0
                ? summary + "另有 \(futureExcluded) 条记录时间在未来，未计入。"
                : summary,
            note: completenessQuarterlyNote)
    }

    // MARK: - 归档季度

    public struct QuarterArchive: Identifiable, Equatable, Sendable {
        public let quarterStart: Date
        public let label: String
        public let isCurrentQuarter: Bool
        public let sleepDays: Int
        public let stepsDays: Int
        public let restingDays: Int
        public let hrvDays: Int
        /// 季内首月/次月/末月至少一类有记录的天数。
        public let monthRecordedDays: [Int]
        /// 把脉次数（只展示，不作归档门槛，没测不挡归档）。
        public let pulseCount: Int
        public let status: ReportDeepeningPhase3.ArchiveStatus
        public let line: String
        public var id: Date { quarterStart }
    }

    public struct ArchiveQuarterlyCalendar: Equatable, Sendable {
        /// 3 个完整自然季度 + 本季至今，旧到新。
        public let quarters: [QuarterArchive]
        public let summaryLine: String
        public let note: String
    }

    public static let archiveQuarterlyNote =
        "归档季度只核对本机已有记录的覆盖情况，不生成新文件、不上传；"
        + "只算完整日，本季未过完不判可归档、不能与整季"
        + "直接比。没记录不等于没发生，暂无不等于正常。"
        + "把脉次数只展示、不作归档门槛。"

    /// 单类日指标在一个完整季度里至少需要的有记录天数
    /// （月度口径 14 天/月 × 3 个月）。
    public static let minimumDaysPerCategoryPerQuarter = 42
    /// 四类日指标里至少几类达标才算可归档（同月度口径）。
    public static let minimumCategoriesForQuarterlyArchive = 3

    public static func archiveQuarterlyCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveQuarterlyCalendar {
        let windows = quarterWindows(now: now, calendar: calendar)
        let quarters = windows.map { window -> QuarterArchive in
            let counts = categoryDays(inputs, from: window.start,
                                      to: window.completeEnd,
                                      calendar: calendar)
            let monthRecordedDays = monthBounds(window, calendar: calendar)
                .map { start, end -> Int in
                    var days = Set<Date>()
                    for values in categories(inputs) {
                        days.formUnion(recordedDaySet(
                            values, from: start, to: end, calendar: calendar))
                    }
                    return days.count
                }
            let pulseCount = inputs.pulseSessions.filter {
                $0.date >= window.start && $0.date < window.completeEnd
            }.count
            let covered = counts.filter {
                $0 >= minimumDaysPerCategoryPerQuarter
            }.count
            let status: ReportDeepeningPhase3.ArchiveStatus
            if !window.isCurrentQuarter
                && covered >= minimumCategoriesForQuarterlyArchive {
                status = .ready
            } else if counts.contains(where: { $0 > 0 }) || pulseCount > 0 {
                status = .partial
            } else {
                status = .missing
            }
            let line: String
            if status == .missing {
                line = window.isCurrentQuarter
                    ? "\(window.label)：本季完整日里暂无可读取记录；暂无不等于正常。"
                    : "\(window.label)：暂无可读取记录，先不下结论；暂无不等于正常。"
            } else {
                line = "\(window.label)：\(status.label) · 睡眠 \(counts[0]) 天、"
                    + "步数 \(counts[1]) 天、静息心率 \(counts[2]) 天、"
                    + "HRV \(counts[3]) 天、把脉 \(pulseCount) 次"
                    + (window.isCurrentQuarter
                        ? "（算到昨日完整日，季末再归档）。"
                        : "（四类日指标 \(covered) 类满 "
                            + "\(minimumDaysPerCategoryPerQuarter) 天；"
                            + "季内三月至少一类有记录 "
                            + "\(monthRecordedDays.map(String.init).joined(separator: "/")) 天）。")
            }
            return QuarterArchive(
                quarterStart: window.start, label: window.label,
                isCurrentQuarter: window.isCurrentQuarter,
                sleepDays: counts[0], stepsDays: counts[1],
                restingDays: counts[2], hrvDays: counts[3],
                monthRecordedDays: monthRecordedDays,
                pulseCount: pulseCount, status: status, line: line)
        }

        let complete = Array(quarters.dropLast())
        let summary: String
        if complete.allSatisfy({ $0.status == .missing }) {
            summary = "最近 3 个完整季度暂无可归档或部分季度，"
                + "先逐季列出；暂无不等于正常。"
        } else {
            let readyCount = complete.filter { $0.status == .ready }.count
            let latest = complete[complete.count - 1]
            summary = "最近 3 个完整季度里 \(readyCount) 个可归档，"
                + "最近一个完整季度为\(latest.status.label)。"
                + "这只说明记录覆盖，不代表健康好坏。"
        }
        return ArchiveQuarterlyCalendar(
            quarters: quarters, summaryLine: summary,
            note: archiveQuarterlyNote)
    }
}
