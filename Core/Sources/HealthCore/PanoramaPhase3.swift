import Foundation

/// Build 85 身体全景三期：指标相关性提示与季节对比。
/// 相关只说明两类指标在共同记录日里同步变化，不等于因果，
/// 更不作诊断；季节对比只和自己上一季比，不判断好坏，
/// 缺失不等于正常、无记录日不按零计算。
public enum PanoramaPhase3 {

    public typealias CategoryInput = PanoramaDeepening.CategoryInput

    // MARK: - 指标相关性提示（同步变化，不谈因果）

    /// 近 90 天内两两配对：共同记录日 ≥14 天才计算 Pearson 相关，
    /// |r| ≥ 0.5 才提示，按 |r| 取前 limit 对。每日取中位数，
    /// 同日多点不冒充多天；未来点剔除；读取失败的类不参与。
    /// 没有较强同步或共同记录不足都明说，不把「没提示」说成「没关系」。
    public static func correlationHints(categories: [CategoryInput],
                                        now: Date,
                                        calendar: Calendar = .current,
                                        limit: Int = 2) -> [String] {
        let usable = categories.filter { !$0.readFailed }
        let daily = usable.map {
            dailyMedians(points: $0.points, now: now, calendar: calendar,
                         windowDays: 90)
        }
        var flagged: [(line: String, magnitude: Double)] = []
        var judgedPairs = 0
        for i in usable.indices {
            for j in usable.indices where j > i {
                let common = daily[i].keys.filter { daily[j][$0] != nil }.sorted()
                guard common.count >= 14 else { continue }
                let xs = common.map { daily[i][$0]! }
                let ys = common.map { daily[j][$0]! }
                guard let r = pearson(xs, ys) else { continue }
                judgedPairs += 1
                guard abs(r) >= 0.5 else { continue }
                let direction = r > 0 ? "同向" : "反向"
                let strength = abs(r) >= 0.7 ? "较强" : "中等"
                let line = "同步提示：近 90 天\(usable[i].name)与\(usable[j].name)"
                    + "在共同记录的 \(common.count) 天里呈\(strength)\(direction)同步"
                    + "（相关系数 \(twoDecimals(r))）。"
                    + "同步变化不等于因果，可能共同受作息、活动或测量条件影响，"
                    + "只作观察参考，不作诊断。"
                flagged.append((line, abs(r)))
            }
        }
        if !flagged.isEmpty {
            return flagged.sorted { $0.magnitude > $1.magnitude }
                .prefix(max(1, limit)).map(\.line)
        }
        if judgedPairs == 0 {
            return ["同步提示：各类指标近 90 天共同记录都不足 14 天，暂不能判断同步变化，先积累记录。"]
        }
        return ["同步提示：近 90 天已判断 \(judgedPairs) 对指标，未见较强同步变化；没有提示只说明没测到明显同步，不等于指标之间没有关系。"]
    }

    // MARK: - 季节对比（本季至今 vs 上季同长度）

    public struct SeasonalRow: Equatable {
        public let name: String
        public let currentDays: Int
        public let previousDays: Int
        public let line: String
    }

    /// 自然季（1–3 / 4–6 / 7–9 / 10–12 月）：本季完整日
    /// （季初至昨日）与上季同长度前段逐类比日中位数的中位数。
    /// 两段各 ≥14 天才给增幅；不足明说先不比较。
    /// 今天未走完不进窗；无记录日不按零进分母。
    public static func seasonalComparison(categories: [CategoryInput],
                                          now: Date,
                                          calendar: Calendar = .current) -> [SeasonalRow] {
        let today = calendar.startOfDay(for: now)
        let month = calendar.component(.month, from: today)
        let seasonStartMonth = ((month - 1) / 3) * 3 + 1
        var startComponents = calendar.dateComponents([.year], from: today)
        startComponents.month = seasonStartMonth
        startComponents.day = 1
        guard let seasonStart = calendar.date(from: startComponents),
              let previousStart = calendar.date(byAdding: .month, value: -3,
                                                to: seasonStart)
        else { return [] }
        let elapsed = max(0, calendar.dateComponents(
            [.day], from: seasonStart, to: today).day ?? 0)
        let previousEnd = calendar.date(byAdding: .day, value: elapsed,
                                        to: previousStart) ?? previousStart
        let currentLabel = "本季（\(seasonStartMonth)–\(seasonStartMonth + 2)月）至今"
        let previousLabel = "上季同长度"
        return categories.map { category in
            if category.readFailed {
                return SeasonalRow(
                    name: category.name, currentDays: 0, previousDays: 0,
                    line: "\(category.name)：本轮读取失败，暂不能做季节对比（不等于没有记录）")
            }
            let daily = dailyMedians(points: category.points, now: now,
                                     calendar: calendar, windowDays: 400)
            let current = daily.filter { $0.key >= seasonStart && $0.key < today }
                .map(\.value)
            let previous = daily.filter {
                $0.key >= previousStart && $0.key < previousEnd
            }.map(\.value)
            let line: String
            if current.count >= 14, previous.count >= 14,
               let currentMedian = median(current),
               let previousMedian = median(previous), previousMedian != 0 {
                let change = (currentMedian - previousMedian)
                    / abs(previousMedian) * 100
                let rounded = Int(change.rounded())
                let signed = rounded > 0 ? "+\(rounded)%" : "\(rounded)%"
                let trend = abs(change) < 3 ? "基本平稳"
                    : (change > 0 ? "高于上季" : "低于上季")
                line = "\(category.name)：\(currentLabel)中位数 "
                    + "\(category.formatValue(currentMedian))（\(current.count) 天），"
                    + "\(previousLabel) \(category.formatValue(previousMedian))"
                    + "（\(previous.count) 天），\(signed)，\(trend)。"
                    + "只和自己上一季比，不判断好坏。"
            } else {
                line = "\(category.name)：\(currentLabel)有记录 \(current.count) 天、"
                    + "\(previousLabel) \(previous.count) 天，两段各满 14 天才比较，"
                    + "先不下结论；没记录不等于没发生。"
            }
            return SeasonalRow(name: category.name,
                               currentDays: current.count,
                               previousDays: previous.count, line: line)
        }
    }

    // MARK: - 内部计算

    /// 近 windowDays 天（含今天）每日中位数，键为自然日零点。
    private static func dailyMedians(points: [TrendPoint], now: Date,
                                     calendar: Calendar,
                                     windowDays: Int) -> [Date: Double] {
        let today = calendar.startOfDay(for: now)
        guard let windowStart = calendar.date(
            byAdding: .day, value: -(windowDays - 1), to: today)
        else { return [:] }
        var grouped: [Date: [Double]] = [:]
        for point in points where point.value.isFinite {
            let day = calendar.startOfDay(for: point.recordedAt)
            guard day >= windowStart, day <= today else { continue }
            grouped[day, default: []].append(point.value)
        }
        var result: [Date: Double] = [:]
        for (day, values) in grouped {
            if let value = median(values) { result[day] = value }
        }
        return result
    }

    private static func pearson(_ xs: [Double], _ ys: [Double]) -> Double? {
        guard xs.count == ys.count, xs.count >= 2 else { return nil }
        let count = Double(xs.count)
        let meanX = xs.reduce(0, +) / count
        let meanY = ys.reduce(0, +) / count
        var covariance = 0.0, varianceX = 0.0, varianceY = 0.0
        for index in xs.indices {
            let dx = xs[index] - meanX
            let dy = ys[index] - meanY
            covariance += dx * dy
            varianceX += dx * dx
            varianceY += dy * dy
        }
        guard varianceX > 0, varianceY > 0 else { return nil }
        return covariance / (varianceX * varianceY).squareRoot()
    }

    private static func median(_ values: [Double]) -> Double? {
        let numbers = values.filter(\.isFinite).sorted()
        guard !numbers.isEmpty else { return nil }
        let middle = numbers.count / 2
        return numbers.count.isMultiple(of: 2)
            ? (numbers[middle - 1] + numbers[middle]) / 2
            : numbers[middle]
    }

    private static func twoDecimals(_ value: Double) -> String {
        let scaled = Int((value * 100).rounded())
        let sign = scaled < 0 ? "-" : ""
        let absolute = abs(scaled)
        let fraction = absolute % 100
        return "\(sign)\(absolute / 100).\(fraction < 10 ? "0" : "")\(fraction)"
    }
}
