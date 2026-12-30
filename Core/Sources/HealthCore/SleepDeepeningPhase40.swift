import Foundation

/// Build 271 线A：睡眠深化四十期——时长近175天对照、深睡占比近175天对照。
/// 主睡眠口径与三至四十期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟；午睡分开，不进主睡眠）。
/// 本期是滚动对照：近 175 个完整日（按醒来日，整夜归醒来日）与紧挨着的此前
/// 175 个完整日两段对照，今天醒来的不进窗口；与周历（自然周、周一
/// 起始+本周至今）、十五期近30天对照、十六期近7天对照、十七期近14天对照、
/// 十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、
/// 二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、
/// 二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照、三十九期近168天对照口径不同，不按自然周切分，边界随日期滚动。
/// 350 天窗口之前、今天、未来的夜单列计数排除。每段 175 天（约二十五周），
/// 窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天、近161天与近168天，比 168 天窗夜数通常更多、稍稳一些，记录比
/// 30 天窗更多但更不贴近最近；中位数仍可能被连续二十二二十三周左右，只看个大概；
/// 两段差只描述记录到的作息，不判断哪段睡得更好，睡得久不等于
/// 睡得好，深睡占比高低也不判断哪段睡得更好，差多少不证明身体变化，也不是苹果评分；
/// 深睡占比为每夜深睡时长占睡着时长的比例、取段内中位数，只统计有
/// 深睡/核心/快速眼动分期的夜；没有分期记录不等于没有深睡，不填零；
/// 任一段无主睡眠则明说不能对照，不填零；没记录不等于没睡，
/// 没有记录不等于没睡好。
public enum SleepDeepeningPhase40 {

    public struct Segment: Equatable, Sendable {
        public let label: String
        public let nights: Int
        /// 该段主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?
        /// 该段主睡眠时长范围（分钟）；无记录为 nil，不填零。
        public let minMinutes: Double?
        public let maxMinutes: Double?
        /// 该段有分期记录的主睡眠夜数（深睡占比的统计夜数）。
        public let deepNights: Int
        /// 该段深睡占比中位数 0...1（深睡 ÷ 睡着）；无分期记录为 nil。
        public let medianDeepShare: Double?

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

        public var deepLineText: String {
            guard nights > 0 else {
                return "\(label)：没有记录到主睡眠。"
            }
            guard deepNights > 0, let medianDeepShare else {
                return "\(label)：\(nights) 夜，暂无深睡分期记录，"
                    + "没有分期记录不等于没有深睡。"
            }
            let share = String(format: "%.1f", medianDeepShare * 100)
            return "\(label)：\(deepNights) 夜有分期记录，"
                + "深睡占比中位约 \(share)%。"
        }
    }

    public struct Rolling: Equatable, Sendable {
        /// 近175天、此前175天，固定序共 2 项。
        public let segments: [Segment]
        public let totalNights: Int
        /// 350 天窗口之前主睡眠夜数，不进对照。
        public let outsideWindowNights: Int
        /// 今天醒来的夜数（今天还没过完，不进对照）。
        public let todayExcluded: Int
        public let futureExcluded: Int

        public var durationSummaryLine: String {
            summary(kindName: "时长", emptyLabel: { segment in
                segment.nights == 0 ? segment.label : nil
            }) { recent, prior in
                guard let recentMedian = recent.medianMinutes,
                      let priorMedian = prior.medianMinutes else { return nil }
                let diff = recentMedian - priorMedian
                if diff == 0 {
                    return "近175天时长中位与此前175天相同，"
                        + "只描述这些记录，不判断哪段睡得更好，"
                        + "睡得久不等于睡得好。"
                }
                let direction = diff > 0 ? "高" : "低"
                return "近175天时长中位比此前175天\(direction)约 "
                    + "\(SleepDeepeningPhase5.durationText(abs(diff)))，"
                    + "只描述这些记录，不判断哪段睡得更好，"
                    + "睡得久不等于睡得好。"
            }
        }

        public var deepSummaryLine: String {
            summary(kindName: "深睡占比", emptyLabel: { segment in
                segment.deepNights == 0 ? segment.label : nil
            }) { recent, prior in
                guard let recentMedian = recent.medianDeepShare,
                      let priorMedian = prior.medianDeepShare else { return nil }
                let diff = (recentMedian - priorMedian) * 100
                let rendered = String(format: "%.1f", abs(diff))
                if rendered == "0.0" {
                    return "近175天深睡占比中位与此前175天相同，深睡占比是深睡占"
                        + "睡着时长的比例、只统计有分期记录的夜，只描述这些记录，"
                        + "不判断哪段睡得更好。"
                }
                let direction = diff > 0 ? "高" : "低"
                return "近175天深睡占比中位比此前175天\(direction) \(rendered) 个百分点，"
                    + "深睡占比是深睡占睡着时长的比例、只统计有分期记录的夜，"
                    + "只描述这些记录，不判断哪段睡得更好。"
            }
        }

        private func summary(kindName: String,
                             emptyLabel: (Segment) -> String?,
                             diffLine: (Segment, Segment) -> String?) -> String {
            var line: String
            if totalNights == 0 {
                line = "近 350 个完整日暂无主睡眠记录，\(kindName)近175天对照"
                    + "暂不能判断；没有记录不等于没睡好。"
            } else {
                line = "近 350 个完整日共 \(totalNights) 夜主睡眠，按醒来日分"
                    + "近175天与此前175天两段滚动对照，今天不进窗口；"
                    + "这和按自然周分的周历、十五期的近30天对照、十六期的近7天对照、十七期的近14天对照、十八期的近21天对照、十九期的近28天对照、二十期的近35天对照、二十一期的近42天对照、二十二期的近49天对照、二十三期的近56天对照、二十四期的近63天对照、二十五期的近70天对照、二十六期的近77天对照、二十七期的近84天对照、二十八期的近91天对照、二十九期的近98天对照、三十期的近105天对照、三十一期的近112天对照、三十二期的近119天对照、三十三期的近126天对照、三十四期的近133天对照、三十五期的近140天对照、三十六期的近147天对照、三十七期的近154天对照、三十八期的近161天对照、三十九期的近168天对照口径不同；"
                    + "每段 175 天（约二十五周），比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近，中位数仍可能被连续二十二二十三周左右。"
                let recent = segments[0]
                let prior = segments[1]
                if let empty = emptyLabel(recent) ?? emptyLabel(prior) {
                    if kindName == "深睡占比" {
                        line += "\(empty)暂无深睡分期记录，两段不能对照，"
                            + "没有分期记录不等于没有深睡，"
                            + "不代表那段作息正常或异常。"
                    } else {
                        line += "\(empty)暂无主睡眠记录，两段不能对照，"
                            + "不代表那段作息正常或异常。"
                    }
                } else if let diff = diffLine(recent, prior) {
                    line += diff
                    let recentCount = kindName == "深睡占比"
                        ? recent.deepNights : recent.nights
                    let priorCount = kindName == "深睡占比"
                        ? prior.deepNights : prior.nights
                    if recentCount != priorCount {
                        line += "两段夜数不同，夜数少的一段中位数易被单夜左右。"
                    }
                }
                line += "没有记录不等于没睡好，没记录不等于没睡；差多少不证明身体变化；这里只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。"
            }
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在 350 天窗口之前，未计入对照。"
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
        typealias Night = (start: Date, end: Date, asleepSeconds: TimeInterval,
                           deepSeconds: TimeInterval, stagedSeconds: TimeInterval)
        var sessions: [Night] = []
        var run: Night?
        func storeRun() {
            if let run { sessions.append(run) }
        }
        for segment in SleepCalculator.segments(samples) where segment.stage != .awake {
            let length = segment.end.timeIntervalSince(segment.start)
            let deep = segment.stage == .deep ? length : 0
            let staged = segment.stage == .deep || segment.stage == .core
                || segment.stage == .rem ? length : 0
            if let previous = run, segment.start.timeIntervalSince(previous.end) < 2 * 3600 {
                run = (previous.start, segment.end, previous.asleepSeconds + length,
                       previous.deepSeconds + deep, previous.stagedSeconds + staged)
            } else {
                storeRun()
                run = (segment.start, segment.end, length, deep, staged)
            }
        }
        storeRun()

        var mainByWakeDay: [Date: Night] = [:]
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
        // 近175天为昨日往前 175 个完整日，此前175天紧挨着再往前 175 天，
        // 均按醒来日；复用同源 800 天查询，Core 内切 350 天，无需扩载。
        let recentStart = calendar.date(byAdding: .day, value: -175, to: today) ?? today
        let priorStart = calendar.date(byAdding: .day, value: -350, to: today) ?? today
        let all = mainByWakeDay.sorted { $0.key < $1.key }
        let recent = all.filter { $0.key >= recentStart }
        let prior = all.filter { $0.key >= priorStart && $0.key < recentStart }
        let outsideWindowNights = all.count - recent.count - prior.count

        func makeSegment(label: String,
                         nights: [(key: Date, value: Night)]) -> Segment {
            let minutes = nights.map { $0.value.asleepSeconds / 60 }
            let staged = nights.filter { $0.value.stagedSeconds > 0 }
            return Segment(
                label: label,
                nights: nights.count,
                medianMinutes: SleepActivityInsights.median(minutes),
                minMinutes: minutes.min(),
                maxMinutes: minutes.max(),
                deepNights: staged.count,
                medianDeepShare: SleepActivityInsights.median(staged.map { night in
                    night.value.asleepSeconds > 0
                        ? min(1, night.value.deepSeconds / night.value.asleepSeconds)
                        : 0
                }))
        }
        return Report(rolling: Rolling(
            segments: [makeSegment(label: "近175天", nights: recent),
                       makeSegment(label: "此前175天", nights: prior)],
            totalNights: recent.count + prior.count,
            outsideWindowNights: outsideWindowNights,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded))
    }
}
