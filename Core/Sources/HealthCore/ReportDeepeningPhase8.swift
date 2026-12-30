import Foundation

/// Build 114 线A：报告八期纯逻辑。
/// 完整度月历（6 个完整自然月 + 本月至今完整日的四类日指标覆盖
/// 完整度逐月，含上下半月拆分）与归档月历（同窗口逐月可归档构成）。
/// 口径同报告一至七期：只算完整日（今天未走完不计，本月只算到
/// 昨日、不与整月直接比）；无记录不按零、不等于没发生，暂无不等于
/// 正常；覆盖完整度只说明记录覆盖，不是健康分数，不判断好坏、
/// 不作诊断、无合成总分。归档只核对本机已有记录，不生成新文件、
/// 不上传；把脉次数只展示、不作归档门槛。主睡眠数据源为近 186 天
/// 月历窗，最早完整月的睡眠天数可能被低估，页面须明示。
public enum ReportDeepeningPhase8 {

    // MARK: - 共用月窗口

    /// 月窗口：6 个完整自然月 + 本月至今（旧到新）。
    private struct MonthWindow {
        let start: Date
        /// 完整日截止（不含）：整月为下月 1 日，本月为今天零点。
        let completeEnd: Date
        let isCurrentMonth: Bool
        let completeDayCount: Int
        let label: String
    }

    private static func monthWindows(now: Date, calendar: Calendar) -> [MonthWindow] {
        let today = calendar.startOfDay(for: now)
        let currentStart = calendar.dateInterval(of: .month, for: now)?.start ?? today
        return (0...6).reversed().map { monthsAgo in
            let start = calendar.date(byAdding: .month, value: -monthsAgo,
                                      to: currentStart) ?? currentStart
            let isCurrent = monthsAgo == 0
            let end = isCurrent ? today
                : (calendar.date(byAdding: .month, value: 1, to: start) ?? start)
            let dayCount = max(0, calendar.dateComponents(
                [.day], from: start, to: end).day ?? 0)
            let year = calendar.component(.year, from: start)
            let month = calendar.component(.month, from: start)
            let label = isCurrent ? "本月至今（\(year)年\(month)月）"
                : "\(year)年\(month)月"
            return MonthWindow(start: start, completeEnd: end,
                               isCurrentMonth: isCurrent,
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

    private static func categoryDays(
        _ inputs: WeeklyHealthSummary.Inputs,
        in window: MonthWindow, calendar: Calendar) -> [Int] {
        [inputs.sleepHours, inputs.steps,
         inputs.restingHeartRate, inputs.hrvSDNN]
            .map {
                recordedDaySet($0, from: window.start,
                               to: window.completeEnd,
                               calendar: calendar).count
            }
    }

    private static func futureCount(
        _ inputs: WeeklyHealthSummary.Inputs, now: Date) -> Int {
        [inputs.sleepHours, inputs.steps,
         inputs.restingHeartRate, inputs.hrvSDNN]
            .reduce(0) { $0 + $1.filter { $0.date > now }.count }
    }

    // MARK: - 完整度月历

    public struct CompletenessMonth: Identifiable, Equatable, Sendable {
        public let monthStart: Date
        public let label: String
        public let isCurrentMonth: Bool
        /// 该月完整天数（整月为当月天数，本月为 1 日到昨日的完整日数）。
        public let completeDayCount: Int
        /// 四类日指标有记录天数占该月完整天数的平均占比（0–1，逐类封顶）。
        public let coverageRatio: Double
        public var coveragePercent: Int {
            Int((coverageRatio * 100).rounded())
        }
        /// 上半月（1–15 日）覆盖完整度占比；无完整日时为 0。
        public let firstHalfRatio: Double
        public var firstHalfPercent: Int {
            Int((firstHalfRatio * 100).rounded())
        }
        /// 下半月（16 日至月末）覆盖完整度占比；无完整日时为 0。
        public let secondHalfRatio: Double
        public var secondHalfPercent: Int {
            Int((secondHalfRatio * 100).rounded())
        }
        /// 至少一类有记录的天数。
        public let recordedDays: Int
        public let line: String
        public var id: Date { monthStart }
    }

    public struct CompletenessMonthlyCalendar: Equatable, Sendable {
        /// 6 个完整自然月 + 本月至今，旧到新。
        public let months: [CompletenessMonth]
        public let futureExcluded: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessMonthlyNote =
        "覆盖完整度是睡眠、步数、静息心率、HRV 四类日指标有记录天数"
        + "占该月完整天数的平均占比，只说明记录覆盖，不是健康分数；"
        + "只算完整日，今天未走完不计，本月只算到昨日、"
        + "不能与整月直接比。月与月的差不证明身体变化；没记录不等于"
        + "没发生，覆盖低不等于不正常。上下半月差只提示记录习惯。"

    /// 完整度相差多少个百分点才说有变化（同五至七期口径）。
    public static let monthlyChangeThresholdPercent = 5

    public static func completenessMonthlyCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessMonthlyCalendar {
        let windows = monthWindows(now: now, calendar: calendar)
        let categories = [inputs.sleepHours, inputs.steps,
                          inputs.restingHeartRate, inputs.hrvSDNN]
        let months = windows.map { window -> CompletenessMonth in
            let counts = categoryDays(inputs, in: window, calendar: calendar)
            var recordedDaySetAll = Set<Date>()
            for values in categories {
                recordedDaySetAll.formUnion(recordedDaySet(
                    values, from: window.start, to: window.completeEnd,
                    calendar: calendar))
            }
            func ratio(counts: [Int], days: Int) -> Double {
                guard days > 0 else { return 0 }
                return counts.reduce(0.0) {
                    $0 + min(1.0, Double($1) / Double(days))
                } / Double(counts.count)
            }
            let ratioAll = ratio(counts: counts, days: window.completeDayCount)
            // 上下半月：上半月完整日为 1–15 日中已走完部分。
            let midStart = calendar.date(byAdding: .day, value: 15,
                                         to: window.start) ?? window.start
            let firstEnd = min(midStart, window.completeEnd)
            let firstDays = max(0, calendar.dateComponents(
                [.day], from: window.start, to: firstEnd).day ?? 0)
            let secondDays = max(0, window.completeDayCount - firstDays)
            let firstCounts = categories.map {
                recordedDaySet($0, from: window.start, to: firstEnd,
                               calendar: calendar).count
            }
            let secondCounts = categories.map {
                recordedDaySet($0, from: firstEnd, to: window.completeEnd,
                               calendar: calendar).count
            }
            let firstRatio = ratio(counts: firstCounts, days: firstDays)
            let secondRatio = ratio(counts: secondCounts, days: secondDays)
            let percent = Int((ratioAll * 100).rounded())
            let line: String
            if window.completeDayCount == 0 {
                line = "\(window.label)：本月还没有完整日，先不算完整度。"
            } else if recordedDaySetAll.isEmpty {
                line = "\(window.label)：\(window.completeDayCount) 个完整日"
                    + "暂无可读取记录，覆盖完整度 0%；暂无不等于正常。"
            } else {
                line = "\(window.label)：覆盖完整度 \(percent)%"
                    + "（\(window.completeDayCount) 个完整日里 "
                    + "\(recordedDaySetAll.count) 天至少一类有记录；"
                    + "上半月 \(Int((firstRatio * 100).rounded()))%、"
                    + "下半月 \(Int((secondRatio * 100).rounded()))%）。"
            }
            return CompletenessMonth(
                monthStart: window.start, label: window.label,
                isCurrentMonth: window.isCurrentMonth,
                completeDayCount: window.completeDayCount,
                coverageRatio: ratioAll,
                firstHalfRatio: firstRatio, secondHalfRatio: secondRatio,
                recordedDays: recordedDaySetAll.count, line: line)
        }

        let complete = Array(months.dropLast())
        func pooledPercent(_ slice: ArraySlice<CompletenessMonth>) -> Int {
            let days = slice.reduce(0) { $0 + $1.completeDayCount }
            guard days > 0 else { return 0 }
            let weighted = slice.reduce(0.0) {
                $0 + $1.coverageRatio * Double($1.completeDayCount)
            }
            return Int((weighted / Double(days) * 100).rounded())
        }
        let summary: String
        if complete.allSatisfy({ $0.recordedDays == 0 }) {
            summary = "最近 6 个完整月暂无可读取记录，"
                + "先逐月列出；暂无不等于正常。"
        } else {
            let recent = pooledPercent(complete.suffix(3))
            let prior = pooledPercent(complete.prefix(3))
            let diff = recent - prior
            if diff >= monthlyChangeThresholdPercent {
                summary = "最近 3 个完整月覆盖完整度 \(recent)%，"
                    + "比此前 3 个月（\(prior)%）高约 \(diff) 个百分点。"
                    + "这只说明记录覆盖变化，不代表健康变好或变差。"
            } else if diff <= -monthlyChangeThresholdPercent {
                summary = "最近 3 个完整月覆盖完整度 \(recent)%，"
                    + "比此前 3 个月（\(prior)%）低约 \(-diff) 个百分点。"
                    + "这只说明记录覆盖变化，不代表健康变好或变差。"
            } else {
                summary = "最近 3 个完整月覆盖完整度 \(recent)%，"
                    + "与此前 3 个月（\(prior)%）基本接近。"
                    + "这只说明记录覆盖，不代表健康好坏。"
            }
        }
        let futureExcluded = futureCount(inputs, now: now)
        return CompletenessMonthlyCalendar(
            months: months, futureExcluded: futureExcluded,
            summaryLine: futureExcluded > 0
                ? summary + "另有 \(futureExcluded) 条记录时间在未来，未计入。"
                : summary,
            note: completenessMonthlyNote)
    }

    // MARK: - 归档月历

    public struct MonthArchive: Identifiable, Equatable, Sendable {
        public let monthStart: Date
        public let label: String
        public let isCurrentMonth: Bool
        public let sleepDays: Int
        public let stepsDays: Int
        public let restingDays: Int
        public let hrvDays: Int
        /// 把脉次数（只展示，不作归档门槛，没测不挡归档）。
        public let pulseCount: Int
        public let status: ReportDeepeningPhase3.ArchiveStatus
        public let line: String
        public var id: Date { monthStart }
    }

    public struct ArchiveMonthlyCalendar: Equatable, Sendable {
        /// 6 个完整自然月 + 本月至今，旧到新。
        public let months: [MonthArchive]
        public let summaryLine: String
        public let note: String
    }

    public static let archiveMonthlyNote =
        "归档月历只核对本机已有记录的覆盖情况，不生成新文件、不上传；"
        + "只算完整日，本月未过完不判可归档、不能与整月"
        + "直接比。没记录不等于没发生，暂无不等于正常。"
        + "把脉次数只展示、不作归档门槛。"

    /// 单类日指标在一个完整月里至少需要的有记录天数（同三期月度口径）。
    public static let minimumDaysPerCategoryPerMonth = 14
    /// 四类日指标里至少几类达标才算可归档（同月度口径）。
    public static let minimumCategoriesForMonthlyArchive = 3

    public static func archiveMonthlyCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveMonthlyCalendar {
        let windows = monthWindows(now: now, calendar: calendar)
        let months = windows.map { window -> MonthArchive in
            let counts = categoryDays(inputs, in: window, calendar: calendar)
            let pulseCount = inputs.pulseSessions.filter {
                $0.date >= window.start && $0.date < window.completeEnd
            }.count
            let covered = counts.filter {
                $0 >= minimumDaysPerCategoryPerMonth
            }.count
            let status: ReportDeepeningPhase3.ArchiveStatus
            if !window.isCurrentMonth
                && covered >= minimumCategoriesForMonthlyArchive {
                status = .ready
            } else if counts.contains(where: { $0 > 0 }) || pulseCount > 0 {
                status = .partial
            } else {
                status = .missing
            }
            let line: String
            if status == .missing {
                line = window.isCurrentMonth
                    ? "\(window.label)：本月完整日里暂无可读取记录；暂无不等于正常。"
                    : "\(window.label)：暂无可读取记录，先不下结论；暂无不等于正常。"
            } else {
                line = "\(window.label)：\(status.label) · 睡眠 \(counts[0]) 天、"
                    + "步数 \(counts[1]) 天、静息心率 \(counts[2]) 天、"
                    + "HRV \(counts[3]) 天、把脉 \(pulseCount) 次"
                    + (window.isCurrentMonth
                        ? "（算到昨日完整日，月末再归档）。"
                        : "（四类日指标 \(covered) 类满 "
                            + "\(minimumDaysPerCategoryPerMonth) 天）。")
            }
            return MonthArchive(
                monthStart: window.start, label: window.label,
                isCurrentMonth: window.isCurrentMonth,
                sleepDays: counts[0], stepsDays: counts[1],
                restingDays: counts[2], hrvDays: counts[3],
                pulseCount: pulseCount, status: status, line: line)
        }

        let complete = Array(months.dropLast())
        let summary: String
        if complete.allSatisfy({ $0.status == .missing }) {
            summary = "最近 6 个完整月暂无可归档或部分月，"
                + "先逐月列出；暂无不等于正常。"
        } else {
            let recentReady = complete.suffix(3)
                .filter { $0.status == .ready }.count
            let priorReady = complete.prefix(3)
                .filter { $0.status == .ready }.count
            let comparison: String
            if recentReady > priorReady {
                comparison = "比此前 3 个月多 \(recentReady - priorReady) 个"
            } else if recentReady < priorReady {
                comparison = "比此前 3 个月少 \(priorReady - recentReady) 个"
            } else {
                comparison = "与此前 3 个月一样多"
            }
            summary = "最近 3 个完整月里 \(recentReady) 个可归档，"
                + comparison + "。这只说明记录覆盖，不代表健康好坏。"
        }
        return ArchiveMonthlyCalendar(
            months: months, summaryLine: summary, note: archiveMonthlyNote)
    }
}
