import Foundation

/// Build 99 线B：设置页五期纯逻辑。
/// 导出季节趋势 / 覆盖年龄分布。
/// 口径：导出只统计本机 PDF 报告导出记录时间，本机只保留最近
/// 20 次导出记录，更早季节可能只有部分记录、甚至已被挤掉，
/// 没有记录不等于当时没导出过；生成过文件不等于已分享、已保存
/// 到别处，更不等于完整备份。覆盖年龄只陈述各指标最近一条
/// 记录距今多久，「暂无记录」可能是未授权也可能是手表未产生
/// 数据，HealthKit 不允许 App 区分，不是授权开关清单；
/// 没有记录不等于测量正常，读取失败与无记录严格分开。
public enum SettingsDeepeningPhase5 {

    // MARK: - 导出季节趋势（本机报告导出记录）

    public struct ExportSeason: Equatable, Sendable {
        public let label: String
        public let isCurrentSeason: Bool
        /// 该季导出次数。
        public let exportCount: Int
        /// 该季有导出的天数（同日多次只算一天）。
        public let exportedDays: Int
        /// 该季已走完天数（本季算到今天，含今天）。
        public let elapsedDays: Int
        /// 导出天数占已走完天数比例（0–1）；已走完天数为 0 时 nil。
        public let exportedDayShare: Double?
        public let lineText: String
    }

    public struct ExportSeasonalTrend: Equatable, Sendable {
        /// 最近五个自然季（旧到新）。
        public let seasons: [ExportSeason]
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 最近五个自然季（春 3–5 / 夏 6–8 / 秋 9–11 / 冬 12–2 月，
    /// 冬季以起始 12 月年份命名，与记录五期同口径）导出趋势。
    /// 本季未过完，次数不能与整季直接比，对照看导出天数占比，
    /// 两边导出天数各满 2 天才比，差不足 5 个百分点说基本接近。
    public static func exportSeasonalTrend(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportSeasonalTrend {
        let valid = exportDates.filter { $0 <= now }
        let futureExcluded = exportDates.count - valid.count
        let today = calendar.startOfDay(for: now)

        let month = calendar.component(.month, from: today)
        let year = calendar.component(.year, from: today)
        let seasonStartMonth: Int
        let seasonStartYear: Int
        switch month {
        case 12: seasonStartMonth = 12; seasonStartYear = year
        case 1, 2: seasonStartMonth = 12; seasonStartYear = year - 1
        case 3, 4, 5: seasonStartMonth = 3; seasonStartYear = year
        case 6, 7, 8: seasonStartMonth = 6; seasonStartYear = year
        default: seasonStartMonth = 9; seasonStartYear = year
        }
        guard let currentStart = calendar.date(from: DateComponents(
            year: seasonStartYear, month: seasonStartMonth, day: 1)) else {
            return ExportSeasonalTrend(
                seasons: [], futureExcluded: futureExcluded,
                summaryLine: "季节窗口计算失败，先不判断")
        }

        func seasonName(startMonth: Int) -> String {
            switch startMonth {
            case 12: return "冬（12–2月）"
            case 3: return "春（3–5月）"
            case 6: return "夏（6–8月）"
            default: return "秋（9–11月）"
            }
        }

        let seasons: [ExportSeason] = (0...4).reversed().map { seasonsAgo in
            let start = calendar.date(byAdding: .month, value: -3 * seasonsAgo,
                                      to: currentStart) ?? currentStart
            let end = calendar.date(byAdding: .month, value: 3, to: start) ?? start
            let isCurrent = seasonsAgo == 0
            let inSeason = valid.filter { $0 >= start && $0 < end }
            let exportedDays = Set(inSeason.map {
                calendar.startOfDay(for: $0)
            }).count
            let elapsedEnd = isCurrent
                ? (calendar.date(byAdding: .day, value: 1, to: today) ?? end) : end
            let elapsedDays = max(calendar.dateComponents(
                [.day], from: start, to: elapsedEnd).day ?? 0, 0)
            let share = elapsedDays > 0
                ? Double(exportedDays) / Double(elapsedDays) : nil
            let startYear = calendar.component(.year, from: start)
            let startMonth = calendar.component(.month, from: start)
            let label = "\(startYear)年\(seasonName(startMonth: startMonth))"
            let line: String
            if inSeason.isEmpty {
                line = "\(label)\(isCurrent ? "（本季至今）" : "")：没有导出记录"
            } else {
                let percent = Int(((share ?? 0) * 100).rounded())
                line = "\(label)\(isCurrent ? "（本季至今）" : "")：导出 \(inSeason.count) 次、记了 \(exportedDays) 天，占已走完 \(elapsedDays) 天的 \(percent)%"
            }
            return ExportSeason(label: label, isCurrentSeason: isCurrent,
                                exportCount: inSeason.count,
                                exportedDays: exportedDays,
                                elapsedDays: elapsedDays,
                                exportedDayShare: share,
                                lineText: line)
        }

        func comparison(_ other: ExportSeason, name: String) -> String {
            guard let current = seasons.last, let currentShare = current.exportedDayShare,
                  let otherShare = other.exportedDayShare,
                  current.exportedDays >= 2, other.exportedDays >= 2 else {
                return "本季与\(name)导出天数还少，先不比较"
            }
            let diffPoints = (currentShare - otherShare) * 100
            if abs(diffPoints) < 5 {
                return "本季与\(name)比：导出天数占比基本接近"
            }
            let direction = diffPoints > 0 ? "高" : "低"
            return "本季与\(name)比：导出天数占比\(direction)约 \(Int(abs(diffPoints).rounded())) 个百分点"
        }

        var summary = "导出记录按季看："
        if seasons.count == 5 {
            summary += comparison(seasons[3], name: "上一季") + "；"
            summary += comparison(seasons[0], name: "去年同季") + "。"
        }
        summary += "本季未过完，次数不能与整季直接比；本机只保留最近 20 次导出记录，更早季节可能只有部分记录，没有记录不等于当时没导出过；生成过文件不说明已分享或已保存到别处，也不等于完整备份"
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        return ExportSeasonalTrend(seasons: seasons,
                                   futureExcluded: futureExcluded,
                                   summaryLine: summary)
    }

    // MARK: - 覆盖年龄分布（指标最近记录年龄）

    public struct CoverageAgeRow: Equatable, Sendable {
        public let name: String
        /// 最近记录距今天数；暂无记录或读取失败为 nil。
        public let ageDays: Int?
        public let isReadFailed: Bool
        public let lineText: String
    }

    public struct CoverageAgeDistribution: Equatable, Sendable {
        public let totalCount: Int
        public let recordedCount: Int
        /// 年龄四档指标数：近 7 天（0–6）/ 7–29 天 / 30–89 天 / 90 天及以上。
        public let bucketCounts: [Int]
        public let noRecordCount: Int
        public let readFailedCount: Int
        /// 有记录指标最近记录年龄中位数（天）；无记录为 nil。
        public let medianAgeDays: Double?
        /// 近 7 天有记录占全部有记录指标比例（0–1）；无记录为 nil。
        public let freshShare: Double?
        /// 最久没更新的有记录指标名与年龄；无记录为 nil。
        public let oldestName: String?
        public let oldestAgeDays: Int?
        /// 逐项行：有记录按年龄升序，暂无、读取失败排在后面。
        public let rows: [CoverageAgeRow]
        public let detailLine: String
    }

    /// 把覆盖一览按最近记录年龄细分成四档看分布：
    /// 近 7 天 / 7–29 天 / 30–89 天 / 90 天及以上，
    /// 暂无与读取失败单列不进年龄档、不进中位数。
    /// 只陈述记录新不新，不判断授权开关，也不判正常异常。
    public static func coverageAgeDistribution(
        coverage: MetricCoverageSummary,
        now: Date,
        calendar: Calendar = .current
    ) -> CoverageAgeDistribution {
        let today = calendar.startOfDay(for: now)
        var buckets = [0, 0, 0, 0]
        var ages: [Double] = []
        var recordedRows: [CoverageAgeRow] = []
        var noRecordRows: [CoverageAgeRow] = []
        var failedRows: [CoverageAgeRow] = []

        for entry in coverage.entries {
            switch entry.status {
            case .readFailed:
                failedRows.append(CoverageAgeRow(
                    name: entry.name, ageDays: nil, isReadFailed: true,
                    lineText: "\(entry.name)：本轮读取失败"))
            case .noRecord:
                noRecordRows.append(CoverageAgeRow(
                    name: entry.name, ageDays: nil, isReadFailed: false,
                    lineText: "\(entry.name)：暂无记录"))
            case .recorded:
                guard let recordedAt = entry.recordedAt else {
                    noRecordRows.append(CoverageAgeRow(
                        name: entry.name, ageDays: nil, isReadFailed: false,
                        lineText: "\(entry.name)：暂无记录"))
                    continue
                }
                let age = max(0, calendar.dateComponents(
                    [.day], from: calendar.startOfDay(for: recordedAt),
                    to: today).day ?? 0)
                ages.append(Double(age))
                switch age {
                case ..<7: buckets[0] += 1
                case ..<30: buckets[1] += 1
                case ..<90: buckets[2] += 1
                default: buckets[3] += 1
                }
                let ageText = age == 0 ? "今天有记录" : "最近记录是 \(age) 天前"
                recordedRows.append(CoverageAgeRow(
                    name: entry.name, ageDays: age, isReadFailed: false,
                    lineText: "\(entry.name)：\(ageText)"))
            }
        }
        recordedRows.sort {
            let left = $0.ageDays ?? Int.max
            let right = $1.ageDays ?? Int.max
            if left != right { return left < right }
            return $0.name < $1.name
        }
        let rows = recordedRows + noRecordRows + failedRows
        let medianAge = ages.isEmpty ? nil : median(ages)
        let freshShare = recordedRows.isEmpty
            ? nil : Double(buckets[0]) / Double(recordedRows.count)
        let oldest = recordedRows.max {
            ($0.ageDays ?? 0) < ($1.ageDays ?? 0)
        }

        let detail: String
        if coverage.totalCount == 0 {
            detail = "指标目录为空，暂时没有可统计的覆盖年龄分布。"
        } else if recordedRows.isEmpty {
            var text = "\(coverage.totalCount) 项指标目前都没有可用的最近记录"
            if coverage.noRecordCount > 0 {
                text += "：\(coverage.noRecordCount) 项暂无记录"
            }
            if coverage.readFailedCount > 0 {
                text += "，\(coverage.readFailedCount) 项本轮读取失败"
            }
            text += "。没有记录不等于测量正常"
            detail = text
        } else {
            var text = "\(coverage.totalCount) 项指标里 \(recordedRows.count) 项有记录：近 7 天 \(buckets[0]) 项、7–29 天前 \(buckets[1]) 项、30–89 天前 \(buckets[2]) 项、90 天及以上没更新 \(buckets[3]) 项"
            if coverage.noRecordCount > 0 {
                text += "，另有 \(coverage.noRecordCount) 项暂无记录"
            }
            if coverage.readFailedCount > 0 {
                text += "，\(coverage.readFailedCount) 项本轮读取失败"
            }
            text += "。"
            if let medianAge {
                text += "最近记录年龄中位数约 \(numberText(medianAge)) 天"
                if let freshShare {
                    text += "，近 7 天有记录的占 \(Int((freshShare * 100).rounded()))%"
                }
                text += "。"
            }
            if let oldest, let oldestAge = oldest.ageDays, oldestAge >= 30 {
                text += "最久没更新的是\(oldest.name)，最近记录是 \(oldestAge) 天前，可确认手表同步与授权。"
            }
            text += "年龄只说明记录新不新；「暂无记录」可能是未授权读取，也可能是手表未产生该项数据，系统不允许 App 区分，所以这里不是授权开关清单；没有记录不等于测量正常。"
            detail = text
        }

        return CoverageAgeDistribution(
            totalCount: coverage.totalCount,
            recordedCount: recordedRows.count,
            bucketCounts: buckets,
            noRecordCount: coverage.noRecordCount,
            readFailedCount: coverage.readFailedCount,
            medianAgeDays: medianAge,
            freshShare: freshShare,
            oldestName: oldest?.name,
            oldestAgeDays: oldest?.ageDays,
            rows: rows,
            detailLine: detail)
    }

    // MARK: - 工具

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    /// 整数不带小数点，非整数保留一位小数。
    private static func numberText(_ value: Double) -> String {
        if value == value.rounded() { return "\(Int(value))" }
        return String(format: "%.1f", value)
    }
}
