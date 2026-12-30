import Foundation

/// Build 136 线A：睡眠深化十三期——时长星期几、效率星期几。
/// 主睡眠口径与三至十二期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟、只算完整日，今天醒来的不进）。
/// 窗口为近 90 个完整日（按醒来日），与十二期同窗：本期按醒来日是
/// 周一至周日哪一天分七组，固定序，只按星期几分，节假日和调休不识别，
/// 假期仍按所在星期几算；周五夜睡到周六醒来算周六组。各组中位差只描述
/// 记录到的作息，不判断哪天睡得更好；记录少的星期几中位数易被单夜左右；
/// 没有记录不等于没睡好，缺组不代表那几天作息正常。
public enum SleepDeepeningPhase13 {

    public struct Group: Equatable, Sendable {
        public let label: String
        public let nights: Int
        /// 占窗口内主睡眠夜数比例 0...1；窗口内无夜为 nil，不报 0%。
        public let share: Double?
        /// 该星期几主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?
        /// 该星期几效率中位数 0...1（睡着 ÷ 首末样本跨度）；无记录为 nil。
        public let medianEfficiency: Double?

        public var durationLineText: String {
            guard nights > 0, let share, let medianMinutes else {
                return "\(label)：没有记录到主睡眠。"
            }
            let pct = String(format: "%.1f", share * 100)
            return "\(label)：\(nights) 夜（占 \(pct)%），时长中位约 "
                + "\(SleepDeepeningPhase5.durationText(medianMinutes))。"
        }

        public var efficiencyLineText: String {
            guard nights > 0, let share, let medianEfficiency else {
                return "\(label)：没有记录到主睡眠。"
            }
            let pct = String(format: "%.1f", share * 100)
            let eff = String(format: "%.1f", medianEfficiency * 100)
            return "\(label)：\(nights) 夜（占 \(pct)%），效率中位约 \(eff)%。"
        }
    }

    public struct WeekdayCalendar: Equatable, Sendable {
        /// 周一醒来至周日醒来，固定序共 7 项。
        public let groups: [Group]
        public let totalNights: Int
        /// 窗口外（更早）主睡眠夜数，不进分组。
        public let outsideWindowNights: Int
        public let futureExcluded: Int

        public var durationSummaryLine: String {
            summary(kindName: "时长") { present in
                let values = present.compactMap { group in
                    group.medianMinutes.map { (group.label, $0) }
                }
                guard values.count >= 2,
                      let highest = values.map(\.1).max(),
                      let lowest = values.map(\.1).min() else { return nil }
                let highNames = values.filter { $0.1 == highest }
                    .map { $0.0.replacingOccurrences(of: "醒来", with: "") }
                    .joined(separator: "、")
                let lowNames = values.filter { $0.1 == lowest }
                    .map { $0.0.replacingOccurrences(of: "醒来", with: "") }
                    .joined(separator: "、")
                let diff = SleepDeepeningPhase5.durationText(highest - lowest)
                return "时长中位最高的是\(highNames)、最低的是\(lowNames)，"
                    + "相差约 \(diff)，只描述这些记录，"
                    + "不判断哪天睡得更好；记录少的星期几中位数易被单夜左右。"
            }
        }

        public var efficiencySummaryLine: String {
            summary(kindName: "效率") { present in
                let values = present.compactMap { group in
                    group.medianEfficiency.map { (group.label, $0) }
                }
                guard values.count >= 2,
                      let highest = values.map(\.1).max(),
                      let lowest = values.map(\.1).min() else { return nil }
                let highNames = values.filter { $0.1 == highest }
                    .map { $0.0.replacingOccurrences(of: "醒来", with: "") }
                    .joined(separator: "、")
                let lowNames = values.filter { $0.1 == lowest }
                    .map { $0.0.replacingOccurrences(of: "醒来", with: "") }
                    .joined(separator: "、")
                let diff = String(format: "%.1f", (highest - lowest) * 100)
                return "效率中位最高的是\(highNames)、最低的是\(lowNames)，"
                    + "相差 \(diff) 个百分点，效率是主睡眠时段内"
                    + "睡着占比、不是卧床效率，只描述这些记录，"
                    + "不判断哪天睡得更好；记录少的星期几中位数易被单夜左右。"
            }
        }

        private func summary(kindName: String,
                             diffLine: ([Group]) -> String?) -> String {
            var line: String
            if totalNights == 0 {
                line = "近 90 个完整日暂无主睡眠记录，\(kindName)星期几"
                    + "暂不能判断；没有记录不等于没睡好。"
            } else {
                line = "近 90 个完整日共 \(totalNights) 夜主睡眠，按醒来日分"
                    + "周一至周日七组，只按星期几分、节假日和调休不识别。"
                if let diff = diffLine(groups.filter { $0.nights > 0 }) {
                    line += diff
                }
                let missing = groups.filter { $0.nights == 0 }
                    .map { $0.label.replacingOccurrences(of: "醒来", with: "") }
                if !missing.isEmpty {
                    line += "\(missing.joined(separator: "、"))暂无记录，"
                        + "不代表那几天作息正常或异常。"
                }
                line += "没有记录不等于没睡好。"
            }
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在 90 天窗口外，未计入分组。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    public struct Report: Equatable, Sendable {
        public let calendar: WeekdayCalendar
    }

    public static func evaluate(_ samples: [SleepInterval], endingAt now: Date,
                                calendar: Calendar = .current) -> Report {
        let today = calendar.startOfDay(for: now)
        var sessions: [(start: Date, end: Date, asleepSeconds: TimeInterval)] = []
        var run: (start: Date, end: Date, asleepSeconds: TimeInterval)?
        func storeRun() {
            if let run { sessions.append(run) }
        }
        for segment in SleepCalculator.segments(samples) where segment.stage != .awake {
            let length = segment.end.timeIntervalSince(segment.start)
            if let previous = run, segment.start.timeIntervalSince(previous.end) < 2 * 3600 {
                run = (previous.start, segment.end, previous.asleepSeconds + length)
            } else {
                storeRun()
                run = (segment.start, segment.end, length)
            }
        }
        storeRun()

        var mainByWakeDay: [Date: (start: Date, end: Date, asleepSeconds: TimeInterval)] = [:]
        var futureExcluded = 0
        for session in sessions where session.asleepSeconds >= 180 * 60 {
            let wakeDay = calendar.startOfDay(for: session.end)
            if wakeDay > today {
                futureExcluded += 1
                continue
            }
            guard wakeDay < today else { continue }
            if session.asleepSeconds > (mainByWakeDay[wakeDay]?.asleepSeconds ?? 0) {
                mainByWakeDay[wakeDay] = session
            }
        }
        // 近 90 个完整日：昨日往前共 90 天（按醒来日）。
        let windowStart = calendar.date(byAdding: .day, value: -90, to: today) ?? today
        let all = mainByWakeDay.sorted { $0.key < $1.key }
        let nights = all.filter { $0.key >= windowStart }
        let outsideWindowNights = all.count - nights.count

        // weekday 组件 1 为周日、2 为周一……7 为周六；换算为周一起始序 0...6，
        // 显式判定不依赖 locale 第一日定义。
        func mondayFirstIndex(_ day: Date) -> Int {
            (calendar.component(.weekday, from: day) + 5) % 7
        }
        let labels = ["周一醒来", "周二醒来", "周三醒来", "周四醒来",
                      "周五醒来", "周六醒来", "周日醒来"]
        let groups: [Group] = labels.enumerated().map { offset, label in
            let inGroup = nights.filter { mondayFirstIndex($0.key) == offset }
            return Group(
                label: label,
                nights: inGroup.count,
                share: nights.isEmpty ? nil
                    : Double(inGroup.count) / Double(nights.count),
                medianMinutes: SleepActivityInsights.median(
                    inGroup.map { $0.value.asleepSeconds / 60 }),
                medianEfficiency: SleepActivityInsights.median(inGroup.map { night in
                    let span = night.value.end.timeIntervalSince(night.value.start)
                    return span > 0 ? min(1, night.value.asleepSeconds / span) : 0
                }))
        }
        return Report(calendar: WeekdayCalendar(
            groups: groups,
            totalNights: nights.count,
            outsideWindowNights: outsideWindowNights,
            futureExcluded: futureExcluded))
    }
}
