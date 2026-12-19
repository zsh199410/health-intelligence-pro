import Foundation

/// 周报/月报小结：近 7 天或近 30 天主睡眠、步数、静息心率与 HRV 趋势方向、
/// 把脉次数与常见倾向、体质倾向变化。
/// 只整理已有实测：缺测逐项明示不补零、不插值，无合成总分，不作诊断。
public enum WeeklyHealthSummary {
    public struct DayValue: Equatable, Sendable {
        public let date: Date
        public let value: Double
        public init(date: Date, value: Double) {
            self.date = date
            self.value = value
        }
    }

    public struct PulseSession: Equatable, Sendable {
        public let date: Date
        public let primary: String?
        public init(date: Date, primary: String? = nil) {
            self.date = date
            self.primary = primary
        }
    }

    public struct Inputs: Equatable, Sendable {
        /// 每晚主睡眠时长，单位小时。
        public var sleepHours: [DayValue]
        /// 每日步数。
        public var steps: [DayValue]
        public var restingHeartRate: [DayValue]
        public var hrvSDNN: [DayValue]
        public var pulseSessions: [PulseSession]

        public init(sleepHours: [DayValue] = [], steps: [DayValue] = [],
                    restingHeartRate: [DayValue] = [], hrvSDNN: [DayValue] = [],
                    pulseSessions: [PulseSession] = []) {
            self.sleepHours = sleepHours
            self.steps = steps
            self.restingHeartRate = restingHeartRate
            self.hrvSDNN = hrvSDNN
            self.pulseSessions = pulseSessions
        }
    }

    public struct Item: Identifiable, Equatable, Sendable {
        public let title: String
        public let detail: String
        public var id: String { title }
        public init(title: String, detail: String) {
            self.title = title
            self.detail = detail
        }
    }

    public struct Result: Equatable, Sendable {
        public let periodDays: Int
        public let items: [Item]
        /// 数据不足而没有结论的项目名，逐项明示。
        public let missingItems: [String]
        public var textLines: [String] {
            var lines = [(periodDays == 7 ? "本周小结 · 近7天" : "月报小结 · 近30天") + "（只整理实测，无合成总分，不作诊断）"]
            lines += items.map { $0.title + "：" + $0.detail }
            if !missingItems.isEmpty {
                lines.append("数据不足未纳入：" + missingItems.joined(separator: "、")
                    + "。缺失不等于正常。")
            }
            return lines
        }

    /// 分享文本：正文后附数据来源与缺失说明，口径与页面一致。
    public func shareText(sourceNote: String) -> String {
        var lines = textLines
        lines.append("数据来源：" + sourceNote)
        lines.append("缺失说明：没有记录的项目逐项列在上文，缺失不等于正常，"
            + "可能是未授权、未佩戴或未测量；本小结只整理实测，不作诊断。")
        return lines.joined(separator: "\n")
    }
    }


    public static func generate(_ inputs: Inputs, now: Date,
                                calendar: Calendar = .current,
                                periodDays: Int = 7) -> Result {
        let days = periodDays == 30 ? 30 : 7
        let range = days == 7 ? "近7天" : "近30天"
        let earlyLabel = days == 7 ? "周初" : "月初"
        let start = calendar.date(byAdding: .day, value: -days, to: now) ?? now
        func window(_ values: [DayValue]) -> [DayValue] {
            values.filter {
                $0.value.isFinite && $0.value > 0
                    && $0.date > start && $0.date <= now
            }.sorted { $0.date < $1.date }
        }
        var items: [Item] = []
        var missing: [String] = []

        // 主睡眠均值与规律性。
        let sleep = window(inputs.sleepHours)
        if sleep.isEmpty {
            missing.append("主睡眠")
            items.append(Item(title: "主睡眠",
                              detail: range + "暂无主睡眠记录，戴表睡觉后这里会给出时长与规律性。"))
        } else {
            let hours = sleep.map(\.value)
            let mean = hours.reduce(0, +) / Double(hours.count)
            var detail = "有记录 " + String(sleep.count) + " 晚，平均 "
                + fmt(mean, 1) + " 小时"
            if hours.count >= 2, let low = hours.min(), let high = hours.max() {
                let spread = high - low
                detail += "，最短 " + fmt(low, 1) + " 小时、最长 " + fmt(high, 1)
                    + " 小时，相差 " + fmt(spread, 1) + " 小时"
                detail += spread <= 1 ? "，作息比较规律。" : "，作息波动偏大，固定入睡时间会更稳。"
            } else {
                detail += "；只有一晚记录，规律性还看不出来。"
            }
            items.append(Item(title: "主睡眠", detail: detail))
        }

        // 步数。
        let steps = window(inputs.steps)
        if steps.isEmpty {
            missing.append("步数")
            items.append(Item(title: "步数与活动",
                              detail: range + "暂无步数记录。"))
        } else {
            let values = steps.map(\.value)
            let mean = values.reduce(0, +) / Double(values.count)
            items.append(Item(title: "步数与活动",
                              detail: "有记录 " + String(steps.count) + " 天，日均 "
                                + fmt(mean) + " 步。"))
        }

        // 静息心率与 HRV 趋势方向。
        let trendMinDays = days == 7 ? 4 : 8
        items.append(trendItem(title: "静息心率", unit: "次/分",
                               values: window(inputs.restingHeartRate),
                               range: range, earlyLabel: earlyLabel,
                               minDays: trendMinDays, missing: &missing))
        items.append(trendItem(title: "HRV SDNN", unit: "毫秒",
                               values: window(inputs.hrvSDNN),
                               range: range, earlyLabel: earlyLabel,
                               minDays: trendMinDays, missing: &missing))

        // 把脉次数与常见倾向、倾向变化。
        let sessions = inputs.pulseSessions
            .filter { $0.date > start && $0.date <= now }
            .sorted { $0.date < $1.date }
        if sessions.isEmpty {
            missing.append("把脉记录")
            items.append(Item(title: "把脉",
                              detail: range + "还没有把脉记录，测一次后这里会汇总常见倾向。"))
        } else {
            var detail = range + "把脉 " + String(sessions.count) + " 次"
            let primaries = sessions.compactMap { session -> String? in
                guard let primary = session.primary, !primary.isEmpty else { return nil }
                return primary
            }
            if primaries.isEmpty {
                missing.append("体质倾向")
                detail += "，但没有可用的倾向推测（需要有效脉率）。"
            } else {
                let counts = Dictionary(grouping: primaries, by: { $0 })
                    .mapValues(\.count)
                if let common = counts.max(by: { $0.value < $1.value }) {
                    detail += "，常见倾向" + common.key + "（"
                        + String(common.value) + "/" + String(primaries.count) + " 次）"
                }
                if let first = primaries.first, let last = primaries.last {
                    detail += first == last
                        ? (days == 7 ? "，本周倾向没有变。" : "，本月倾向没有变。")
                        : "，倾向由" + earlyLabel + "的" + first + "变为最近的" + last
                            + (days == 7 ? "；单周变化先看连续记录，不急着下结论。"
                               : "；单月变化先看连续记录，不急着下结论。")
                }
            }
            items.append(Item(title: "把脉", detail: detail))
        }

        return Result(periodDays: days, items: items, missingItems: missing)
    }

    /// 前半段与后半段日值中位数对比方向；记录不足 4 天不下方向。
    private static func trendItem(title: String, unit: String,
                                  values: [DayValue], range: String,
                                  earlyLabel: String, minDays: Int,
                                  missing: inout [String]) -> Item {
        guard values.count >= minDays else {
            missing.append(title)
            if values.isEmpty {
                return Item(title: title, detail: range + "暂无记录。")
            }
            return Item(title: title,
                        detail: range + "只有 " + String(values.count)
                            + " 天记录，趋势方向还看不出来（需至少 "
                            + String(minDays) + " 天）。")
        }
        let half = values.count / 2
        let early = median(values.prefix(half).map(\.value))
        let late = median(values.suffix(values.count - half).map(\.value))
        guard let early, let late, early > 0 else {
            missing.append(title)
            return Item(title: title, detail: range + "记录不可用，暂不判断方向。")
        }
        let percent = (late - early) / early * 100
        let direction: String
        if percent >= 3 {
            direction = "呈上升方向"
        } else if percent <= -3 {
            direction = "呈下降方向"
        } else {
            direction = "基本平稳"
        }
        let signed = (percent > 0 ? "+" : "") + fmt(percent, 1) + "%"
        return Item(title: title,
                    detail: earlyLabel + "约 " + fmt(early) + " " + unit + "，最近约 "
                        + fmt(late) + " " + unit + "（" + signed + "），" + direction
                        + "；只提示变化，不判断好坏。")
    }

    private static func median(_ values: [Double]) -> Double? {
        let sorted = values.filter(\.isFinite).sorted()
        guard !sorted.isEmpty else { return nil }
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[mid] }
        return (sorted[mid - 1] + sorted[mid]) / 2
    }

    private static func fmt(_ value: Double, _ digits: Int = 0) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}
