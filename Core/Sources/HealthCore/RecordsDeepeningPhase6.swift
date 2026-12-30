import Foundation

/// Build 103 线B：记录页六期纯逻辑。
/// 症状季节趋势 / 日志年龄分布。
/// 口径：只数用户自己记下的日志；没记不等于没有症状，
/// 症状部分只描述记录天数占已走完天数的比例，不表示严重程度、
/// 不作诊断；日志年龄只说明记录新不新，久没记录不代表问题消失；
/// 未来时间戳不进统计并明示。
public enum RecordsDeepeningPhase6 {

    // MARK: - 症状季节趋势

    public struct SymptomSeason: Equatable, Sendable {
        public let label: String
        public let isCurrentSeason: Bool
        /// 该季症状记录条数。
        public let entryCount: Int
        /// 该季有症状记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 该季已走完天数（本季算到今天，含今天）。
        public let elapsedDays: Int
        /// 记录天数占已走完天数比例（0–1）；已走完天数为 0 时 nil。
        public let recordedDayShare: Double?
        public let lineText: String
    }

    public struct SymptomSeasonalTrend: Equatable, Sendable {
        /// 最近五个自然季（旧到新）。
        public let seasons: [SymptomSeason]
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 最近五个自然季（春 3–5 / 夏 6–8 / 秋 9–11 / 冬 12–2 月，
    /// 冬季以起始 12 月年份命名，与五期同口径）症状记录趋势。
    /// 只数类别为「症状」的日志；本季未过完，条数不能与整季直接比，
    /// 对照看记录天数占比，两边记录天数各满 3 天才比。
    public static func symptomSeasonalTrend(entries: [JournalEntry], now: Date,
                                            calendar: Calendar = .current) -> SymptomSeasonalTrend {
        let symptom = entries.filter { $0.category == .symptom }
        let valid = symptom.filter { $0.timestamp <= now }
        let futureExcluded = symptom.count - valid.count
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
            return SymptomSeasonalTrend(seasons: [], futureExcluded: futureExcluded,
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

        let seasons: [SymptomSeason] = (0...4).reversed().map { seasonsAgo in
            let start = calendar.date(byAdding: .month, value: -3 * seasonsAgo,
                                      to: currentStart) ?? currentStart
            let end = calendar.date(byAdding: .month, value: 3, to: start) ?? start
            let isCurrent = seasonsAgo == 0
            let inSeason = valid.filter { $0.timestamp >= start && $0.timestamp < end }
            let recordedDays = Set(inSeason.map {
                calendar.startOfDay(for: $0.timestamp)
            }).count
            let elapsedEnd = isCurrent
                ? (calendar.date(byAdding: .day, value: 1, to: today) ?? end) : end
            let elapsedDays = max(calendar.dateComponents(
                [.day], from: start, to: elapsedEnd).day ?? 0, 0)
            let share = elapsedDays > 0
                ? Double(recordedDays) / Double(elapsedDays) : nil
            let startYear = calendar.component(.year, from: start)
            let startMonth = calendar.component(.month, from: start)
            let label = "\(startYear)年\(seasonName(startMonth: startMonth))"
            let line: String
            if inSeason.isEmpty {
                line = "\(label)\(isCurrent ? "（本季至今）" : "")：没有症状记录"
            } else {
                let percent = Int(((share ?? 0) * 100).rounded())
                line = "\(label)\(isCurrent ? "（本季至今）" : "")：\(inSeason.count) 条、记了 \(recordedDays) 天，占已走完 \(elapsedDays) 天的 \(percent)%"
            }
            return SymptomSeason(label: label, isCurrentSeason: isCurrent,
                                 entryCount: inSeason.count,
                                 recordedDays: recordedDays,
                                 elapsedDays: elapsedDays,
                                 recordedDayShare: share,
                                 lineText: line)
        }

        func comparison(_ other: SymptomSeason, name: String) -> String {
            guard let current = seasons.last, let currentShare = current.recordedDayShare,
                  let otherShare = other.recordedDayShare,
                  current.recordedDays >= 3, other.recordedDays >= 3 else {
                return "本季与\(name)记录天数还少，先不比较"
            }
            let diffPoints = (currentShare - otherShare) * 100
            if abs(diffPoints) < 5 {
                return "本季与\(name)比：记录天数占比基本接近"
            }
            let direction = diffPoints > 0 ? "高" : "低"
            return "本季与\(name)比：记录天数占比\(direction)约 \(Int(abs(diffPoints).rounded())) 个百分点"
        }

        var summary = "症状记录按季看："
        if seasons.count == 5 {
            summary += comparison(seasons[3], name: "上一季") + "；"
            summary += comparison(seasons[0], name: "去年同季") + "。"
        }
        summary += "本季未过完，条数不能与整季直接比；没记不等于没有症状，这里只数记录、不表示严重程度，症状持续或加重请及时就医"
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        return SymptomSeasonalTrend(seasons: seasons,
                                    futureExcluded: futureExcluded,
                                    summaryLine: summary)
    }

    // MARK: - 日志年龄分布

    public struct JournalAgeBucket: Equatable, Sendable {
        public let label: String
        public let entryCount: Int
        /// 占全部有效日志比例（0–1）；无日志时 0。
        public let share: Double
        public let lineText: String
    }

    public struct JournalAgeDistribution: Equatable, Sendable {
        /// 年龄四档：近 7 天（0–6）/ 7–29 天前 / 30–89 天前 / 90 天及以上前。
        public let buckets: [JournalAgeBucket]
        public let totalCount: Int
        /// 全部日志年龄中位数（天）；无日志为 nil。
        public let medianAgeDays: Double?
        /// 最近一条日志距今天数：今天为 0；无日志为 nil。
        public let daysSinceLatest: Int?
        /// 未来时间戳被排除的日志条数（全部类别）。
        public let futureExcluded: Int
        public let detailLine: String
    }

    /// 全部日志（所有类别）按记录年龄四档的分布。
    public static func journalAgeDistribution(entries: [JournalEntry], now: Date,
                                              calendar: Calendar = .current) -> JournalAgeDistribution {
        let valid = entries.filter { $0.timestamp <= now }
        let futureExcluded = entries.count - valid.count
        let today = calendar.startOfDay(for: now)

        let ages = valid.map {
            max(calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: $0.timestamp),
                to: today).day ?? 0, 0)
        }
        var counts = [0, 0, 0, 0]
        for age in ages {
            switch age {
            case ..<7: counts[0] += 1
            case ..<30: counts[1] += 1
            case ..<90: counts[2] += 1
            default: counts[3] += 1
            }
        }
        let labels = ["近 7 天", "7–29 天前", "30–89 天前", "90 天及以上前"]
        let buckets: [JournalAgeBucket] = (0..<4).map { index in
            let share = ages.isEmpty ? 0 : Double(counts[index]) / Double(ages.count)
            let percent = Int((share * 100).rounded())
            return JournalAgeBucket(
                label: labels[index], entryCount: counts[index], share: share,
                lineText: "\(labels[index])：\(counts[index]) 条，占 \(percent)%")
        }
        let median = percentile(ages.map(Double.init), 0.5)
        let latest = ages.min()

        let detail: String
        if ages.isEmpty {
            detail = "还没有日志；记下症状、用药或笔记后，这里会看记录的新旧分布"
        } else {
            var text = "共 \(ages.count) 条日志"
            if let latest {
                text += latest == 0 ? "，最近一条是今天记的"
                    : "，最近一条是 \(latest) 天前记的"
            }
            if let median {
                let medianText = median == median.rounded()
                    ? "\(Int(median))" : String(format: "%.1f", median)
                text += "，年龄中位数 \(medianText) 天"
            }
            text += "。年龄只说明记录新不新，久没记录不代表相关问题消失"
            if futureExcluded > 0 {
                text += "；\(futureExcluded) 条记录时间在未来，未计入"
            }
            detail = text
        }
        return JournalAgeDistribution(buckets: buckets, totalCount: ages.count,
                                      medianAgeDays: median,
                                      daysSinceLatest: latest,
                                      futureExcluded: futureExcluded,
                                      detailLine: detail)
    }

    // MARK: - 工具

    /// 线性插值百分位数；空数组为 nil。
    private static func percentile(_ values: [Double], _ fraction: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        if sorted.count == 1 { return sorted[0] }
        let rank = fraction * Double(sorted.count - 1)
        let lower = Int(rank.rounded(.down))
        let upper = min(lower + 1, sorted.count - 1)
        let weight = rank - Double(lower)
        return sorted[lower] * (1 - weight) + sorted[upper] * weight
    }
}
