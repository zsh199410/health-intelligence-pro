import Foundation

/// Build 99 线A：报告五期纯逻辑。
/// 完整度季节趋势（最近五个自然季逐季四类日指标覆盖完整度）与
/// 归档年龄分布（最近 24 个完整月按结束距今天数分档的可归档构成）。
/// 口径同报告一至四期：只算完整日（今天未走完不计，本季只算到昨日）；
/// 无记录不按零、不等于没发生，暂无不等于正常；覆盖完整度只说明
/// 记录覆盖，不是健康分数，不判断好坏、不作诊断、无合成总分。
/// 归档只核对本机已有记录，不生成新文件、不上传。主睡眠按近 186 天
/// 月历窗整理，更早季节与月份睡眠天数会偏少，完整度与可归档构成
/// 会被低估，只标部分、不当没有记录。
public enum ReportDeepeningPhase5 {

    // MARK: - 完整度季节趋势

    public struct SeasonCompleteness: Identifiable, Equatable, Sendable {
        public let label: String
        public let isCurrentSeason: Bool
        /// 该季已走完的完整天数（本季算到昨日，整季为全季天数）。
        public let elapsedDays: Int
        /// 四类日指标有记录天数占完整天数的平均占比（0–1，逐类封顶）。
        public let coverageRatio: Double
        public var coveragePercent: Int {
            Int((coverageRatio * 100).rounded())
        }
        /// 至少一类有记录的天数。
        public let recordedDays: Int
        public let line: String
        public var id: String { label }
    }

    public struct CompletenessSeasonalTrend: Equatable, Sendable {
        /// 最近五个自然季，旧到新（本季在最后）。
        public let seasons: [SeasonCompleteness]
        /// 未来日期的记录点数（不计入逐季覆盖）。
        public let futureExcluded: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessSeasonalNote =
        "覆盖完整度是睡眠、步数、静息心率、HRV 四类日指标有记录天数"
        + "占该季完整天数的平均占比，只说明记录覆盖，不是健康分数；"
        + "本季未过完，只算到昨日完整日，完整度可与整季对照、"
        + "记录天数不能直接比。没记录不等于没发生，覆盖低不等于不正常。"
        + "主睡眠按近 186 天月历窗整理，更早季节覆盖会偏低。"

    /// 本季至少走完多少完整天才与上一季、去年同季对照。
    public static let minimumSeasonElapsedDays = 14
    /// 完整度相差多少个百分点才说有变化。
    public static let seasonalChangeThresholdPercent = 5

    public static func completenessSeasonalTrend(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessSeasonalTrend {
        let todayStart = calendar.startOfDay(for: now)
        let month = calendar.component(.month, from: todayStart)
        let year = calendar.component(.year, from: todayStart)
        // 当前季起始月：春 3、夏 6、秋 9、冬 12（1–2 月属上年冬）。
        let seasonStartMonth: Int
        let seasonStartYear: Int
        switch month {
        case 3...5: seasonStartMonth = 3; seasonStartYear = year
        case 6...8: seasonStartMonth = 6; seasonStartYear = year
        case 9...11: seasonStartMonth = 9; seasonStartYear = year
        case 12: seasonStartMonth = 12; seasonStartYear = year
        default: seasonStartMonth = 12; seasonStartYear = year - 1
        }
        guard let currentStart = calendar.date(from: DateComponents(
            year: seasonStartYear, month: seasonStartMonth, day: 1))
        else {
            return CompletenessSeasonalTrend(
                seasons: [], futureExcluded: 0,
                summaryLine: "季节窗口暂时算不出来，先不判断完整度季节趋势。",
                note: completenessSeasonalNote)
        }

        func seasonName(startMonth: Int) -> String {
            switch startMonth {
            case 3: return "春（3–5月）"
            case 6: return "夏（6–8月）"
            case 9: return "秋（9–11月）"
            default: return "冬（12–2月）"
            }
        }

        let categories = [inputs.sleepHours, inputs.steps,
                          inputs.restingHeartRate, inputs.hrvSDNN]
        let futureExcluded = categories.reduce(0) { total, values in
            total + values.filter { $0.date > now }.count
        }

        var seasons: [SeasonCompleteness] = []
        for offset in stride(from: 4, through: 0, by: -1) {
            guard let start = calendar.date(
                byAdding: .month, value: -3 * offset, to: currentStart),
                  let seasonEnd = calendar.date(
                    byAdding: .month, value: 3, to: start)
            else { continue }
            let end = min(seasonEnd, todayStart)
            let elapsed = max(
                0, calendar.dateComponents([.day], from: start, to: end).day ?? 0)
            var recordedDaySet = Set<Date>()
            var ratioSum = 0.0
            for values in categories {
                var days = Set<Date>()
                for value in values where value.value.isFinite && value.value > 0 {
                    let day = calendar.startOfDay(for: value.date)
                    if day >= start && day < end { days.insert(day) }
                }
                recordedDaySet.formUnion(days)
                if elapsed > 0 {
                    ratioSum += min(1.0, Double(days.count) / Double(elapsed))
                }
            }
            let ratio = elapsed > 0 ? ratioSum / Double(categories.count) : 0
            let percent = Int((ratio * 100).rounded())
            let startYear = calendar.component(.year, from: start)
            let startMonth = calendar.component(.month, from: start)
            let label = "\(startYear)年\(seasonName(startMonth: startMonth))"
            let isCurrent = offset == 0
            let line: String
            if recordedDaySet.isEmpty {
                line = "\(label)：\(elapsed) 个完整日暂无可读取记录，"
                    + "覆盖完整度 0%；暂无不等于正常。"
            } else {
                line = "\(label)：覆盖完整度 \(percent)%"
                    + "（\(elapsed) 个完整日里 \(recordedDaySet.count) 天"
                    + "至少一类有记录）。"
            }
            seasons.append(SeasonCompleteness(
                label: label, isCurrentSeason: isCurrent,
                elapsedDays: elapsed, coverageRatio: ratio,
                recordedDays: recordedDaySet.count, line: line))
        }

        let summary: String
        if seasons.allSatisfy({ $0.recordedDays == 0 }) {
            summary = "最近五个自然季暂无可读取记录，"
                + "先不判断完整度季节趋势；暂无不等于正常。"
        } else if let current = seasons.last,
                  current.elapsedDays >= minimumSeasonElapsedDays,
                  seasons.count == 5 {
            func comparison(_ other: SeasonCompleteness, name: String) -> String {
                let diff = current.coveragePercent - other.coveragePercent
                if diff >= seasonalChangeThresholdPercent {
                    return "本季覆盖完整度 \(current.coveragePercent)%，"
                        + "比\(name)（\(other.coveragePercent)%）"
                        + "高约 \(diff) 个百分点"
                } else if diff <= -seasonalChangeThresholdPercent {
                    return "本季覆盖完整度 \(current.coveragePercent)%，"
                        + "比\(name)（\(other.coveragePercent)%）"
                        + "低约 \(-diff) 个百分点"
                }
                return "本季覆盖完整度 \(current.coveragePercent)%，"
                    + "与\(name)（\(other.coveragePercent)%）基本接近"
            }
            summary = comparison(seasons[3], name: "上一季") + "；"
                + comparison(seasons[0], name: "去年同季")
                + "。这只说明记录覆盖变化，不代表健康变好或变差。"
        } else {
            summary = "本季完整日还不足 \(minimumSeasonElapsedDays) 天，"
                + "先逐季列出，暂不与上一季、去年同季对照。"
        }
        if futureExcluded > 0 {
            return CompletenessSeasonalTrend(
                seasons: seasons, futureExcluded: futureExcluded,
                summaryLine: summary
                    + "另有 \(futureExcluded) 条记录时间在未来，未计入。",
                note: completenessSeasonalNote)
        }
        return CompletenessSeasonalTrend(
            seasons: seasons, futureExcluded: futureExcluded,
            summaryLine: summary, note: completenessSeasonalNote)
    }

    // MARK: - 归档年龄分布

    public struct ArchiveAgeBand: Identifiable, Equatable, Sendable {
        public let label: String
        public let monthCount: Int
        public let readyCount: Int
        public let partialCount: Int
        public let missingCount: Int
        /// 可归档月份占比百分比；该档无月份为 nil。
        public var readyPercent: Int? {
            guard monthCount > 0 else { return nil }
            return Int((Double(readyCount) / Double(monthCount) * 100).rounded())
        }
        public let line: String
        public var id: String { label }
    }

    public struct ArchiveAgeDistribution: Equatable, Sendable {
        /// 按月份结束距今天数分档，近到远。
        public let bands: [ArchiveAgeBand]
        /// 纳入的完整月数。
        public let monthCount: Int
        public let readyCount: Int
        /// 最近一个可归档月份标题；没有为 nil。
        public let mostRecentReadyTitle: String?
        /// 最近一个可归档月份结束距今天数；没有为 nil。
        public let mostRecentReadyAgeDays: Int?
        /// 可归档月份结束年龄中位数（天）；没有为 nil。
        public let readyMedianAgeDays: Int?
        public let summaryLine: String
        public let note: String
    }

    public static let archiveAgeNote =
        "归档年龄按完整月结束（次月 1 日）距今天数分档，"
        + "只核对本机已有记录的覆盖情况，不生成新文件、不上传；"
        + "没记录不等于没发生，暂无不等于正常。"
        + "主睡眠按近 186 天月历窗整理，越久远的月份睡眠天数越偏少、"
        + "可归档占比会被低估，不能只看年龄档判断记录好坏。"

    /// 纳入年龄分布的最近完整月数。
    public static let archiveAgeMonthCount = 24

    public static func archiveAgeDistribution(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveAgeDistribution {
        let todayStart = calendar.startOfDay(for: now)
        let checklist = ReportDeepeningPhase3.monthlyArchiveChecklist(
            inputs, now: now, calendar: calendar,
            monthCount: archiveAgeMonthCount)

        func ageDays(of month: ReportDeepeningPhase3.MonthArchive) -> Int {
            guard let start = calendar.date(from: DateComponents(
                year: month.year, month: month.month, day: 1)),
                  let end = calendar.date(byAdding: .month, value: 1, to: start)
            else { return 0 }
            return max(0, calendar.dateComponents(
                [.day], from: end, to: todayStart).day ?? 0)
        }

        let definitions: [(label: String, range: Range<Int>)] = [
            ("结束不到 90 天前", 0..<90),
            ("结束 90–179 天前", 90..<180),
            ("结束 180–364 天前", 180..<365),
            ("结束 365 天及以上前", 365..<Int.max),
        ]
        let aged = checklist.months.map { (month: $0, age: ageDays(of: $0)) }
        let bands = definitions.map { definition -> ArchiveAgeBand in
            let inBand = aged.filter { definition.range.contains($0.age) }
            let ready = inBand.filter { $0.month.status == .ready }.count
            let partial = inBand.filter { $0.month.status == .partial }.count
            let missing = inBand.filter { $0.month.status == .missing }.count
            let line: String
            if inBand.isEmpty {
                line = "\(definition.label)：暂无完整月落入这一档。"
            } else {
                let percent = Int(
                    (Double(ready) / Double(inBand.count) * 100).rounded())
                line = "\(definition.label)：\(inBand.count) 个完整月，"
                    + "\(ready) 个可归档（\(percent)%）、\(partial) 个部分、"
                    + "\(missing) 个暂无。"
            }
            return ArchiveAgeBand(
                label: definition.label, monthCount: inBand.count,
                readyCount: ready, partialCount: partial,
                missingCount: missing, line: line)
        }

        let readyAged = aged.filter { $0.month.status == .ready }
            .sorted { $0.age < $1.age }
        let medianAge: Int?
        if readyAged.isEmpty {
            medianAge = nil
        } else if readyAged.count % 2 == 1 {
            medianAge = readyAged[readyAged.count / 2].age
        } else {
            let lower = readyAged[readyAged.count / 2 - 1].age
            let upper = readyAged[readyAged.count / 2].age
            medianAge = Int((Double(lower + upper) / 2).rounded())
        }

        let summary: String
        if let recent = readyAged.first, let medianAge {
            summary = "最近 \(checklist.months.count) 个完整月里 "
                + "\(readyAged.count) 个可归档；最近一个是"
                + "\(recent.month.title)，结束于约 \(recent.age) 天前，"
                + "可归档月份结束年龄中位数约 \(medianAge) 天。"
                + "年龄只说明记录新不新，不代表健康好坏。"
        } else {
            summary = "最近 \(checklist.months.count) 个完整月暂无可归档月份，"
                + "先逐档列出；暂无不等于正常，"
                + "更早月份还受主睡眠月历窗影响。"
        }
        return ArchiveAgeDistribution(
            bands: bands, monthCount: checklist.months.count,
            readyCount: readyAged.count,
            mostRecentReadyTitle: readyAged.first?.month.title,
            mostRecentReadyAgeDays: readyAged.first?.age,
            readyMedianAgeDays: medianAge,
            summaryLine: summary, note: archiveAgeNote)
    }
}
