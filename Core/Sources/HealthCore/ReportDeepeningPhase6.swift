import Foundation

/// Build 104 线A：报告六期纯逻辑。
/// 完整度年龄分布（近 186 个完整日按距今天数四档的四类日指标覆盖
/// 完整度）与归档季节趋势（最近五个完整自然季逐季完整月的可归档
/// 构成）。口径同报告一至五期：只算完整日（今天未走完不计）；
/// 无记录不按零、不等于没发生，暂无不等于正常；覆盖完整度只说明
/// 记录覆盖，不是健康分数，不判断好坏、不作诊断、无合成总分。
/// 归档只核对本机已有记录，不生成新文件、不上传。主睡眠按近 186 天
/// 月历窗整理，完整度年龄分布只看近 186 个完整日与之对齐，更早
/// 记录不在分布内；归档季节趋势更早季节睡眠天数会偏少，可归档
/// 构成会被低估，只标部分、不当没有记录。
public enum ReportDeepeningPhase6 {

    // MARK: - 完整度年龄分布

    public struct CompletenessAgeBand: Identifiable, Equatable, Sendable {
        public let label: String
        /// 该档完整天数（近 7 天档不含今天，共 6 个完整日）。
        public let dayCount: Int
        /// 四类日指标有记录天数占该档完整天数的平均占比（0–1，逐类封顶）。
        public let coverageRatio: Double
        public var coveragePercent: Int {
            Int((coverageRatio * 100).rounded())
        }
        /// 至少一类有记录的天数。
        public let recordedDays: Int
        public let line: String
        public var id: String { label }
    }

    public struct CompletenessAgeDistribution: Equatable, Sendable {
        /// 按距今天数分档，近到远。
        public let bands: [CompletenessAgeBand]
        /// 未来日期的记录点数（不计入逐档覆盖）。
        public let futureExcluded: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessAgeNote =
        "覆盖完整度是睡眠、步数、静息心率、HRV 四类日指标有记录天数"
        + "占该档完整天数的平均占比，只说明记录覆盖，不是健康分数；"
        + "只看近 186 个完整日（与主睡眠月历窗对齐），今天未走完不计，"
        + "更早记录不在分布内。年龄只说明记录新不新，档间差不证明"
        + "身体变化；没记录不等于没发生，覆盖低不等于不正常。"

    /// 完整度年龄分布纳入的完整日窗口（与主睡眠月历窗对齐）。
    public static let completenessAgeWindowDays = 186
    /// 完整度相差多少个百分点才说有变化（同五期季节口径）。
    public static let ageChangeThresholdPercent = 5

    public static func completenessAgeDistribution(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessAgeDistribution {
        let todayStart = calendar.startOfDay(for: now)
        let categories = [inputs.sleepHours, inputs.steps,
                          inputs.restingHeartRate, inputs.hrvSDNN]
        let futureExcluded = categories.reduce(0) { total, values in
            total + values.filter { $0.date > now }.count
        }
        // 年龄 = 完整日距今天数（昨日为 1）；四档同全线年龄口径，
        // 近 7 天档的今天未走完不计，实际 6 个完整日。
        let definitions: [(label: String, ages: ClosedRange<Int>)] = [
            ("近 7 天", 1...6),
            ("7–29 天前", 7...29),
            ("30–89 天前", 30...89),
            ("90 天及以上前", 90...completenessAgeWindowDays),
        ]
        let bands = definitions.map { definition -> CompletenessAgeBand in
            let dayCount = definition.ages.count
            var recordedDaySet = Set<Date>()
            var ratioSum = 0.0
            for values in categories {
                var days = Set<Date>()
                for value in values where value.value.isFinite && value.value > 0 {
                    let day = calendar.startOfDay(for: value.date)
                    let age = calendar.dateComponents(
                        [.day], from: day, to: todayStart).day ?? -1
                    if definition.ages.contains(age) { days.insert(day) }
                }
                recordedDaySet.formUnion(days)
                ratioSum += min(1.0, Double(days.count) / Double(dayCount))
            }
            let ratio = ratioSum / Double(categories.count)
            let percent = Int((ratio * 100).rounded())
            let line: String
            if recordedDaySet.isEmpty {
                line = "\(definition.label)：\(dayCount) 个完整日暂无可读取记录，"
                    + "覆盖完整度 0%；暂无不等于正常。"
            } else {
                line = "\(definition.label)：覆盖完整度 \(percent)%"
                    + "（\(dayCount) 个完整日里 \(recordedDaySet.count) 天"
                    + "至少一类有记录）。"
            }
            return CompletenessAgeBand(
                label: definition.label, dayCount: dayCount,
                coverageRatio: ratio, recordedDays: recordedDaySet.count,
                line: line)
        }

        let summary: String
        if bands.allSatisfy({ $0.recordedDays == 0 }) {
            summary = "近 \(completenessAgeWindowDays) 个完整日暂无可读取记录，"
                + "先不判断完整度年龄分布；暂无不等于正常。"
        } else if let recent = bands.first, let oldest = bands.last {
            let diff = recent.coveragePercent - oldest.coveragePercent
            if diff >= ageChangeThresholdPercent {
                summary = "近 7 天覆盖完整度 \(recent.coveragePercent)%，"
                    + "比 90 天及以上前（\(oldest.coveragePercent)%）"
                    + "高约 \(diff) 个百分点。"
                    + "这只说明记录覆盖变化，不代表健康变好或变差。"
            } else if diff <= -ageChangeThresholdPercent {
                summary = "近 7 天覆盖完整度 \(recent.coveragePercent)%，"
                    + "比 90 天及以上前（\(oldest.coveragePercent)%）"
                    + "低约 \(-diff) 个百分点。"
                    + "这只说明记录覆盖变化，不代表健康变好或变差。"
            } else {
                summary = "近 7 天覆盖完整度 \(recent.coveragePercent)%，"
                    + "与 90 天及以上前（\(oldest.coveragePercent)%）基本接近。"
                    + "这只说明记录覆盖，不代表健康好坏。"
            }
        } else {
            summary = "先逐档列出，暂不判断完整度年龄分布。"
        }
        if futureExcluded > 0 {
            return CompletenessAgeDistribution(
                bands: bands, futureExcluded: futureExcluded,
                summaryLine: summary
                    + "另有 \(futureExcluded) 条记录时间在未来，未计入。",
                note: completenessAgeNote)
        }
        return CompletenessAgeDistribution(
            bands: bands, futureExcluded: futureExcluded,
            summaryLine: summary, note: completenessAgeNote)
    }

    // MARK: - 归档季节趋势

    public struct SeasonArchive: Identifiable, Equatable, Sendable {
        public let label: String
        /// 该季完整月数（完整季应为 3）。
        public let monthCount: Int
        public let readyCount: Int
        public let partialCount: Int
        public let missingCount: Int
        /// 可归档月份占比百分比；该季无完整月为 nil。
        public var readyPercent: Int? {
            guard monthCount > 0 else { return nil }
            return Int((Double(readyCount) / Double(monthCount) * 100).rounded())
        }
        public let line: String
        public var id: String { label }
    }

    public struct ArchiveSeasonalTrend: Equatable, Sendable {
        /// 最近五个完整自然季，旧到新（最近完整季在最后）。
        public let seasons: [SeasonArchive]
        public let summaryLine: String
        public let note: String
    }

    public static let archiveSeasonalNote =
        "归档季节趋势只看最近五个完整自然季的完整月，本季未过完不进"
        + "趋势、完整月归档见月报归档清单；只核对本机已有记录的覆盖"
        + "情况，不生成新文件、不上传。没记录不等于没发生，暂无不等于"
        + "正常。主睡眠按近 186 天月历窗整理，更早季节睡眠天数偏少、"
        + "可归档构成会被低估，不能只看季节判断记录好坏。"

    /// 纳入归档季节趋势的完整自然季数。
    public static let archiveSeasonCount = 5

    public static func archiveSeasonalTrend(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveSeasonalTrend {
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
            year: seasonStartYear, month: seasonStartMonth, day: 1)),
              let lastCompleteStart = calendar.date(
                byAdding: .month, value: -3, to: currentStart)
        else {
            return ArchiveSeasonalTrend(
                seasons: [],
                summaryLine: "季节窗口暂时算不出来，先不判断归档季节趋势。",
                note: archiveSeasonalNote)
        }

        func seasonName(startMonth: Int) -> String {
            switch startMonth {
            case 3: return "春（3–5月）"
            case 6: return "夏（6–8月）"
            case 9: return "秋（9–11月）"
            default: return "冬（12–2月）"
            }
        }

        // 五个完整季共 15 个完整月，本季已走月份最多再占 2 个，取 18 覆盖。
        let checklist = ReportDeepeningPhase3.monthlyArchiveChecklist(
            inputs, now: now, calendar: calendar, monthCount: 18)

        var seasons: [SeasonArchive] = []
        for offset in stride(from: archiveSeasonCount - 1, through: 0, by: -1) {
            guard let start = calendar.date(
                byAdding: .month, value: -3 * offset, to: lastCompleteStart),
                  let end = calendar.date(byAdding: .month, value: 3, to: start)
            else { continue }
            let inSeason = checklist.months.filter { archiveMonth in
                guard let monthStart = calendar.date(from: DateComponents(
                    year: archiveMonth.year, month: archiveMonth.month, day: 1))
                else { return false }
                return monthStart >= start && monthStart < end
            }
            let ready = inSeason.filter { $0.status == .ready }.count
            let partial = inSeason.filter { $0.status == .partial }.count
            let missing = inSeason.filter { $0.status == .missing }.count
            let startYear = calendar.component(.year, from: start)
            let startMonth = calendar.component(.month, from: start)
            let label = "\(startYear)年\(seasonName(startMonth: startMonth))"
            let line: String
            if inSeason.isEmpty {
                line = "\(label)：暂无完整月落入这一季。"
            } else {
                let percent = Int(
                    (Double(ready) / Double(inSeason.count) * 100).rounded())
                line = "\(label)：\(inSeason.count) 个完整月，"
                    + "\(ready) 个可归档（\(percent)%）、\(partial) 个部分、"
                    + "\(missing) 个暂无。"
            }
            seasons.append(SeasonArchive(
                label: label, monthCount: inSeason.count,
                readyCount: ready, partialCount: partial,
                missingCount: missing, line: line))
        }

        let summary: String
        if seasons.allSatisfy({ $0.readyCount == 0 && $0.partialCount == 0 }) {
            summary = "最近五个完整自然季暂无可归档或部分月份，"
                + "先逐季列出；暂无不等于正常，"
                + "更早季节还受主睡眠月历窗影响。"
        } else if let latest = seasons.last, seasons.count == archiveSeasonCount {
            func comparison(_ other: SeasonArchive, name: String) -> String {
                let diff = latest.readyCount - other.readyCount
                if diff > 0 {
                    return "比\(name)多 \(diff) 个"
                } else if diff < 0 {
                    return "比\(name)少 \(-diff) 个"
                }
                return "与\(name)一样多"
            }
            summary = "最近完整季（\(latest.label)）\(latest.monthCount) 个"
                + "完整月里 \(latest.readyCount) 个可归档，"
                + comparison(seasons[seasons.count - 2], name: "上一季") + "，"
                + comparison(seasons[0], name: "去年同季") + "。"
                + "这只说明记录覆盖，不代表健康好坏。"
        } else {
            summary = "先逐季列出，暂不判断归档季节趋势。"
        }
        return ArchiveSeasonalTrend(
            seasons: seasons, summaryLine: summary, note: archiveSeasonalNote)
    }
}
