import Foundation

/// Build 124 线A：报告十期纯逻辑。
/// 完整度年度（上一个完整自然年 + 本年至今完整日的四类日指标覆盖
/// 完整度逐年，含年内四季拆分）与归档年度（同窗口逐年可归档构成）。
/// 年度口径同 Build 120：本年还没过完，单独列出不与整年比，
/// 两年不直接比多少。口径同报告一至九期：只算完整日（今天未走完
/// 不计，本年只算到昨日）；无记录不按零、不等于没发生，暂无不等于
/// 正常；覆盖完整度只说明记录覆盖，不是健康分数，不判断好坏、
/// 不作诊断、无合成总分。归档只核对本机已有记录，不生成新文件、
/// 不上传；把脉次数只展示、不作归档门槛。主睡眠数据源为近 186 天
/// 月历窗，上一年的睡眠天数可能被低估，页面须明示；其余三类为
/// 近 731 天长窗趋势，可覆盖上一个完整自然年。
public enum ReportDeepeningPhase10 {

    // MARK: - 共用年窗口

    /// 年窗口：上一个完整自然年 + 本年至今（旧到新）。
    private struct YearWindow {
        let start: Date
        /// 完整日截止（不含）：上一年为本年首日，本年为今天零点。
        let completeEnd: Date
        let isCurrentYear: Bool
        let completeDayCount: Int
        let label: String
    }

    private static func yearWindows(now: Date,
                                    calendar: Calendar) -> [YearWindow] {
        let today = calendar.startOfDay(for: now)
        var components = calendar.dateComponents([.year], from: now)
        components.month = 1
        components.day = 1
        let currentStart = calendar.date(from: components) ?? today
        return (0...1).reversed().map { yearsAgo in
            let start = calendar.date(byAdding: .year,
                                      value: -yearsAgo,
                                      to: currentStart) ?? currentStart
            let isCurrent = yearsAgo == 0
            let end = isCurrent ? today
                : (calendar.date(byAdding: .year, value: 1, to: start) ?? start)
            let dayCount = max(0, calendar.dateComponents(
                [.day], from: start, to: end).day ?? 0)
            let year = calendar.component(.year, from: start)
            let label = isCurrent ? "本年至今（\(year)年）" : "\(year)年"
            return YearWindow(start: start, completeEnd: end,
                              isCurrentYear: isCurrent,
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

    /// 年内四季边界（第 1–4 季度起止，末季截到完整日截止）。
    private static func quarterBounds(
        _ window: YearWindow, calendar: Calendar) -> [(Date, Date)] {
        (0..<4).map { offset in
            let start = calendar.date(byAdding: .month, value: offset * 3,
                                      to: window.start) ?? window.start
            let next = calendar.date(byAdding: .month, value: offset * 3 + 3,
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

    // MARK: - 完整度年度

    public struct CompletenessYear: Identifiable, Equatable, Sendable {
        public let yearStart: Date
        public let label: String
        public let isCurrentYear: Bool
        /// 该年完整天数（上一年为全年天数，本年为年初到昨日的完整日数）。
        public let completeDayCount: Int
        /// 四类日指标有记录天数占该年完整天数的平均占比（0–1，逐类封顶）。
        public let coverageRatio: Double
        public var coveragePercent: Int {
            Int((coverageRatio * 100).rounded())
        }
        /// 年内第 1–4 季度覆盖完整度百分比；该季尚无完整日时为 nil。
        public let quarterPercents: [Int?]
        /// 至少一类有记录的天数。
        public let recordedDays: Int
        public let line: String
        public var id: Date { yearStart }
    }

    public struct CompletenessAnnualCalendar: Equatable, Sendable {
        /// 上一个完整自然年 + 本年至今，旧到新。
        public let years: [CompletenessYear]
        public let futureExcluded: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessAnnualNote =
        "覆盖完整度是睡眠、步数、静息心率、HRV 四类日指标有记录天数"
        + "占该年完整天数的平均占比，只说明记录覆盖，不是健康分数；"
        + "只算完整日，今天未走完不计，本年只算到昨日、本年还没过完，"
        + "单独列出不与整年比，两年不直接比多少。逐年差不证明身体变化；"
        + "没记录不等于没发生，覆盖低不等于不正常。年内逐季差只提示记录习惯。"

    public static func completenessAnnualCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessAnnualCalendar {
        let windows = yearWindows(now: now, calendar: calendar)
        let years = windows.map { window -> CompletenessYear in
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
            let quarterPercents: [Int?] = quarterBounds(window, calendar: calendar)
                .map { start, end in
                    let days = max(0, calendar.dateComponents(
                        [.day], from: start, to: end).day ?? 0)
                    guard days > 0 else { return nil }
                    let quarterCounts = categoryDays(
                        inputs, from: start, to: end, calendar: calendar)
                    return Int((ratio(counts: quarterCounts, days: days)
                        * 100).rounded())
                }
            let quarterText = ["第1季度", "第2季度", "第3季度", "第4季度"]
                .enumerated()
                .compactMap { index, name in
                    quarterPercents[index].map { "\(name) \($0)%" }
                }.joined(separator: "、")
            let percent = Int((ratioAll * 100).rounded())
            let line: String
            if window.completeDayCount == 0 {
                line = "\(window.label)：本年还没有完整日，先不算完整度。"
            } else if recordedAll.isEmpty {
                line = "\(window.label)：\(window.completeDayCount) 个完整日"
                    + "暂无可读取记录，覆盖完整度 0%；暂无不等于正常。"
            } else {
                line = "\(window.label)：覆盖完整度 \(percent)%"
                    + "（\(window.completeDayCount) 个完整日里 "
                    + "\(recordedAll.count) 天至少一类有记录；"
                    + "年内\(quarterText)）。"
            }
            return CompletenessYear(
                yearStart: window.start, label: window.label,
                isCurrentYear: window.isCurrentYear,
                completeDayCount: window.completeDayCount,
                coverageRatio: ratioAll, quarterPercents: quarterPercents,
                recordedDays: recordedAll.count, line: line)
        }

        let previous = years[0]
        let current = years[1]
        let summary: String
        if current.completeDayCount == 0 {
            summary = "本年还没有完整日，先逐年列出；暂无不等于正常。"
        } else if previous.recordedDays == 0 && current.recordedDays == 0 {
            summary = "上一年与本年至今暂无可读取记录，"
                + "先逐年列出；暂无不等于正常。"
        } else if current.recordedDays == 0 {
            summary = "本年至今暂无可读取记录，上一年逐年列出；"
                + "本年还没过完，不与整年比，暂无不等于正常。"
        } else {
            summary = "本年至今覆盖完整度 \(current.coveragePercent)%"
                + "（算到昨日完整日），本年还没过完，"
                + "单独列出不与整年比，两年不直接比多少。"
                + "这只说明记录覆盖，不代表健康好坏。"
        }
        let futureExcluded = categories(inputs)
            .reduce(0) { $0 + $1.filter { $0.date > now }.count }
        return CompletenessAnnualCalendar(
            years: years, futureExcluded: futureExcluded,
            summaryLine: futureExcluded > 0
                ? summary + "另有 \(futureExcluded) 条记录时间在未来，未计入。"
                : summary,
            note: completenessAnnualNote)
    }

    // MARK: - 归档年度

    public struct YearArchive: Identifiable, Equatable, Sendable {
        public let yearStart: Date
        public let label: String
        public let isCurrentYear: Bool
        public let sleepDays: Int
        public let stepsDays: Int
        public let restingDays: Int
        public let hrvDays: Int
        /// 年内第 1–4 季度至少一类有记录的天数。
        public let quarterRecordedDays: [Int]
        /// 把脉次数（只展示，不作归档门槛，没测不挡归档）。
        public let pulseCount: Int
        public let status: ReportDeepeningPhase3.ArchiveStatus
        public let line: String
        public var id: Date { yearStart }
    }

    public struct ArchiveAnnualCalendar: Equatable, Sendable {
        /// 上一个完整自然年 + 本年至今，旧到新。
        public let years: [YearArchive]
        public let summaryLine: String
        public let note: String
    }

    public static let archiveAnnualNote =
        "归档年度只核对本机已有记录的覆盖情况，不生成新文件、不上传；"
        + "只算完整日，本年未过完不判可归档、不能与整年"
        + "直接比，两年不直接比多少。没记录不等于没发生，暂无不等于正常。"
        + "把脉次数只展示、不作归档门槛。"

    /// 单类日指标在一个完整自然年里至少需要的有记录天数
    /// （月度口径 14 天/月 × 12 个月）。
    public static let minimumDaysPerCategoryPerYear = 168
    /// 四类日指标里至少几类达标才算可归档（同月度口径）。
    public static let minimumCategoriesForAnnualArchive = 3

    public static func archiveAnnualCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveAnnualCalendar {
        let windows = yearWindows(now: now, calendar: calendar)
        let years = windows.map { window -> YearArchive in
            let counts = categoryDays(inputs, from: window.start,
                                      to: window.completeEnd,
                                      calendar: calendar)
            let quarterRecordedDays = quarterBounds(window, calendar: calendar)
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
                $0 >= minimumDaysPerCategoryPerYear
            }.count
            let status: ReportDeepeningPhase3.ArchiveStatus
            if !window.isCurrentYear
                && covered >= minimumCategoriesForAnnualArchive {
                status = .ready
            } else if counts.contains(where: { $0 > 0 }) || pulseCount > 0 {
                status = .partial
            } else {
                status = .missing
            }
            let line: String
            if status == .missing {
                line = window.isCurrentYear
                    ? "\(window.label)：本年完整日里暂无可读取记录；暂无不等于正常。"
                    : "\(window.label)：暂无可读取记录，先不下结论；暂无不等于正常。"
            } else {
                line = "\(window.label)：\(status.label) · 睡眠 \(counts[0]) 天、"
                    + "步数 \(counts[1]) 天、静息心率 \(counts[2]) 天、"
                    + "HRV \(counts[3]) 天、把脉 \(pulseCount) 次"
                    + (window.isCurrentYear
                        ? "（算到昨日完整日，年末再归档）。"
                        : "（四类日指标 \(covered) 类满 "
                            + "\(minimumDaysPerCategoryPerYear) 天；"
                            + "年内四季至少一类有记录 "
                            + "\(quarterRecordedDays.map(String.init).joined(separator: "/")) 天）。")
            }
            return YearArchive(
                yearStart: window.start, label: window.label,
                isCurrentYear: window.isCurrentYear,
                sleepDays: counts[0], stepsDays: counts[1],
                restingDays: counts[2], hrvDays: counts[3],
                quarterRecordedDays: quarterRecordedDays,
                pulseCount: pulseCount, status: status, line: line)
        }

        let previous = years[0]
        let current = years[1]
        let summary: String
        if previous.status == .missing && current.status == .missing {
            summary = "上一年与本年至今暂无可归档或部分年度，"
                + "先逐年列出；暂无不等于正常。"
        } else {
            summary = "上一个完整自然年为\(previous.status.label)；"
                + "本年还没过完不判可归档。"
                + "这只说明记录覆盖，不代表健康好坏。"
        }
        return ArchiveAnnualCalendar(
            years: years, summaryLine: summary,
            note: archiveAnnualNote)
    }
}
