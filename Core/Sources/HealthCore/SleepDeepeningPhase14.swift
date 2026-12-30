import Foundation

/// Build 141 线A：睡眠深化十四期——时长月份、效率月份。
/// 主睡眠口径与三至十三期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟、只算完整日，今天醒来的不进）。
/// 窗口为近 800 个完整日（按醒来日，复用同源 800 天查询）：本期按醒来日
/// 落在一月至十二月哪一月分十二组，固定序，不同年份的同月合并，
/// 如 2025 年 12 月 31 日与 2026 年 12 月 17 日醒来都算十二月组；
/// 12 月 31 日夜睡到 1 月 1 日醒来算一月组。各月天数不同、在读取窗内
/// 出现的次数也不同，夜数和占比不直接比多少。各组中位差只描述记录到的
/// 作息，不判断哪个月睡得更好；记录少的月份中位数易被单夜左右；
/// 没有记录不等于没睡好，缺组不代表那个月作息正常。
public enum SleepDeepeningPhase14 {

    public struct Group: Equatable, Sendable {
        public let label: String
        public let nights: Int
        /// 有主睡眠记录的醒来日天数（同日只取一夜，与 nights 相同，
        /// 单列以便和次数口径对照）。
        public let recordedDays: Int
        /// 占窗口内主睡眠夜数比例 0...1；窗口内无夜为 nil，不报 0%。
        public let share: Double?
        /// 该月主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?
        /// 该月效率中位数 0...1（睡着 ÷ 首末样本跨度）；无记录为 nil。
        public let medianEfficiency: Double?

        public var durationLineText: String {
            guard nights > 0, let share, let medianMinutes else {
                return "\(label)：没有记录到主睡眠。"
            }
            let pct = String(format: "%.1f", share * 100)
            return "\(label)：\(nights) 夜（\(recordedDays) 天有记录，"
                + "占 \(pct)%），时长中位约 "
                + "\(SleepDeepeningPhase5.durationText(medianMinutes))。"
        }

        public var efficiencyLineText: String {
            guard nights > 0, let share, let medianEfficiency else {
                return "\(label)：没有记录到主睡眠。"
            }
            let pct = String(format: "%.1f", share * 100)
            let eff = String(format: "%.1f", medianEfficiency * 100)
            return "\(label)：\(nights) 夜（\(recordedDays) 天有记录，"
                + "占 \(pct)%），效率中位约 \(eff)%。"
        }
    }

    public struct MonthCalendar: Equatable, Sendable {
        /// 一月醒来至十二月醒来，固定序共 12 项。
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
                    .map(\.0).joined(separator: "、")
                let lowNames = values.filter { $0.1 == lowest }
                    .map(\.0).joined(separator: "、")
                let diff = SleepDeepeningPhase5.durationText(highest - lowest)
                return "时长中位最高的是\(highNames)、最低的是\(lowNames)，"
                    + "相差约 \(diff)，只描述这些记录，"
                    + "不判断哪个月睡得更好；记录少的月份中位数易被单夜左右。"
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
                    .map(\.0).joined(separator: "、")
                let lowNames = values.filter { $0.1 == lowest }
                    .map(\.0).joined(separator: "、")
                let diff = String(format: "%.1f", (highest - lowest) * 100)
                return "效率中位最高的是\(highNames)、最低的是\(lowNames)，"
                    + "相差 \(diff) 个百分点，效率是主睡眠时段内"
                    + "睡着占比、不是卧床效率，只描述这些记录，"
                    + "不判断哪个月睡得更好；记录少的月份中位数易被单夜左右。"
            }
        }

        private func summary(kindName: String,
                             diffLine: ([Group]) -> String?) -> String {
            var line: String
            if totalNights == 0 {
                line = "近 800 个完整日暂无主睡眠记录，\(kindName)月份"
                    + "暂不能判断；没有记录不等于没睡好。"
            } else {
                line = "近 800 个完整日共 \(totalNights) 夜主睡眠，按醒来日分"
                    + "一月至十二月十二组，不同年份的同月合并；"
                    + "各月天数和在读取窗内出现的次数不同，"
                    + "夜数和占比不直接比多少。"
                if let diff = diffLine(groups.filter { $0.nights > 0 }) {
                    line += diff
                }
                let missing = groups.filter { $0.nights == 0 }.map(\.label)
                if !missing.isEmpty {
                    line += "\(missing.joined(separator: "、"))暂无记录，"
                        + "不代表那个月作息正常或异常。"
                }
                line += "没有记录不等于没睡好。"
            }
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在 800 天窗口外，未计入分组。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    public struct Report: Equatable, Sendable {
        public let calendar: MonthCalendar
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
        // 近 800 个完整日：昨日往前共 800 天（按醒来日），与同源查询同窗。
        let windowStart = calendar.date(byAdding: .day, value: -800, to: today) ?? today
        let all = mainByWakeDay.sorted { $0.key < $1.key }
        let nights = all.filter { $0.key >= windowStart }
        let outsideWindowNights = all.count - nights.count

        let labels = ["一月", "二月", "三月", "四月", "五月", "六月",
                      "七月", "八月", "九月", "十月", "十一月", "十二月"]
        let groups: [Group] = labels.enumerated().map { offset, label in
            // month 组件 1 为一月、12 为十二月，与年份和 locale 无关；
            // 不同年份的同月自然合并到同一组。
            let inGroup = nights.filter {
                calendar.component(.month, from: $0.key) - 1 == offset
            }
            return Group(
                label: label,
                nights: inGroup.count,
                recordedDays: inGroup.count,
                share: nights.isEmpty ? nil
                    : Double(inGroup.count) / Double(nights.count),
                medianMinutes: SleepActivityInsights.median(
                    inGroup.map { $0.value.asleepSeconds / 60 }),
                medianEfficiency: SleepActivityInsights.median(inGroup.map { night in
                    let span = night.value.end.timeIntervalSince(night.value.start)
                    return span > 0 ? min(1, night.value.asleepSeconds / span) : 0
                }))
        }
        return Report(calendar: MonthCalendar(
            groups: groups,
            totalNights: nights.count,
            outsideWindowNights: outsideWindowNights,
            futureExcluded: futureExcluded))
    }
}
