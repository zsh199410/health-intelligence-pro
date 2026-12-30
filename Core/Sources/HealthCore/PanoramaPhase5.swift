import Foundation

/// Build 95 身体全景五期：覆盖完整度周历与指标年龄分布。
/// 两者都只描述记录齐不齐、新不新，不代表身体好坏，也不是健康分数；
/// 没记录不等于身体异常，缺失不等于正常，无记录日不按零值计算，
/// 读取失败单独成态、不进分母。
public enum PanoramaPhase5 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    // MARK: - 覆盖完整度周历（最近 8 个自然周，周一起始）

    public struct CompletenessWeek: Equatable {
        public let weekStart: Date
        /// 该周已走完的天数：整周 7 天，本周为周一到今天。
        public let elapsedDays: Int
        /// 该周各类有记录天数之和（类·天）。
        public let categoryDays: Int
        /// 应有类·天（可统计类数 × 已走完天数）。
        public let possibleCategoryDays: Int
        /// 完整度百分比；没有可统计指标时为 nil。
        public let completenessPercent: Int?
        /// 该周每天都有记录的指标类数。
        public let fullCategories: Int
        /// 该周一天记录都没有的指标类数。
        public let emptyCategories: Int
        public let isCurrentWeek: Bool
        public let line: String
    }

    public struct CompletenessCalendar: Equatable {
        /// 由旧到新，最后一周是本周至今。
        public let weeks: [CompletenessWeek]
        /// 本轮读取失败的指标名（不进分母）。
        public let readFailedCategoryNames: [String]
        public let summaryLine: String
    }

    /// 逐周算整体完整度：有记录的类·天占应有类·天的比例。
    /// 同日多点只算一天，未来点不计；本周只按已走完天数算、
    /// 标注「本周至今」，不与整周直接比。汇总拿最近一个完整周
    /// 与此前 4 个完整周的平均完整度比，±5 个百分点内算基本接近。
    public static func completenessCalendar(categories: [CategoryInput],
                                            now: Date,
                                            calendar: Calendar = .current,
                                            weekCount: Int = 8)
        -> CompletenessCalendar {
        let today = calendar.startOfDay(for: now)
        let usable = categories.filter { !$0.readFailed }
        let failedNames = categories.filter(\.readFailed).map(\.name)
        let recordedDays = usable.map {
            recordedDaySet(points: $0.points, today: today, calendar: calendar)
        }
        let count = max(1, weekCount)
        let currentStart = mondayStart(of: today, calendar: calendar)
        var starts: [Date] = []
        for offset in stride(from: count - 1, through: 0, by: -1) {
            if let start = calendar.date(byAdding: .day, value: -7 * offset,
                                         to: currentStart) {
                starts.append(start)
            }
        }
        let weeks: [CompletenessWeek] = starts.enumerated().map { index, start in
            let isCurrent = index == starts.count - 1
            let elapsed = isCurrent
                ? (calendar.dateComponents([.day], from: start,
                                           to: today).day ?? 0) + 1
                : 7
            let end = calendar.date(byAdding: .day, value: elapsed,
                                    to: start) ?? start
            var categoryDays = 0
            var full = 0
            var empty = 0
            for days in recordedDays {
                let inWeek = days.filter { $0 >= start && $0 < end }.count
                categoryDays += inWeek
                if inWeek == elapsed { full += 1 }
                if inWeek == 0 { empty += 1 }
            }
            let possible = usable.count * elapsed
            let percent = possible > 0
                ? Int((Double(categoryDays) / Double(possible) * 100).rounded())
                : nil
            let month = calendar.component(.month, from: start)
            let day = calendar.component(.day, from: start)
            let label = isCurrent
                ? "本周至今（\(month)月\(day)日起，已过 \(elapsed) 天）"
                : "\(month)月\(day)日起一周"
            let line: String
            if usable.isEmpty {
                line = "\(label)：本轮没有可统计的指标，暂不能判断完整度"
                    + "（不等于没有记录）"
            } else if categoryDays == 0 {
                line = "\(label)：\(usable.count) 类指标都没有记录，完整度 0%"
                    + "（缺失不等于正常，先确认手表同步）"
            } else {
                var text = "\(label)：完整度 \(percent ?? 0)%"
                    + "（记录 \(categoryDays)/\(possible) 类·天，"
                    + "\(full) 类每天都有、\(empty) 类暂无）"
                if isCurrent {
                    text += "；本周还没过完，不与整周直接比"
                }
                line = text
            }
            return CompletenessWeek(weekStart: start, elapsedDays: elapsed,
                                    categoryDays: categoryDays,
                                    possibleCategoryDays: possible,
                                    completenessPercent: percent,
                                    fullCategories: full,
                                    emptyCategories: empty,
                                    isCurrentWeek: isCurrent, line: line)
        }
        let summary: String
        let completeWeeks = weeks.filter { !$0.isCurrentWeek }
        if usable.isEmpty {
            summary = "完整度：本轮指标读取失败，暂不能判断记录完整度"
                + "（不等于没有记录）。"
        } else if completeWeeks.count >= 5,
                  let recent = completeWeeks.last {
            let prior = Array(completeWeeks.dropLast().suffix(4))
            let priorDays = prior.reduce(0) { $0 + $1.categoryDays }
            let priorPossible = prior.reduce(0) { $0 + $1.possibleCategoryDays }
            if recent.categoryDays == 0 && priorDays == 0 {
                summary = "完整度：近 5 个完整周都暂无记录，缺失不等于正常，"
                    + "先确认手表同步与佩戴。完整度只说明记录齐不齐，"
                    + "不是健康分数。"
            } else {
                let recentRatio = Double(recent.categoryDays)
                    / Double(max(1, recent.possibleCategoryDays))
                let priorRatio = Double(priorDays)
                    / Double(max(1, priorPossible))
                let delta = Int(((recentRatio - priorRatio) * 100).rounded())
                let signed = delta > 0 ? "+\(delta)" : "\(delta)"
                let trend = abs(delta) <= 5 ? "基本接近"
                    : (delta > 0 ? "记录更齐了" : "记录变少了")
                summary = "完整度：最近一个完整周 \(recent.completenessPercent ?? 0)%"
                    + "，此前 4 个完整周平均约 "
                    + "\(Int((priorRatio * 100).rounded()))%"
                    + "（\(signed) 个百分点，\(trend)）。"
                    + "完整度只说明记录齐不齐，不是健康分数。"
            }
        } else {
            summary = "完整度：完整周还不够多，先逐周看记录齐不齐。"
                + "完整度只说明记录齐不齐，不是健康分数。"
        }
        return CompletenessCalendar(weeks: weeks,
                                    readFailedCategoryNames: failedNames,
                                    summaryLine: summary)
    }

    // MARK: - 指标年龄分布（最近记录距今天数分档）

    public struct AgeBand: Equatable {
        public let label: String
        public let names: [String]
        public var count: Int { names.count }
        public let line: String
    }

    public struct AgeDistribution: Equatable {
        /// 固定七档：今天 / 昨天至 3 天前 / 4–7 天前 / 8–30 天前 /
        /// 超 30 天前 / 暂无记录 / 读取失败。
        public let bands: [AgeBand]
        /// 有记录指标的年龄中位数（天）；一类都没有时为 nil。
        public let medianAgeDays: Double?
        /// 年龄最大（最久没更新）的指标名与天数；无记录时为 nil。
        public let oldestName: String?
        public let oldestAgeDays: Int?
        public let summaryLine: String
    }

    /// 每类指标按最近一条记录的年龄归档。未来点不计，
    /// 读取失败单独一档、不进中位数；暂无记录明示缺失不等于正常，
    /// 年龄大只提示确认同步与佩戴，不判断身体状态。
    public static func ageDistribution(categories: [CategoryInput],
                                       now: Date,
                                       calendar: Calendar = .current)
        -> AgeDistribution {
        let today = calendar.startOfDay(for: now)
        let labels = ["今天", "昨天至 3 天前", "4–7 天前", "8–30 天前",
                      "超 30 天前", "暂无记录", "读取失败"]
        var bandNames: [[String]] = Array(repeating: [], count: labels.count)
        var ages: [(name: String, age: Int)] = []
        for category in categories {
            if category.readFailed {
                bandNames[6].append(category.name)
                continue
            }
            let days = recordedDaySet(points: category.points, today: today,
                                      calendar: calendar)
            guard let last = days.max() else {
                bandNames[5].append(category.name)
                continue
            }
            let age = max(0, calendar.dateComponents([.day], from: last,
                                                    to: today).day ?? 0)
            ages.append((category.name, age))
            switch age {
            case 0: bandNames[0].append(category.name)
            case 1...3: bandNames[1].append(category.name)
            case 4...7: bandNames[2].append(category.name)
            case 8...30: bandNames[3].append(category.name)
            default: bandNames[4].append(category.name)
            }
        }
        let bands: [AgeBand] = labels.enumerated().map { index, label in
            let names = bandNames[index]
            let line = names.isEmpty
                ? "\(label)：0 类"
                : "\(label)：\(names.count) 类（\(names.joined(separator: "、"))）"
            return AgeBand(label: label, names: names, line: line)
        }
        let sortedAges = ages.map(\.age).sorted()
        let median: Double?
        if sortedAges.isEmpty {
            median = nil
        } else if sortedAges.count % 2 == 1 {
            median = Double(sortedAges[sortedAges.count / 2])
        } else {
            median = Double(sortedAges[sortedAges.count / 2 - 1]
                            + sortedAges[sortedAges.count / 2]) / 2
        }
        let oldest = ages.max { $0.age < $1.age }
        let summary: String
        if categories.isEmpty {
            summary = "指标年龄：本轮没有可统计的指标，暂不能判断新旧。"
        } else if ages.isEmpty && bandNames[6].count == categories.count {
            summary = "指标年龄：本轮指标读取失败，暂不能判断新旧"
                + "（不等于没有记录）。"
        } else if ages.isEmpty {
            summary = "指标年龄：各类都暂无记录，缺失不等于正常，"
                + "先确认手表同步与佩戴。"
        } else {
            let medianText = median.map { value -> String in
                value == value.rounded()
                    ? "\(Int(value)) 天" : String(format: "%.1f 天", value)
            } ?? "暂无"
            var text = "指标年龄：有记录的 \(ages.count) 类最近记录年龄"
                + "中位数 \(medianText)"
            if let oldest, oldest.age >= 8 {
                text += "；最久没更新的是\(oldest.name)"
                    + "（\(oldest.age) 天前），先确认同步与佩戴"
            }
            if !bandNames[5].isEmpty {
                text += "；\(bandNames[5].joined(separator: "、"))暂无记录"
                    + "（缺失不等于正常）"
            }
            if !bandNames[6].isEmpty {
                text += "；\(bandNames[6].joined(separator: "、"))本轮读取失败"
                    + "（不等于没有记录）"
            }
            summary = text + "。年龄只说明记录新不新，不代表身体好坏。"
        }
        return AgeDistribution(bands: bands, medianAgeDays: median,
                               oldestName: oldest?.name,
                               oldestAgeDays: oldest?.age,
                               summaryLine: summary)
    }

    // MARK: - 内部计算

    /// 有记录的自然日集合：同日多点算一天，未来点与非有限值剔除。
    private static func recordedDaySet(points: [TrendPoint], today: Date,
                                       calendar: Calendar) -> Set<Date> {
        var days: Set<Date> = []
        for point in points where point.value.isFinite {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day <= today else { continue }
            days.insert(day)
        }
        return days
    }

    /// 所在自然周的周一零点（固定周一起始，不随地区设置变化）。
    private static func mondayStart(of day: Date,
                                    calendar: Calendar) -> Date {
        let weekday = calendar.component(.weekday, from: day)
        let offset = (weekday + 5) % 7
        return calendar.date(byAdding: .day, value: -offset, to: day) ?? day
    }
}
