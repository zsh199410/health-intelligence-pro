import Foundation

/// Build 98 线B：记录页五期纯逻辑。
/// 用药季节趋势 / 标签年龄分布。
/// 口径：只数用户自己记下的日志；没记不等于没有用药，
/// 用药部分只描述记录天数占已走完天数的比例，不能判断是否按医嘱用药，
/// 不给用药建议；标签年龄只说明记录新不新，久没出现不代表问题消失；
/// 未来时间戳不进统计并明示。
public enum RecordsDeepeningPhase5 {

    // MARK: - 用药季节趋势

    public struct MedicationSeason: Equatable, Sendable {
        public let label: String
        public let isCurrentSeason: Bool
        /// 该季用药记录条数。
        public let entryCount: Int
        /// 该季有用药记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 该季已走完天数（本季算到今天，含今天）。
        public let elapsedDays: Int
        /// 记录天数占已走完天数比例（0–1）；已走完天数为 0 时 nil。
        public let recordedDayShare: Double?
        public let lineText: String
    }

    public struct MedicationSeasonalTrend: Equatable, Sendable {
        /// 最近五个自然季（旧到新）。
        public let seasons: [MedicationSeason]
        public let futureExcluded: Int
        public let summaryLine: String
    }

    /// 最近五个自然季（春 3–5 / 夏 6–8 / 秋 9–11 / 冬 12–2 月，
    /// 冬季以起始 12 月年份命名，与把脉五期同口径）用药记录趋势。
    /// 只数类别为「用药」的日志；本季未过完，条数不能与整季直接比，
    /// 对照看记录天数占比，两边记录天数各满 3 天才比。
    public static func medicationSeasonalTrend(entries: [JournalEntry], now: Date,
                                               calendar: Calendar = .current) -> MedicationSeasonalTrend {
        let medication = entries.filter { $0.category == .medication }
        let valid = medication.filter { $0.timestamp <= now }
        let futureExcluded = medication.count - valid.count
        let today = calendar.startOfDay(for: now)

        // 当前季起始月：冬 12、春 3、夏 6、秋 9。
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
            return MedicationSeasonalTrend(seasons: [], futureExcluded: futureExcluded,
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

        let seasons: [MedicationSeason] = (0...4).reversed().map { seasonsAgo in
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
                line = "\(label)\(isCurrent ? "（本季至今）" : "")：没有用药记录"
            } else {
                let percent = Int(((share ?? 0) * 100).rounded())
                line = "\(label)\(isCurrent ? "（本季至今）" : "")：\(inSeason.count) 条、记了 \(recordedDays) 天，占已走完 \(elapsedDays) 天的 \(percent)%"
            }
            return MedicationSeason(label: label, isCurrentSeason: isCurrent,
                                    entryCount: inSeason.count,
                                    recordedDays: recordedDays,
                                    elapsedDays: elapsedDays,
                                    recordedDayShare: share,
                                    lineText: line)
        }

        func comparison(_ other: MedicationSeason, name: String) -> String {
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

        var summary = "用药记录按季看："
        if seasons.count == 5 {
            summary += comparison(seasons[3], name: "上一季") + "；"
            summary += comparison(seasons[0], name: "去年同季") + "。"
        }
        summary += "本季未过完，条数不能与整季直接比；没记不等于没有用药，这里只数记录、不能判断是否按医嘱用药，用药有疑问请咨询医生或药师"
        if futureExcluded > 0 {
            summary += "；\(futureExcluded) 条记录时间在未来，未计入"
        }
        return MedicationSeasonalTrend(seasons: seasons,
                                       futureExcluded: futureExcluded,
                                       summaryLine: summary)
    }

    // MARK: - 标签年龄分布

    public struct TagAgeRow: Equatable, Sendable {
        public let tag: String
        /// 出现该标签的日志条数（一条多次只算一次）。
        public let entryCount: Int
        /// 最近一次出现距今天数：今天为 0。
        public let daysSinceLastSeen: Int
        public let lineText: String
    }

    public struct TagAgeDistribution: Equatable, Sendable {
        /// 全部标签，按最近出现年龄升序（并列条数降序、名称升序）。
        public let rows: [TagAgeRow]
        /// 年龄四档标签数：近 7 天（0–6）/ 7–29 天 / 30–89 天 / 90 天及以上。
        public let bucketCounts: [Int]
        /// 各标签最近年龄中位数（天）；无标签为 nil。
        public let medianAgeDays: Double?
        /// 未来时间戳被排除的日志条数（全部类别）。
        public let futureExcluded: Int
        public let detailLine: String
    }

    /// 全部日志里「#标签」的最近出现年龄分布。
    /// 标签解析沿用一期口径（# 后连续非空白非标点，一条内去重）。
    public static func tagAgeDistribution(entries: [JournalEntry], now: Date,
                                          calendar: Calendar = .current) -> TagAgeDistribution {
        let valid = entries.filter { $0.timestamp <= now }
        let futureExcluded = entries.count - valid.count
        let today = calendar.startOfDay(for: now)

        var counts: [String: Int] = [:]
        var lastSeen: [String: Date] = [:]
        for entry in valid {
            for tag in RecordsDeepening.hashtags(in: entry.title + " " + entry.detail) {
                counts[tag, default: 0] += 1
                let day = calendar.startOfDay(for: entry.timestamp)
                if let existing = lastSeen[tag] {
                    if day > existing { lastSeen[tag] = day }
                } else {
                    lastSeen[tag] = day
                }
            }
        }

        let rows: [TagAgeRow] = counts.keys.map { tag in
            let age = lastSeen[tag].map {
                calendar.dateComponents([.day], from: $0, to: today).day ?? 0
            } ?? 0
            let count = counts[tag] ?? 0
            let ageText = age == 0 ? "今天还出现过" : "最近一次是 \(age) 天前"
            return TagAgeRow(tag: tag, entryCount: count,
                             daysSinceLastSeen: age,
                             lineText: "#\(tag)：共 \(count) 条，\(ageText)")
        }.sorted {
            if $0.daysSinceLastSeen != $1.daysSinceLastSeen {
                return $0.daysSinceLastSeen < $1.daysSinceLastSeen
            }
            if $0.entryCount != $1.entryCount { return $0.entryCount > $1.entryCount }
            return $0.tag < $1.tag
        }

        var buckets = [0, 0, 0, 0]
        for row in rows {
            switch row.daysSinceLastSeen {
            case ..<7: buckets[0] += 1
            case ..<30: buckets[1] += 1
            case ..<90: buckets[2] += 1
            default: buckets[3] += 1
            }
        }
        let median = percentile(rows.map { Double($0.daysSinceLastSeen) }, 0.5)

        let detail: String
        if rows.isEmpty {
            detail = "还没有带 #标签 的日志；在标题或详情里写 #标签 后，这里会看每个标签最近什么时候出现过"
        } else {
            var text = "共 \(rows.count) 个标签：近 7 天出现过 \(buckets[0]) 个、7–29 天前 \(buckets[1]) 个、30–89 天前 \(buckets[2]) 个、90 天及以上没出现 \(buckets[3]) 个"
            if let median {
                let medianText = median == median.rounded()
                    ? "\(Int(median))" : String(format: "%.1f", median)
                text += "，最近出现年龄中位数 \(medianText) 天"
            }
            text += "。年龄只说明记录新不新，标签久没出现不代表相关问题消失"
            detail = text
        }
        return TagAgeDistribution(rows: rows, bucketCounts: buckets,
                                  medianAgeDays: median,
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
