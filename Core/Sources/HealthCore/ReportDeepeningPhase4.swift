import Foundation

/// Build 94 线A：报告四期纯逻辑。
/// 年度归档清单（本年完整月 + 去年全年逐月核对汇总）与
/// 导出完整度趋势（最近 6 个完整月逐月覆盖完整度 + 本机导出次数）。
/// 口径同报告一至三期：完整月才进清单，本月只算到昨日完整日、
/// 单列不与整月比；无记录不按零、不等于没发生，暂无不等于正常；
/// 只整理覆盖情况，不判断好坏、不作诊断、无合成总分。覆盖完整度
/// 是四类日指标有记录天数占当月天数的平均占比，只说明记录覆盖，
/// 不是健康分数。归档清单只核对本机已有记录，不生成新文件、不上传；
/// 导出次数只记本机生成过文件，不说明已分享或已保存到别处。
public enum ReportDeepeningPhase4 {

    // MARK: - 年度归档清单

    public struct YearArchive: Identifiable, Equatable, Sendable {
        public let year: Int
        /// 是否本年（本年只含已走完的完整月，本月另行单列）。
        public let isCurrentYear: Bool
        /// 该年完整月，最新在前。
        public let months: [ReportDeepeningPhase3.MonthArchive]
        public let readyCount: Int
        public let partialCount: Int
        public let missingCount: Int
        /// 该年完整月内把脉总次数（只展示，不作归档门槛）。
        public let pulseTotal: Int
        public let summaryLine: String
        public var id: Int { year }
        public var title: String {
            "\(year) 年" + (isCurrentYear ? "（完整月）" : "（全年）")
        }
    }

    public struct YearlyArchiveChecklist: Equatable, Sendable {
        /// 本年、去年，最新在前。
        public let years: [YearArchive]
        /// 本月至今（完整日口径，算到昨日），单列不与整月比。
        public let currentMonth: ReportDeepeningPhase3.MonthArchive
        public let summaryLine: String
        public let note: String
    }

    public static let yearlyArchiveNote =
        "年度归档清单只核对本机已有记录的覆盖情况，不生成新文件、不上传；"
        + "没记录不等于没发生，暂无不等于正常。把脉次数只展示、不作归档门槛。"
        + "主睡眠按近 186 天月历窗整理，更早月份睡眠天数会偏少，只标部分、不当没有记录。"

    public static func yearlyArchiveChecklist(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> YearlyArchiveChecklist {
        let currentYear = calendar.component(.year, from: now)
        let currentMonth = calendar.component(.month, from: now)
        // 取足够多完整月覆盖去年 1 月：本年已走完 (currentMonth - 1) 个
        // 完整月，再加去年 12 个。
        let checklist = ReportDeepeningPhase3.monthlyArchiveChecklist(
            inputs, now: now, calendar: calendar,
            monthCount: currentMonth - 1 + 12)

        func yearArchive(_ year: Int, isCurrent: Bool) -> YearArchive {
            let months = checklist.months.filter { $0.year == year }
            let ready = months.filter { $0.status == .ready }.count
            let partial = months.filter { $0.status == .partial }.count
            let missing = months.filter { $0.status == .missing }.count
            let pulse = months.reduce(0) { $0 + $1.pulseCount }
            let summary: String
            if months.isEmpty {
                summary = "\(year) 年还没有走完的完整月，本月月底再归档。"
            } else {
                var parts = ["\(year) 年 \(months.count) 个完整月：\(ready) 个可归档"]
                if partial > 0 { parts.append("\(partial) 个部分") }
                if missing > 0 { parts.append("\(missing) 个暂无") }
                summary = parts.joined(separator: "、")
                    + "；把脉共 \(pulse) 次。缺失不等于正常。"
            }
            return YearArchive(
                year: year, isCurrentYear: isCurrent, months: months,
                readyCount: ready, partialCount: partial,
                missingCount: missing, pulseTotal: pulse,
                summaryLine: summary)
        }

        let years = [yearArchive(currentYear, isCurrent: true),
                     yearArchive(currentYear - 1, isCurrent: false)]
        let summary = years.map(\.summaryLine).joined(separator: " ")
            + " 本月还在进行，月底再归档。"
        return YearlyArchiveChecklist(
            years: years, currentMonth: checklist.currentMonth,
            summaryLine: summary, note: yearlyArchiveNote)
    }

    // MARK: - 导出完整度趋势

    public struct MonthCompleteness: Identifiable, Equatable, Sendable {
        public let year: Int
        public let month: Int
        /// 当月天数。
        public let daysInMonth: Int
        /// 四类日指标有记录天数占当月天数的平均占比（0–1，逐类封顶）。
        public let coverageRatio: Double
        /// 覆盖完整度百分比（四舍五入到整数）。
        public var coveragePercent: Int {
            Int((coverageRatio * 100).rounded())
        }
        /// 满 14 天的日指标类别数（0–4，同三期归档门槛）。
        public let coveredCategories: Int
        /// 该月本机导出 PDF 次数（只记生成过文件）。
        public let exportCount: Int
        public let line: String
        public var id: String { "\(year)-\(month)" }
        public var title: String { "\(year) 年 \(month) 月" }
    }

    public struct ExportCompletenessTrend: Equatable, Sendable {
        /// 最近完整月，最新在前。
        public let months: [MonthCompleteness]
        /// 近 3 个完整月平均覆盖完整度百分比；不足 3 个月为 nil。
        public let recentAveragePercent: Int?
        /// 此前 3 个完整月平均覆盖完整度百分比；不足为 nil。
        public let earlierAveragePercent: Int?
        /// 未来日期的导出记录数（不计入逐月次数）。
        public let futureExportCount: Int
        public let summaryLine: String
        public let note: String
    }

    public static let exportCompletenessNote =
        "覆盖完整度是睡眠、步数、静息心率、HRV 四类日指标有记录天数"
        + "占当月天数的平均占比，只说明记录覆盖，不是健康分数；"
        + "没记录不等于没发生，覆盖低不等于不正常。"
        + "导出次数只记本机生成过文件，不说明已分享或已保存到别处。"
        + "主睡眠按近 186 天月历窗整理，更早月份覆盖会偏低。"

    /// 趋势判定需要的最少完整月数（近 3 vs 此前 3）。
    public static let trendMonthCount = 6
    /// 平均覆盖完整度相差多少个百分点才说有变化。
    public static let trendChangeThresholdPercent = 5

    public static func exportCompletenessTrend(
        _ inputs: WeeklyHealthSummary.Inputs,
        exportRecords: [ReportDeepeningPhase3.ExportRecord],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportCompletenessTrend {
        let todayStart = calendar.startOfDay(for: now)
        let currentMonthStart = calendar.date(
            from: calendar.dateComponents([.year, .month], from: todayStart))
            ?? todayStart
        let futureExports = exportRecords.filter { $0.date > now }.count

        var months: [MonthCompleteness] = []
        for offset in 1...trendMonthCount {
            guard let start = calendar.date(
                byAdding: .month, value: -offset, to: currentMonthStart),
                  let end = calendar.date(byAdding: .month, value: 1, to: start)
            else { continue }
            let daysInMonth = max(
                1, calendar.dateComponents([.day], from: start, to: end).day ?? 1)
            func recordedDays(_ values: [WeeklyHealthSummary.DayValue]) -> Int {
                var days = Set<Date>()
                for value in values where value.value.isFinite && value.value > 0 {
                    let day = calendar.startOfDay(for: value.date)
                    if day >= start && day < end { days.insert(day) }
                }
                return days.count
            }
            let categories = [
                recordedDays(inputs.sleepHours),
                recordedDays(inputs.steps),
                recordedDays(inputs.restingHeartRate),
                recordedDays(inputs.hrvSDNN),
            ]
            let ratio = categories.reduce(0.0) {
                $0 + min(1.0, Double($1) / Double(daysInMonth))
            } / Double(categories.count)
            let covered = categories.filter {
                $0 >= ReportDeepeningPhase3.minimumDaysPerCategory
            }.count
            let exports = exportRecords.filter {
                $0.date >= start && $0.date < end && $0.date <= now
            }.count
            let year = calendar.component(.year, from: start)
            let month = calendar.component(.month, from: start)
            let percent = Int((ratio * 100).rounded())
            let line: String
            if categories.allSatisfy({ $0 == 0 }) {
                line = "\(year) 年 \(month) 月：暂无可读取记录，覆盖完整度 0%，"
                    + "本机导出 \(exports) 次；暂无不等于正常。"
            } else {
                line = "\(year) 年 \(month) 月：覆盖完整度 \(percent)%"
                    + "（四类日指标 \(covered) 类满 "
                    + "\(ReportDeepeningPhase3.minimumDaysPerCategory) 天），"
                    + "本机导出 \(exports) 次。"
            }
            months.append(MonthCompleteness(
                year: year, month: month, daysInMonth: daysInMonth,
                coverageRatio: ratio, coveredCategories: covered,
                exportCount: exports, line: line))
        }

        func averagePercent(_ slice: ArraySlice<MonthCompleteness>) -> Int? {
            guard slice.count == 3 else { return nil }
            let mean = slice.reduce(0.0) { $0 + $1.coverageRatio } / 3
            return Int((mean * 100).rounded())
        }
        let recent = averagePercent(months.prefix(3))
        let earlier = averagePercent(months.dropFirst(3).prefix(3))

        let summary: String
        if months.allSatisfy({ $0.coverageRatio == 0 }) {
            summary = "最近 \(months.count) 个完整月暂无可读取记录，"
                + "先不判断完整度趋势；暂无不等于正常。"
        } else if let recent, let earlier {
            let diff = recent - earlier
            if diff >= trendChangeThresholdPercent {
                summary = "近 3 个完整月平均覆盖完整度 \(recent)%，"
                    + "比此前 3 个月（\(earlier)%）更完整；"
                    + "这只说明记录覆盖变多，不代表健康变好。"
            } else if diff <= -trendChangeThresholdPercent {
                summary = "近 3 个完整月平均覆盖完整度 \(recent)%，"
                    + "比此前 3 个月（\(earlier)%）更少；"
                    + "这只说明记录覆盖变少，不代表健康变差，"
                    + "没记录不等于没发生。"
            } else {
                summary = "近 3 个完整月平均覆盖完整度 \(recent)%，"
                    + "与此前 3 个月（\(earlier)%）基本接近。"
            }
        } else {
            summary = "完整月不足 \(trendMonthCount) 个，先逐月列出，"
                + "暂不判断完整度趋势。"
        }
        return ExportCompletenessTrend(
            months: months, recentAveragePercent: recent,
            earlierAveragePercent: earlier,
            futureExportCount: futureExports,
            summaryLine: summary, note: exportCompletenessNote)
    }
}
