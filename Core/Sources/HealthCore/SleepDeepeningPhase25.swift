import Foundation

/// Build 196 线A：睡眠深化二十五期——时长近70天对照、效率近70天对照。
/// 主睡眠口径与三至二十四期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟；午睡分开，不进主睡眠）。
/// 本期是滚动对照：近 70 个完整日（按醒来日，整夜归醒来日）与紧挨着的此前
/// 70 个完整日两段对照，今天醒来的不进窗口；与周历（自然周、周一
/// 起始+本周至今）、十五期近30天对照、十六期近7天对照、十七期近14天对照、
/// 十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、
/// 二十二期近49天对照、二十三期近56天对照、二十四期近63天对照口径不同，不按自然周切分，边界随日期滚动。
/// 140 天窗口之前、今天、未来的夜单列计数排除。每段 70 天（约十周），
/// 窗口长于近28天、近30天、近35天、近42天、近49天、近56天与近63天，比 63 天窗夜数通常更多、稍稳一些，记录比
/// 30 天窗更多但更不贴近最近；中位数仍可能被连续七八周左右，只看个大概；
/// 两段差只描述记录到的作息，不判断哪段睡得更好，睡得久不等于
/// 睡得好，差多少不证明身体变化，也不是苹果评分；
/// 任一段无主睡眠则明说不能对照，不填零；没记录不等于没睡，
/// 没有记录不等于没睡好。
public enum SleepDeepeningPhase25 {

    public struct Segment: Equatable, Sendable {
        public let label: String
        public let nights: Int
        /// 该段主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?
        /// 该段主睡眠时长范围（分钟）；无记录为 nil，不填零。
        public let minMinutes: Double?
        public let maxMinutes: Double?
        /// 该段效率中位数 0...1（睡着 ÷ 首末样本跨度）；无记录为 nil。
        public let medianEfficiency: Double?

        public var durationLineText: String {
            guard nights > 0, let medianMinutes,
                  let minMinutes, let maxMinutes else {
                return "\(label)：没有记录到主睡眠。"
            }
            return "\(label)：\(nights) 夜，时长中位约 "
                + "\(SleepDeepeningPhase5.durationText(medianMinutes))，范围 "
                + "\(SleepDeepeningPhase5.durationText(minMinutes))至"
                + "\(SleepDeepeningPhase5.durationText(maxMinutes))。"
        }

        public var efficiencyLineText: String {
            guard nights > 0, let medianEfficiency else {
                return "\(label)：没有记录到主睡眠。"
            }
            let eff = String(format: "%.1f", medianEfficiency * 100)
            return "\(label)：\(nights) 夜，效率中位约 \(eff)%。"
        }
    }

    public struct Rolling: Equatable, Sendable {
        /// 近70天、此前70天，固定序共 2 项。
        public let segments: [Segment]
        public let totalNights: Int
        /// 140 天窗口之前主睡眠夜数，不进对照。
        public let outsideWindowNights: Int
        /// 今天醒来的夜数（今天还没过完，不进对照）。
        public let todayExcluded: Int
        public let futureExcluded: Int

        public var durationSummaryLine: String {
            summary(kindName: "时长") { recent, prior in
                guard let recentMedian = recent.medianMinutes,
                      let priorMedian = prior.medianMinutes else { return nil }
                let diff = recentMedian - priorMedian
                if diff == 0 {
                    return "近70天时长中位与此前70天相同，"
                        + "只描述这些记录，不判断哪段睡得更好，"
                        + "睡得久不等于睡得好。"
                }
                let direction = diff > 0 ? "高" : "低"
                return "近70天时长中位比此前70天\(direction)约 "
                    + "\(SleepDeepeningPhase5.durationText(abs(diff)))，"
                    + "只描述这些记录，不判断哪段睡得更好，"
                    + "睡得久不等于睡得好。"
            }
        }

        public var efficiencySummaryLine: String {
            summary(kindName: "效率") { recent, prior in
                guard let recentMedian = recent.medianEfficiency,
                      let priorMedian = prior.medianEfficiency else { return nil }
                let diff = (recentMedian - priorMedian) * 100
                let rendered = String(format: "%.1f", abs(diff))
                if rendered == "0.0" {
                    return "近70天效率中位与此前70天相同，效率是主睡眠时段内"
                        + "睡着占比、不是卧床效率，只描述这些记录，"
                        + "不判断哪段睡得更好。"
                }
                let direction = diff > 0 ? "高" : "低"
                return "近70天效率中位比此前70天\(direction) \(rendered) 个百分点，"
                    + "效率是主睡眠时段内睡着占比、不是卧床效率，"
                    + "只描述这些记录，不判断哪段睡得更好。"
            }
        }

        private func summary(kindName: String,
                             diffLine: (Segment, Segment) -> String?) -> String {
            var line: String
            if totalNights == 0 {
                line = "近 140 个完整日暂无主睡眠记录，\(kindName)近70天对照"
                    + "暂不能判断；没有记录不等于没睡好。"
            } else {
                line = "近 140 个完整日共 \(totalNights) 夜主睡眠，按醒来日分"
                    + "近70天与此前70天两段滚动对照，今天不进窗口；"
                    + "这和按自然周分的周历、十五期的近30天对照、十六期的近7天对照、十七期的近14天对照、十八期的近21天对照、十九期的近28天对照、二十期的近35天对照、二十一期的近42天对照、二十二期的近49天对照、二十三期的近56天对照、二十四期的近63天对照口径不同；"
                    + "每段 70 天（约十周），比 63 天窗稍稳、比 30 天窗记录更多但更不贴近最近，中位数仍可能被连续七八周左右。"
                let recent = segments[0]
                let prior = segments[1]
                if recent.nights == 0 || prior.nights == 0 {
                    let empty = recent.nights == 0 ? recent.label : prior.label
                    line += "\(empty)暂无主睡眠记录，两段不能对照，"
                        + "不代表那段作息正常或异常。"
                } else if let diff = diffLine(recent, prior) {
                    line += diff
                    if recent.nights != prior.nights {
                        line += "两段夜数不同，夜数少的一段中位数易被单夜左右。"
                    }
                }
                line += "没有记录不等于没睡好，没记录不等于没睡；差多少不证明身体变化；这里只由主睡眠时长与时段内睡着占比构成，不是苹果评分。"
            }
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在 140 天窗口之前，未计入对照。"
            }
            if todayExcluded > 0 {
                line += "\(todayExcluded) 夜是今天醒来的，今天还没过完，未计入对照。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    public struct Report: Equatable, Sendable {
        public let rolling: Rolling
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
        var todayExcluded = 0
        var futureExcluded = 0
        for session in sessions where session.asleepSeconds >= 180 * 60 {
            let wakeDay = calendar.startOfDay(for: session.end)
            if wakeDay > today {
                futureExcluded += 1
                continue
            }
            if wakeDay == today {
                todayExcluded += 1
                continue
            }
            if session.asleepSeconds > (mainByWakeDay[wakeDay]?.asleepSeconds ?? 0) {
                mainByWakeDay[wakeDay] = session
            }
        }
        // 近70天为昨日往前 70 个完整日，此前70天紧挨着再往前 70 天，
        // 均按醒来日；复用同源 800 天查询，Core 内切 140 天，无需扩载。
        let recentStart = calendar.date(byAdding: .day, value: -70, to: today) ?? today
        let priorStart = calendar.date(byAdding: .day, value: -140, to: today) ?? today
        let all = mainByWakeDay.sorted { $0.key < $1.key }
        let recent = all.filter { $0.key >= recentStart }
        let prior = all.filter { $0.key >= priorStart && $0.key < recentStart }
        let outsideWindowNights = all.count - recent.count - prior.count

        func makeSegment(label: String,
                         nights: [(key: Date,
                                   value: (start: Date, end: Date,
                                           asleepSeconds: TimeInterval))]) -> Segment {
            let minutes = nights.map { $0.value.asleepSeconds / 60 }
            return Segment(
                label: label,
                nights: nights.count,
                medianMinutes: SleepActivityInsights.median(minutes),
                minMinutes: minutes.min(),
                maxMinutes: minutes.max(),
                medianEfficiency: SleepActivityInsights.median(nights.map { night in
                    let span = night.value.end.timeIntervalSince(night.value.start)
                    return span > 0 ? min(1, night.value.asleepSeconds / span) : 0
                }))
        }
        return Report(rolling: Rolling(
            segments: [makeSegment(label: "近70天", nights: recent),
                       makeSegment(label: "此前70天", nights: prior)],
            totalNights: recent.count + prior.count,
            outsideWindowNights: outsideWindowNights,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded))
    }
}
