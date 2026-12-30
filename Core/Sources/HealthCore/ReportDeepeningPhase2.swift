import Foundation

/// Build 84 线A：报告二期纯逻辑。
/// 季度趋势（近 90 个完整日 vs 再往前 90 个完整日）与年度回顾骨架
/// （本年 1 月 1 日至昨日 vs 去年同期）。口径同月报趋势：今天未走完
/// 不进窗；无记录日不按零进分母；记录天数不足只明说、不下结论；
/// 缺失不等于正常，只提示变化方向，不判断好坏、不作诊断、无合成总分。
/// 年度回顾是骨架整理：逐部分标已齐/部分/暂无，数据窗口以页面实际
/// 加载为准，窗口覆盖不到的时段不会被当成没有记录来下结论。
public enum ReportDeepeningPhase2 {

    // MARK: - 季度趋势

    public struct QuarterlyComparison: Identifiable, Equatable, Sendable {
        public let title: String
        public let recentDays: Int
        public let previousDays: Int
        public let recentValue: Double?
        public let previousValue: Double?
        public let percentChange: Double?
        public let sufficient: Bool
        public let detailLine: String
        public var id: String { title }
    }

    public static let quarterlyTrendNote =
        "对比窗为完整日（不含今天）；无记录日不按零计算。只提示变化，不判断好坏。"

    /// 每段至少需要的有记录天数（90 天窗约四分之一），少于此不下对比结论。
    public static let minimumDaysPerQuarter = 21

    public static func quarterlyComparisons(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> [QuarterlyComparison] {
        let todayStart = calendar.startOfDay(for: now)
        let recentStart = calendar.date(byAdding: .day, value: -90, to: todayStart) ?? todayStart
        let previousStart = calendar.date(byAdding: .day, value: -180, to: todayStart) ?? recentStart
        return comparisons(inputs, recentStart: recentStart, recentEnd: todayStart,
                           previousStart: previousStart, previousEnd: recentStart,
                           minimumDays: minimumDaysPerQuarter,
                           recentLabel: "近90天", previousLabel: "前90天",
                           calendar: calendar)
            .map { QuarterlyComparison(title: $0.title, recentDays: $0.recentDays,
                                       previousDays: $0.previousDays,
                                       recentValue: $0.recentValue,
                                       previousValue: $0.previousValue,
                                       percentChange: $0.percentChange,
                                       sufficient: $0.sufficient,
                                       detailLine: $0.detailLine) }
    }

    // MARK: - 年度回顾骨架

    public enum AnnualStatus: Equatable, Sendable {
        case ready, partial, missing
        public var label: String {
            switch self {
            case .ready: return "已齐"
            case .partial: return "部分"
            case .missing: return "暂无"
            }
        }
    }

    public struct AnnualSection: Identifiable, Equatable, Sendable {
        public let title: String
        public let status: AnnualStatus
        /// 本年至今有记录天数（把脉为次数）。
        public let currentDays: Int
        /// 去年同期有记录天数（把脉为次数）。
        public let previousDays: Int
        public let percentChange: Double?
        public let detailLine: String
        public var id: String { title }
        public var line: String { "\(title)：\(status.label) · \(detailLine)" }
    }

    public struct AnnualReview: Equatable, Sendable {
        public let year: Int
        public let sections: [AnnualSection]
        public let summaryLine: String
        public let note: String
    }

    public static let annualReviewNote =
        "年度回顾为骨架整理：本年 1 月 1 日至昨日与去年同期对照，"
        + "数据窗口以页面实际加载为准；缺失不等于正常，只提示变化，不判断好坏。"

    /// 年度对比每段至少需要的有记录天数，少于此只标部分、不算增幅。
    public static let minimumDaysPerYear = 30

    public static func annualReview(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> AnnualReview {
        let todayStart = calendar.startOfDay(for: now)
        let year = calendar.component(.year, from: todayStart)
        let yearStart = calendar.date(from: DateComponents(year: year, month: 1, day: 1))
            ?? todayStart
        let previousYearStart = calendar.date(byAdding: .year, value: -1, to: yearStart)
            ?? yearStart
        let previousEnd = calendar.date(byAdding: .year, value: -1, to: todayStart)
            ?? previousYearStart

        let rows = comparisons(inputs, recentStart: yearStart, recentEnd: todayStart,
                               previousStart: previousYearStart, previousEnd: previousEnd,
                               minimumDays: minimumDaysPerYear,
                               recentLabel: "本年至今", previousLabel: "去年同期",
                               calendar: calendar)
        let sections = rows.map { row -> AnnualSection in
            let status: AnnualStatus
            if row.sufficient {
                status = .ready
            } else if row.recentDays > 0 || row.previousDays > 0 {
                status = .partial
            } else {
                status = .missing
            }
            let detail: String
            if status == .missing {
                detail = row.title == "把脉次数"
                    ? "本年与去年同期都还没有把脉记录，测几次后这里会整理次数。"
                    : "本年与去年同期都暂无记录，先不下结论；暂无不等于正常。"
            } else {
                detail = row.detailLine
            }
            return AnnualSection(title: row.title, status: status,
                                 currentDays: row.recentDays,
                                 previousDays: row.previousDays,
                                 percentChange: row.percentChange,
                                 detailLine: detail)
        }
        let ready = sections.filter { $0.status == .ready }.count
        let partial = sections.filter { $0.status == .partial }.count
        let missing = sections.filter { $0.status == .missing }.count
        var parts = ["\(year) 年年度回顾骨架 \(sections.count) 个部分：\(ready) 已齐"]
        if partial > 0 { parts.append("\(partial) 部分") }
        if missing > 0 { parts.append("\(missing) 暂无") }
        return AnnualReview(year: year, sections: sections,
                            summaryLine: parts.joined(separator: "、") + "。缺失不等于正常。",
                            note: annualReviewNote)
    }

    // MARK: - 通用两窗对比

    private struct Row {
        let title: String
        let recentDays: Int
        let previousDays: Int
        let recentValue: Double?
        let previousValue: Double?
        let percentChange: Double?
        let sufficient: Bool
        let detailLine: String
    }

    private enum DailyAggregation { case maximum, median }
    private enum SummaryStatistic { case mean, median }

    private static func comparisons(
        _ inputs: WeeklyHealthSummary.Inputs,
        recentStart: Date, recentEnd: Date,
        previousStart: Date, previousEnd: Date,
        minimumDays: Int,
        recentLabel: String, previousLabel: String,
        calendar: Calendar
    ) -> [Row] {
        func dailyValues(_ values: [WeeklyHealthSummary.DayValue],
                         aggregation: DailyAggregation)
            -> (recent: [Double], previous: [Double]) {
            var byDay: [Date: [Double]] = [:]
            for value in values where value.value.isFinite && value.value > 0 {
                let day = calendar.startOfDay(for: value.date)
                let inRecent = day >= recentStart && day < recentEnd
                let inPrevious = day >= previousStart && day < previousEnd
                guard inRecent || inPrevious else { continue }
                byDay[day, default: []].append(value.value)
            }
            var recent: [Double] = []
            var previous: [Double] = []
            for (day, dayValues) in byDay {
                let daily: Double?
                switch aggregation {
                case .maximum: daily = dayValues.max()
                case .median: daily = median(dayValues)
                }
                guard let daily else { continue }
                if day >= recentStart && day < recentEnd {
                    recent.append(daily)
                } else {
                    previous.append(daily)
                }
            }
            return (recent, previous)
        }

        func compare(title: String, unit: String, digits: Int,
                     values: [WeeklyHealthSummary.DayValue],
                     aggregation: DailyAggregation,
                     statistic: SummaryStatistic) -> Row {
            let windows = dailyValues(values, aggregation: aggregation)
            let recentDays = windows.recent.count
            let previousDays = windows.previous.count
            guard recentDays >= minimumDays, previousDays >= minimumDays else {
                return Row(
                    title: title, recentDays: recentDays, previousDays: previousDays,
                    recentValue: nil, previousValue: nil, percentChange: nil,
                    sufficient: false,
                    detailLine: "\(recentLabel)有记录 \(recentDays) 天、"
                        + "\(previousLabel) \(previousDays) 天，"
                        + "每段至少 \(minimumDays) 天才对比，先不下结论。")
            }
            let recent = summarize(windows.recent, statistic)
            let previous = summarize(windows.previous, statistic)
            guard let recent, let previous, previous > 0 else {
                return Row(
                    title: title, recentDays: recentDays, previousDays: previousDays,
                    recentValue: recent, previousValue: previous, percentChange: nil,
                    sufficient: false,
                    detailLine: "记录不可用，暂不对比。")
            }
            let percent = (recent - previous) / previous * 100
            let direction: String
            if percent >= 3 {
                direction = "较\(previousLabel)上升"
            } else if percent <= -3 {
                direction = "较\(previousLabel)下降"
            } else {
                direction = "与\(previousLabel)基本平稳"
            }
            let signed = (percent > 0 ? "+" : "") + fmt(percent, 1) + "%"
            return Row(
                title: title, recentDays: recentDays, previousDays: previousDays,
                recentValue: recent, previousValue: previous,
                percentChange: percent, sufficient: true,
                detailLine: "\(recentLabel)约 \(fmt(recent, digits)) \(unit)（\(recentDays) 天），"
                    + "\(previousLabel)约 \(fmt(previous, digits)) \(unit)（\(previousDays) 天），"
                    + "\(signed)，\(direction)；只提示变化，不判断好坏。")
        }

        var rows = [
            compare(title: "主睡眠", unit: "小时", digits: 1,
                    values: inputs.sleepHours, aggregation: .median, statistic: .mean),
            compare(title: "步数", unit: "步", digits: 0,
                    values: inputs.steps, aggregation: .maximum, statistic: .mean),
            compare(title: "静息心率", unit: "次/分", digits: 0,
                    values: inputs.restingHeartRate, aggregation: .median, statistic: .median),
            compare(title: "HRV SDNN", unit: "毫秒", digits: 0,
                    values: inputs.hrvSDNN, aggregation: .median, statistic: .median),
        ]

        // 把脉次数：前段为零时不算增幅，只报次数。
        let recentSessions = inputs.pulseSessions.filter {
            $0.date >= recentStart && $0.date < recentEnd
        }.count
        let previousSessions = inputs.pulseSessions.filter {
            $0.date >= previousStart && $0.date < previousEnd
        }.count
        let pulseDetail: String
        let pulsePercent: Double?
        let pulseSufficient: Bool
        if recentSessions == 0 && previousSessions == 0 {
            pulseDetail = "\(recentLabel)与\(previousLabel)都还没有把脉记录，"
                + "测几次后这里会对比次数。"
            pulsePercent = nil
            pulseSufficient = false
        } else if previousSessions == 0 {
            pulseDetail = "\(recentLabel)把脉 \(recentSessions) 次，"
                + "\(previousLabel)无记录，不算增幅。"
            pulsePercent = nil
            pulseSufficient = true
        } else {
            let percent = Double(recentSessions - previousSessions)
                / Double(previousSessions) * 100
            let signed = (percent > 0 ? "+" : "") + fmt(percent, 1) + "%"
            pulseDetail = "\(recentLabel)把脉 \(recentSessions) 次，"
                + "\(previousLabel) \(previousSessions) 次（\(signed)）。"
            pulsePercent = percent
            pulseSufficient = true
        }
        rows.append(Row(
            title: "把脉次数", recentDays: recentSessions,
            previousDays: previousSessions,
            recentValue: Double(recentSessions),
            previousValue: Double(previousSessions),
            percentChange: pulsePercent, sufficient: pulseSufficient,
            detailLine: pulseDetail))
        return rows
    }

    // MARK: - 工具

    private static func summarize(_ values: [Double],
                                  _ statistic: SummaryStatistic) -> Double? {
        guard !values.isEmpty else { return nil }
        switch statistic {
        case .mean: return values.reduce(0, +) / Double(values.count)
        case .median: return median(values)
        }
    }

    private static func median(_ values: [Double]) -> Double? {
        let sorted = values.filter(\.isFinite).sorted()
        guard !sorted.isEmpty else { return nil }
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[mid] }
        return (sorted[mid - 1] + sorted[mid]) / 2
    }

    private static func fmt(_ value: Double, _ digits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}
