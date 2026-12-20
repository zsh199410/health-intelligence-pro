import Foundation

/// Build 131 线A：睡眠深化十二期——时长工作日周末、效率工作日周末。
/// 主睡眠口径与三至十一期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟、只算完整日，今天醒来的不进）。
/// 窗口为近 90 个完整日（按醒来日），与十一期时段分布同窗：本期按
/// 醒来日是工作日（周一至周五）还是周末（周六、周日）分两组，
/// 只按星期几分，节假日和调休不识别，假期落在周一至周五仍算工作日；
/// 周五夜睡到周六醒来算周末组。两组差只描述记录到的作息，
/// 不判断哪组睡得更好，没有记录不等于没睡好，缺组不代表那几天作息正常。
public enum SleepDeepeningPhase12 {

    public struct Group: Equatable, Sendable {
        public let label: String
        public let nights: Int
        /// 占窗口内主睡眠夜数比例 0...1；窗口内无夜为 nil，不报 0%。
        public let share: Double?
        /// 该组主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?
        /// 该组效率中位数 0...1（睡着 ÷ 首末样本跨度）；无记录为 nil。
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

    public struct WeekdayWeekendCalendar: Equatable, Sendable {
        /// 工作日醒来、周末醒来，固定序共 2 项。
        public let groups: [Group]
        public let totalNights: Int
        /// 窗口外（更早）主睡眠夜数，不进分组。
        public let outsideWindowNights: Int
        public let futureExcluded: Int

        public var durationSummaryLine: String {
            summary(kindName: "时长") { groups in
                guard let weekday = groups[0].medianMinutes,
                      let weekend = groups[1].medianMinutes else { return nil }
                let diff = SleepDeepeningPhase5.durationText(abs(weekend - weekday))
                return "两组时长中位相差约 \(diff)，只描述这两组记录，"
                    + "不判断哪组睡得更好。"
            }
        }

        public var efficiencySummaryLine: String {
            summary(kindName: "效率") { groups in
                guard let weekday = groups[0].medianEfficiency,
                      let weekend = groups[1].medianEfficiency else { return nil }
                let diff = String(format: "%.1f", abs(weekend - weekday) * 100)
                return "两组效率中位相差 \(diff) 个百分点，效率是主睡眠时段内"
                    + "睡着占比、不是卧床效率，只描述这两组记录，"
                    + "不判断哪组睡得更好。"
            }
        }

        private func summary(kindName: String,
                             diffLine: ([Group]) -> String?) -> String {
            var line: String
            if totalNights == 0 {
                line = "近 90 个完整日暂无主睡眠记录，\(kindName)工作日周末"
                    + "暂不能判断；没有记录不等于没睡好。"
            } else {
                line = "近 90 个完整日共 \(totalNights) 夜主睡眠，按醒来日分"
                    + "工作日、周末两组，只按星期几分、节假日和调休不识别。"
                if let diff = diffLine(groups) {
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
        public let calendar: WeekdayWeekendCalendar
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

        // weekday 组件 1 为周日、7 为周六，显式判定不依赖 locale 周末定义。
        func isWeekend(_ day: Date) -> Bool {
            let weekday = calendar.component(.weekday, from: day)
            return weekday == 1 || weekday == 7
        }
        let labels = ["工作日醒来", "周末醒来"]
        let groups: [Group] = labels.enumerated().map { offset, label in
            let inGroup = nights.filter { isWeekend($0.key) == (offset == 1) }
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
        return Report(calendar: WeekdayWeekendCalendar(
            groups: groups,
            totalNights: nights.count,
            outsideWindowNights: outsideWindowNights,
            futureExcluded: futureExcluded))
    }
}
