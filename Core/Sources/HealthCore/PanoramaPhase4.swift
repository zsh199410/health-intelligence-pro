import Foundation

/// Build 90 身体全景四期：指标新鲜度周历与覆盖率趋势。
/// 两者都只描述记录齐不齐、新不新，不代表身体好坏；
/// 没更新不等于身体异常，缺失不等于正常，无记录日不按零计算，
/// 读取失败单独成态、不进分母。
public enum PanoramaPhase4 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    // MARK: - 指标新鲜度周历（最近 8 个自然周，周一起始）

    public struct FreshnessWeek: Equatable {
        public let weekStart: Date
        /// 该周至少有 1 天记录的指标类数（读取失败类不计）。
        public let activeCategories: Int
        /// 参与统计的指标类数（不含读取失败类）。
        public let totalCategories: Int
        /// 该周各类有记录天数之和（类×天）。
        public let categoryDays: Int
        public let isCurrentWeek: Bool
        public let line: String
    }

    public struct FreshnessCalendar: Equatable {
        /// 由旧到新，最后一周是本周至今。
        public let weeks: [FreshnessWeek]
        /// 最近记录距今 ≥7 天或从无记录的指标名（读取失败不列入）。
        public let staleCategoryNames: [String]
        /// 本轮读取失败的指标名。
        public let readFailedCategoryNames: [String]
        public let summaryLine: String
    }

    /// 逐周数「有几类指标在更新」：同日多点只算一天，
    /// 未来点不计；本周未过完标注「本周至今」、不与整周直接比。
    /// 停更名单只提示确认手表同步，不判断身体状态。
    public static func freshnessCalendar(categories: [CategoryInput],
                                         now: Date,
                                         calendar: Calendar = .current,
                                         weekCount: Int = 8) -> FreshnessCalendar {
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
        let weeks: [FreshnessWeek] = starts.enumerated().map { index, start in
            let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
            var active = 0
            var categoryDays = 0
            for days in recordedDays {
                let inWeek = days.filter { $0 >= start && $0 < end }.count
                if inWeek > 0 { active += 1 }
                categoryDays += inWeek
            }
            let isCurrent = index == starts.count - 1
            let month = calendar.component(.month, from: start)
            let day = calendar.component(.day, from: start)
            let label = isCurrent
                ? "本周至今（\(month)月\(day)日起）"
                : "\(month)月\(day)日起一周"
            let line: String
            if usable.isEmpty {
                line = "\(label)：本轮没有可统计的指标，暂不能判断新鲜度"
            } else if active == 0 {
                line = "\(label)：\(usable.count) 类指标都没有记录"
                    + "（不等于身体异常，先确认手表同步）"
            } else {
                var text = "\(label)：\(usable.count) 类指标中 \(active) 类有更新，"
                    + "合计记录 \(categoryDays) 类·天"
                if isCurrent {
                    text += "；本周还没过完，不与整周直接比"
                }
                line = text
            }
            return FreshnessWeek(weekStart: start,
                                 activeCategories: active,
                                 totalCategories: usable.count,
                                 categoryDays: categoryDays,
                                 isCurrentWeek: isCurrent, line: line)
        }
        var staleNames: [String] = []
        for (index, category) in usable.enumerated() {
            guard let last = recordedDays[index].max() else {
                staleNames.append(category.name)
                continue
            }
            let age = calendar.dateComponents([.day], from: last,
                                              to: today).day ?? 0
            if age >= 7 { staleNames.append(category.name) }
        }
        let summary: String
        if usable.isEmpty {
            summary = "新鲜度：本轮指标读取失败，暂不能判断更新情况（不等于没有记录）。"
        } else if staleNames.isEmpty {
            summary = "新鲜度：\(usable.count) 类指标最近 7 天内都有更新。"
                + "新鲜只说明记录跟得上，不代表身体好坏。"
        } else {
            summary = "新鲜度：\(staleNames.joined(separator: "、"))已 7 天以上未更新"
                + "或暂无记录，先确认手表同步与佩戴；没更新不等于身体异常。"
        }
        return FreshnessCalendar(weeks: weeks,
                                 staleCategoryNames: staleNames,
                                 readFailedCategoryNames: failedNames,
                                 summaryLine: summary)
    }

    // MARK: - 覆盖率趋势（近 4 个完整周 vs 此前 4 个完整周）

    public struct CoverageTrendRow: Equatable {
        public let name: String
        /// 近 4 个完整周有记录天数（满 28 天）。
        public let recentDays: Int
        /// 此前 4 个完整周有记录天数（满 28 天）。
        public let priorDays: Int
        /// 覆盖率差（百分点）；读取失败为 nil。
        public let deltaPoints: Int?
        public let line: String
    }

    /// 本周未过完不进窗：近段为上周一起往前 4 周，
    /// 前段再往前 4 周。±5 个百分点内算基本接近；
    /// 两段都无记录明说缺失，不把 0% 说成正常。
    public static func coverageTrend(categories: [CategoryInput],
                                     now: Date,
                                     calendar: Calendar = .current)
        -> [CoverageTrendRow] {
        let today = calendar.startOfDay(for: now)
        let currentStart = mondayStart(of: today, calendar: calendar)
        guard let recentStart = calendar.date(byAdding: .day, value: -28,
                                              to: currentStart),
              let priorStart = calendar.date(byAdding: .day, value: -56,
                                             to: currentStart)
        else { return [] }
        return categories.map { category in
            if category.readFailed {
                return CoverageTrendRow(
                    name: category.name, recentDays: 0, priorDays: 0,
                    deltaPoints: nil,
                    line: "\(category.name)：本轮读取失败，暂不能判断覆盖率趋势"
                        + "（不等于没有记录）")
            }
            let days = recordedDaySet(points: category.points, today: today,
                                      calendar: calendar)
            let recent = days.filter {
                $0 >= recentStart && $0 < currentStart
            }.count
            let prior = days.filter {
                $0 >= priorStart && $0 < recentStart
            }.count
            let recentPercent = Int((Double(recent) / 28 * 100).rounded())
            let priorPercent = Int((Double(prior) / 28 * 100).rounded())
            let delta = recentPercent - priorPercent
            let line: String
            if recent == 0 && prior == 0 {
                line = "\(category.name)：近 8 个完整周都暂无记录，"
                    + "缺失不等于正常，戴表同步后这里会补上"
            } else {
                let signed = delta > 0 ? "+\(delta)" : "\(delta)"
                let trend = abs(delta) <= 5 ? "基本接近"
                    : (delta > 0 ? "记录更齐了" : "记录变少了")
                line = "\(category.name)：近 4 个完整周覆盖 \(recent)/28 天"
                    + "（\(recentPercent)%），此前 4 周 \(prior)/28 天"
                    + "（\(priorPercent)%），\(signed) 个百分点，\(trend)。"
                    + "覆盖只说明记录齐不齐，不代表身体好坏。"
            }
            return CoverageTrendRow(name: category.name, recentDays: recent,
                                    priorDays: prior, deltaPoints: delta,
                                    line: line)
        }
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
