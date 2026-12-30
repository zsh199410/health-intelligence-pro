import Foundation

// Build 92 线B：心电四期（分类季节趋势、测量时段规律）。
// 口径：分类是苹果系统对单次测量的标注，这里只数构成、不解释含义、不作诊断；
// 季节/时段只描述记录分布；无记录明说，不填零、不冒充正常。
// 注意：页面传入的记录只覆盖近 90 天，更早的季节可能只有部分记录甚至没有，
// 「没有记录」只说明这批数据里没有，不等于当时没测。

/// 分类季节趋势：最近五个自然季逐季的系统分类构成。
public struct ECGClassificationSeasonalTrend: Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public let classification: String
        public let count: Int
        /// 该季总条数为零时不会生成行；有行时占比必有值。
        public let share: Double
        public var id: String { classification }
        public var lineText: String {
            String(format: "%d 条 · 占 %.0f%%", count, share * 100)
        }
    }

    public struct Season: Equatable, Sendable, Identifiable {
        public let label: String
        public let isCurrentSeason: Bool
        public let count: Int
        public let rows: [Row]
        public var id: String { label }

        public var lineText: String {
            let prefix = isCurrentSeason ? "本季 " : ""
            guard count > 0 else {
                return prefix + label + "没有记录。"
            }
            let composition = rows
                .map { $0.classification + " " + $0.lineText }
                .joined(separator: "、")
            return prefix + label + "共 \(count) 条：" + composition + "。"
        }
    }

    /// 五个季节实例，最旧在前（去年同季至本季）。
    public let seasons: [Season]
    public let futureExcluded: Int

    public var summaryLine: String {
        let recorded = seasons.filter { $0.count > 0 }
        guard !recorded.isEmpty else {
            return "最近五个季节还没有心电记录，分类构成无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts: [String] = []
        if let current = seasons.last, let previous = seasons.dropLast().last {
            parts.append(comparisonText(current: current, other: previous,
                                        otherName: "上一季"))
        }
        if let current = seasons.last, let lastYear = seasons.first,
           seasons.count == 5 {
            parts.append(comparisonText(current: current, other: lastYear,
                                        otherName: "去年同季"))
        }
        var text = parts.joined(separator: " ")
            + "分类是苹果系统对单次测量的标注，这里只数构成、不解释含义、不作诊断；"
            + "本季还没过完，条数不能直接比多少，占比在条数少时波动也大。"
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入（多半是设备时间问题）。"
        }
        return text
    }

    /// 两季各满 5 条才比构成；报告占比变化最大的分类（百分点）。
    /// 并列口径：变化量先四舍五入到千分之一个百分点再比（占比是
    /// 条数相除的浮点数，不取整会出现 30 与 30.000…004 这类假分高下）；
    /// 变化量并列时优先报告对比季已有的分类（构成此消彼长时以原有
    /// 分类表述，新出现的分类次之），仍并列按名称升序，保证结果确定。
    private func comparisonText(current: Season, other: Season,
                                otherName: String) -> String {
        guard current.count >= 5, other.count >= 5 else {
            return "本季与\(otherName)还不能比构成（两边都要满 5 条），先不下结论。"
        }
        let names = Set(current.rows.map(\.classification))
            .union(other.rows.map(\.classification))
        let changes = names.map {
            name -> (name: String, diff: Double, presentInOther: Bool) in
            let currentShare = current.rows
                .first { $0.classification == name }?.share ?? 0
            let otherRow = other.rows
                .first { $0.classification == name }
            let rawDiff = (currentShare - (otherRow?.share ?? 0)) * 100
            return (name, (rawDiff * 1000).rounded() / 1000,
                    otherRow != nil)
        }.sorted {
            if abs($0.diff) != abs($1.diff) { return abs($0.diff) > abs($1.diff) }
            if $0.presentInOther != $1.presentInOther {
                return $0.presentInOther
            }
            return $0.name < $1.name
        }
        guard let biggest = changes.first else {
            return "本季与\(otherName)构成无从比较。"
        }
        if abs(biggest.diff) < 5 {
            return "本季与\(otherName)比：各分类占比变化都在 5 个百分点以内，构成基本接近。"
        }
        let direction = biggest.diff > 0 ? "升" : "降"
        return String(format: "本季与%@比：%@占比变化最大，%@约 %.0f 个百分点。",
                      otherName, biggest.name, direction, abs(biggest.diff))
    }

    private struct SeasonStart {
        let year: Int
        let month: Int  // 3、6、9 或 12
        var label: String {
            let name: String
            let months: String
            switch month {
            case 3: name = "春"; months = "3–5月"
            case 6: name = "夏"; months = "6–8月"
            case 9: name = "秋"; months = "9–11月"
            default: name = "冬"; months = "12–2月"
            }
            return "\(year)年\(name)（\(months)）"
        }
    }

    private static func seasonStart(of date: Date,
                                    calendar: Calendar) -> SeasonStart {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        switch month {
        case 3...5: return SeasonStart(year: year, month: 3)
        case 6...8: return SeasonStart(year: year, month: 6)
        case 9...11: return SeasonStart(year: year, month: 9)
        case 12: return SeasonStart(year: year, month: 12)
        default: return SeasonStart(year: year - 1, month: 12)
        }
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationSeasonalTrend {
        let current = seasonStart(of: now, calendar: calendar)
        guard let currentStart = calendar.date(from: DateComponents(
            year: current.year, month: current.month, day: 1)) else {
            return ECGClassificationSeasonalTrend(seasons: [],
                                                  futureExcluded: 0)
        }
        var starts: [(info: SeasonStart, start: Date, end: Date)] = []
        for offset in stride(from: 4, through: 0, by: -1) {
            guard let start = calendar.date(
                byAdding: .month, value: -3 * offset, to: currentStart),
                  let end = calendar.date(byAdding: .month, value: 3,
                                          to: start) else { continue }
            starts.append((seasonStart(of: start, calendar: calendar),
                           start, end))
        }
        let seasons = starts.enumerated().map { index, entry -> Season in
            let inSeason = records.filter {
                $0.recordedAt >= entry.start && $0.recordedAt < entry.end
                    && $0.recordedAt <= now
            }
            var counts: [String: Int] = [:]
            for record in inSeason {
                counts[record.classification, default: 0] += 1
            }
            let rows = counts.map { name, count in
                Row(classification: name, count: count,
                    share: inSeason.isEmpty ? 0
                        : Double(count) / Double(inSeason.count))
            }.sorted {
                if $0.count != $1.count { return $0.count > $1.count }
                return $0.classification < $1.classification
            }
            return Season(label: entry.info.label,
                          isCurrentSeason: index == starts.count - 1,
                          count: inSeason.count, rows: rows)
        }
        return ECGClassificationSeasonalTrend(
            seasons: seasons,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}

/// 测量时段规律：近 90 天记录落在一天中哪个时段。
/// 只描述测量习惯，不评价该不该测；有不适请及时就医，不要等时段。
public struct ECGMeasurementTimeOfDay: Sendable {
    public struct Period: Equatable, Sendable, Identifiable {
        public let label: String
        public let count: Int
        /// 窗口内无记录时为 nil，不填零占比。
        public let share: Double?
        public var id: String { label }
        public var lineText: String {
            guard count > 0, let share else { return "0 条" }
            return String(format: "%d 条 · 占 %.0f%%", count, share * 100)
        }
    }

    public let windowDays: Int
    public let count: Int
    public let periods: [Period]
    /// 满 6 条且主时段占一半以上时的主时段名；否则为 nil。
    public let mainPeriodLabel: String?
    /// 测量小时中位数（满 6 条才给）；不足为 nil。
    public let medianHour: Double?
    public let futureExcluded: Int

    public var summaryLine: String {
        guard count > 0 else {
            return "最近 \(windowDays) 天没有心电记录，时段无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。"
        }
        var parts = ["共 \(count) 条"]
        if count < 6 {
            parts.append("还太少（不足 6 条），先不判断时段规不规律")
        } else if let mainPeriodLabel,
                  let main = periods.first(where: { $0.label == mainPeriodLabel }),
                  let share = main.share {
            parts.append(String(format: "多在%@测（%d 条，占 %.0f%%），时段较固定",
                                mainPeriodLabel, main.count, share * 100))
        } else {
            parts.append("各时段都有，比较分散")
        }
        if let medianHour {
            parts.append(String(format: "典型测量时刻约 %d 时",
                                Int(medianHour.rounded()) % 24))
        }
        var text = parts.joined(separator: " · ")
            + "。时段只描述测量习惯，不评价该不该测；有不适请及时就医，不要等时段。"
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current,
                                 windowDays: Int = 90) -> ECGMeasurementTimeOfDay {
        let days = max(1, windowDays)
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(days - 1),
                                  to: today) ?? today
        let inWindow = records.filter {
            $0.recordedAt >= start && $0.recordedAt <= now
        }
        let labels = ["凌晨", "上午", "下午", "晚上"]
        let hours = inWindow.map { calendar.component(.hour, from: $0.recordedAt) }
        let periods = labels.enumerated().map { index, label in
            let count = hours.filter { $0 / 6 == index }.count
            return Period(label: label, count: count,
                          share: inWindow.isEmpty ? nil
                              : Double(count) / Double(inWindow.count))
        }
        let main = periods.max { $0.count < $1.count }
        let mainLabel: String?
        if inWindow.count >= 6, let main, let share = main.share,
           share >= 0.5 {
            mainLabel = main.label
        } else {
            mainLabel = nil
        }
        var medianHour: Double?
        if inWindow.count >= 6 {
            let sorted = hours.sorted()
            let mid = sorted.count / 2
            medianHour = sorted.count % 2 == 1
                ? Double(sorted[mid])
                : Double(sorted[mid - 1] + sorted[mid]) / 2
        }
        return ECGMeasurementTimeOfDay(
            windowDays: days,
            count: inWindow.count,
            periods: periods,
            mainPeriodLabel: mainLabel,
            medianHour: medianHour,
            futureExcluded: records.filter { $0.recordedAt > now }.count)
    }
}
