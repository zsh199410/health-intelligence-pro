import Foundation

/// Build 80 身体全景深化：指标覆盖矩阵与单日异常波动提示。
/// 覆盖只说明数据齐不齐、新不新，不代表身体好坏，缺失不等于正常；
/// 波动只提示留意与复测，不作诊断、不生成合成总分。
public enum PanoramaDeepening {

    /// 一类指标的输入（名称、趋势点、读取是否失败、格式化由调用方给）。
    public struct CategoryInput {
        public let name: String
        public let points: [TrendPoint]
        public let readFailed: Bool
        public let formatValue: (Double) -> String

        public init(name: String, points: [TrendPoint], readFailed: Bool = false,
                    formatValue: @escaping (Double) -> String) {
            self.name = name
            self.points = points
            self.readFailed = readFailed
            self.formatValue = formatValue
        }
    }

    // MARK: - 指标覆盖矩阵

    public struct CoverageRow: Equatable {
        public let name: String
        public let recordedDays: Int
        public let windowDays: Int
        /// 最近记录距今天数；无记录为 nil。
        public let lastAgeDays: Int?
        public let statusText: String
        public let line: String
    }

    /// 每类指标在全景范围内的覆盖：有记录天数/窗口天数、最近记录
    /// 多久以前、覆盖状态。读取失败单独成态，不等于没有记录；
    /// 暂无记录明示缺失不等于正常。缺测不补零。
    public static func coverageMatrix(categories: [CategoryInput],
                                      range: BodyPanorama.PanoramaRange,
                                      now: Date,
                                      calendar: Calendar = .current) -> [CoverageRow] {
        let today = calendar.startOfDay(for: now)
        return categories.map { category in
            let series = BodyPanorama.rangeSeries(points: category.points,
                                                  range: range, now: now,
                                                  calendar: calendar)
            let recorded = min(series.count, range.rawValue)
            let lastAge = series.last.map {
                max(0, calendar.dateComponents([.day], from: $0.recordedAt,
                                               to: today).day ?? 0)
            }
            let ratio = Double(recorded) / Double(range.rawValue)
            let percent = Int((ratio * 100).rounded())
            let status: String
            if category.readFailed {
                status = "读取失败"
            } else if recorded == 0 {
                status = "暂无记录"
            } else if ratio >= 0.7 {
                status = "覆盖较全"
            } else if ratio >= 0.4 {
                status = "部分覆盖"
            } else {
                status = "记录较少"
            }
            let line: String
            if category.readFailed {
                line = recorded > 0
                    ? "\(category.name)：\(range.title)有记录 \(recorded)/\(range.rawValue) 天，但本轮读取失败，覆盖可能不完整（不等于没有记录）"
                    : "\(category.name)：本轮读取失败，暂不能判断覆盖（不等于没有记录）"
            } else if recorded == 0 {
                line = "\(category.name)：\(range.title)暂无记录，缺失不等于正常，戴表同步后这里会补上"
            } else {
                let ageText: String
                switch lastAge ?? 0 {
                case 0: ageText = "最近记录今天"
                case 1: ageText = "最近记录昨天"
                default: ageText = "最近记录 \(lastAge ?? 0) 天前"
                }
                var text = "\(category.name)：\(range.title)有记录 \(recorded)/\(range.rawValue) 天（\(percent)%），\(status)，\(ageText)"
                if let lastAge, lastAge >= 7 {
                    text += "，已 \(lastAge) 天未更新，先确认手表同步"
                }
                line = text
            }
            return CoverageRow(name: category.name, recordedDays: recorded,
                               windowDays: range.rawValue, lastAgeDays: lastAge,
                               statusText: status, line: line)
        }
    }

    /// 覆盖矩阵汇总一行：只数各类状态，不打健康分。
    public static func coverageSummary(rows: [CoverageRow],
                                       range: BodyPanorama.PanoramaRange) -> String {
        guard !rows.isEmpty else { return "覆盖矩阵：暂无可统计的指标。" }
        let order = ["覆盖较全", "部分覆盖", "记录较少", "暂无记录", "读取失败"]
        let parts = order.compactMap { status -> String? in
            let count = rows.filter { $0.statusText == status }.count
            return count > 0 ? "\(status) \(count) 类" : nil
        }
        return "覆盖矩阵（\(range.title)）：\(rows.count) 类指标中"
            + parts.joined(separator: "、")
            + "。覆盖只说明数据齐不齐，不代表身体好坏。"
    }

    // MARK: - 单日异常波动提示（只提示不诊断）

    /// 近 14 天内相邻两自然日跳变达到阈值（默认 25%），且跳变后
    /// 数值偏离此前常见水平（此前日中位数）达到 20% 时，给一条
    /// 波动提示；每类至多一条，按跳变幅度取前 limit 类。
    /// 隔天缺测的跳变不算相邻跳变；记录不足 8 天的类不判断。
    /// 无明显跳变或数据不足都明说，不把「没提示」说成「正常」。
    public static func fluctuationHints(categories: [CategoryInput],
                                        now: Date,
                                        calendar: Calendar = .current,
                                        jumpThreshold: Double = 0.25,
                                        deviationThreshold: Double = 0.20,
                                        limit: Int = 2) -> [String] {
        var flagged: [(line: String, magnitude: Double)] = []
        var judgedCount = 0
        for category in categories where !category.readFailed {
            let series = BodyPanorama.dailySeries(points: category.points, now: now,
                                                  calendar: calendar, windowDays: 21)
            guard series.count >= 8 else { continue }
            judgedCount += 1
            guard let hit = largestJump(category: category, series: series,
                                        now: now, calendar: calendar,
                                        jumpThreshold: jumpThreshold,
                                        deviationThreshold: deviationThreshold)
            else { continue }
            flagged.append(hit)
        }
        if !flagged.isEmpty {
            return flagged.sorted { $0.magnitude > $1.magnitude }
                .prefix(max(1, limit)).map(\.line)
        }
        if judgedCount == 0 {
            return ["波动提示：各类指标近 21 天记录都不足 8 天，暂不能判断单日波动，先积累记录。"]
        }
        return ["波动提示：近 14 天未见明显单日跳变（已判断 \(judgedCount) 类）；没有提示只说明没测到大跳变，不等于一切正常。"]
    }

    private static func largestJump(category: CategoryInput, series: [TrendPoint],
                                    now: Date, calendar: Calendar,
                                    jumpThreshold: Double,
                                    deviationThreshold: Double) -> (line: String, magnitude: Double)? {
        let today = calendar.startOfDay(for: now)
        var best: (line: String, magnitude: Double)?
        for index in 1..<series.count {
            let previous = series[index - 1]
            let current = series[index]
            let gap = calendar.dateComponents([.day], from: previous.recordedAt,
                                              to: current.recordedAt).day ?? 0
            guard gap == 1, previous.value > 0 else { continue }
            let age = calendar.dateComponents([.day], from: current.recordedAt,
                                              to: today).day ?? 99
            guard age >= 0, age <= 13 else { continue }
            let jump = (current.value - previous.value) / previous.value
            guard abs(jump) >= jumpThreshold else { continue }
            let priorValues = series[..<index].map(\.value)
            guard priorValues.count >= 5,
                  let typical = median(priorValues), typical > 0 else { continue }
            let deviation = (current.value - typical) / typical
            guard abs(deviation) >= deviationThreshold else { continue }
            if let existing = best, existing.magnitude >= abs(jump) { continue }
            let whenText: String
            switch age {
            case 0: whenText = "今天"
            case 1: whenText = "昨天"
            default: whenText = "\(age) 天前"
            }
            let percent = Int((jump * 100).rounded())
            let signed = percent > 0 ? "+\(percent)%" : "\(percent)%"
            let line = "波动提示：\(category.name)\(whenText)单日由 "
                + "\(category.formatValue(previous.value)) 变为 "
                + "\(category.formatValue(current.value))（\(signed)），"
                + "也偏离此前常见水平 \(category.formatValue(typical))。"
                + "单日跳变可能来自测量条件、作息或活动，只提示留意与复测，不作诊断；"
                + "若伴随胸痛、呼吸困难或明显不适请及时就医。"
            best = (line, abs(jump))
        }
        return best
    }

    private static func median(_ values: [Double]) -> Double? {
        let numbers = values.filter(\.isFinite).sorted()
        guard !numbers.isEmpty else { return nil }
        let middle = numbers.count / 2
        return numbers.count.isMultiple(of: 2)
            ? (numbers[middle - 1] + numbers[middle]) / 2
            : numbers[middle]
    }
}
