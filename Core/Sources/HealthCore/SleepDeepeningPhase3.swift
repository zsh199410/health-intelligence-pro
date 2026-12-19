import Foundation

/// Build 86 线A：睡眠深化三期——入睡时刻规律、睡眠效率趋势。
/// 主睡眠口径与作息规律趋势一致（非清醒分期间隔 <2 小时归一夜、
/// 按醒来日归组、同日取最长、总睡眠 ≥180 分钟、只算近 28 个完整日）。
/// 全部纯函数，只算已有记录：缺失夜不补、不打分、不作医学判定。
public enum SleepDeepeningPhase3 {

    public struct Report: Equatable, Sendable {
        /// 近 28 个完整日内可用主睡眠夜数。
        public let nights: Int
        /// 典型入睡时刻（分钟，0..<1440）；<7 夜为 nil，不硬算。
        public let typicalOnset: Double?
        /// 入睡时刻四分位距（分钟）。
        public let onsetIQR: Double?
        /// 入睡落在典型时刻 ±30 分钟内的夜数占比 0...1。
        public let withinThirtyShare: Double?
        /// 周末前夜（周五、周六晚）典型入睡相对平日晚的差（分钟，
        /// 正 = 更晚）；两边各 <2 夜为 nil。
        public let weekendEveShiftMinutes: Double?
        public let weekendEveNights: Int
        public let weekdayEveNights: Int
        /// 近 14 个完整日 / 再前 14 个完整日效率中位数 0...1；
        /// 效率 = 主睡眠时段内实际睡着占比（睡着 ÷ 首末样本跨度，
        /// 不是卧床效率，无卧床记录不冒充）。各 <5 夜为 nil。
        public let recentEfficiency: Double?
        public let priorEfficiency: Double?
        /// 近 14 日时段内清醒分钟中位数。
        public let recentAwakeMedianMinutes: Double?

        public var regularityLine: String {
            guard let typical = typicalOnset, let iqr = onsetIQR,
                  let share = withinThirtyShare else {
                return "近 28 个完整日记录主睡眠 \(nights) 夜，满 7 夜才看入睡规律；夜数少不等于作息不好。"
            }
            let level = iqr <= 30 ? "较规律" : iqr <= 60 ? "有波动" : "较分散"
            var line = "近 28 个完整日 \(nights) 夜，典型入睡约 \(SleepActivityInsights.clockText(typical))，入睡时刻四分位距约 \(Int(iqr.rounded())) 分钟（\(level)），\(Int((share * 100).rounded()))% 的夜落在典型时刻前后半小时内。"
            if let shift = weekendEveShiftMinutes {
                if shift >= 30 {
                    line += "周末前夜（\(weekendEveNights) 夜）比平日晚（\(weekdayEveNights) 夜）平均晚睡约 \(Int(shift.rounded())) 分钟。"
                } else if shift <= -30 {
                    line += "周末前夜（\(weekendEveNights) 夜）比平日晚（\(weekdayEveNights) 夜）平均早睡约 \(Int((-shift).rounded())) 分钟。"
                } else {
                    line += "周末前夜与平日晚入睡时刻接近。"
                }
            }
            return line
        }

        public var efficiencyLine: String {
            guard let recent = recentEfficiency, let prior = priorEfficiency else {
                return "近 28 个完整日记录主睡眠 \(nights) 夜，近两周与再前两周各满 5 夜才比较睡眠效率；记录不足不硬算。"
            }
            let diffPoints = (recent - prior) * 100
            var line = "近两周睡眠效率中位 \(Int((recent * 100).rounded()))%，再前两周 \(Int((prior * 100).rounded()))%"
            if diffPoints >= 2 {
                line += "，时段内睡着占比高约 \(String(format: "%.1f", diffPoints)) 个百分点。"
            } else if diffPoints <= -2 {
                line += "，时段内睡着占比低约 \(String(format: "%.1f", -diffPoints)) 个百分点。"
            } else {
                line += "，两段接近。"
            }
            if let awake = recentAwakeMedianMinutes {
                line += "近两周主睡眠时段内清醒中位约 \(Int(awake.rounded())) 分钟。"
            }
            return line
        }
    }


    public static func evaluate(_ samples: [SleepInterval], endingAt now: Date,
                                calendar: Calendar = .current) -> Report {
        let today = calendar.startOfDay(for: now)
        func empty() -> Report {
            Report(nights: 0, typicalOnset: nil, onsetIQR: nil,
                   withinThirtyShare: nil, weekendEveShiftMinutes: nil,
                   weekendEveNights: 0, weekdayEveNights: 0,
                   recentEfficiency: nil, priorEfficiency: nil,
                   recentAwakeMedianMinutes: nil)
        }
        guard let windowStart = calendar.date(byAdding: .day, value: -28, to: today) else {
            return empty()
        }
        // 主睡眠会话：非清醒分期间隔 <2 小时归一夜；跨度含时段内清醒。
        var mainByWakeDay: [Date: (start: Date, end: Date, asleepSeconds: TimeInterval)] = [:]
        var run: (start: Date, end: Date, asleepSeconds: TimeInterval)?
        func storeRun() {
            guard let run, run.end >= windowStart, run.end < today,
                  run.asleepSeconds >= 180 * 60 else { return }
            let wakeDay = calendar.startOfDay(for: run.end)
            if run.asleepSeconds > (mainByWakeDay[wakeDay]?.asleepSeconds ?? 0) {
                mainByWakeDay[wakeDay] = run
            }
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

        func clockMinutes(_ date: Date) -> Double {
            let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
            return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
                + Double(parts.second ?? 0) / 60
        }

        var onsets: [Double] = []
        var weekendEveOnsets: [Double] = []
        var weekdayEveOnsets: [Double] = []
        var recentEfficiencies: [Double] = []
        var priorEfficiencies: [Double] = []
        var recentAwake: [Double] = []
        for (wakeDay, night) in mainByWakeDay {
            let onset = clockMinutes(night.start)
            onsets.append(onset)
            // 入睡所属的晚上：凌晨入睡归前一晚，周五/周六晚算周末前夜。
            let evening = onset < 720
                ? calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: night.start))
                : calendar.startOfDay(for: night.start)
            if let evening {
                let weekday = calendar.component(.weekday, from: evening) // 1=周日 7=周六
                if weekday == 6 || weekday == 7 {
                    weekendEveOnsets.append(onset)
                } else {
                    weekdayEveOnsets.append(onset)
                }
            }
            let span = night.end.timeIntervalSince(night.start)
            guard span > 0 else { continue }
            let efficiency = min(1, night.asleepSeconds / span)
            let daysAgo = calendar.dateComponents([.day], from: wakeDay, to: today).day ?? 0
            if (1...14).contains(daysAgo) {
                recentEfficiencies.append(efficiency)
                recentAwake.append(max(0, span - night.asleepSeconds) / 60)
            } else if (15...28).contains(daysAgo) {
                priorEfficiencies.append(efficiency)
            }
        }

        var typical: Double?, iqr: Double?, share: Double?
        if onsets.count >= 7 {
            let unwrapped = SleepActivityInsights.unwrappedClockMinutes(onsets).sorted()
            let median = SleepActivityInsights.median(unwrapped) ?? 0
            typical = SleepActivityInsights.wrapClock(median)
            iqr = SleepActivityInsights.percentile(unwrapped, 0.75) - SleepActivityInsights.percentile(unwrapped, 0.25)
            share = Double(unwrapped.filter { abs($0 - median) <= 30 }.count)
                / Double(unwrapped.count)
        }
        var weekendShift: Double?
        if weekendEveOnsets.count >= 2, weekdayEveOnsets.count >= 2 {
            // 两组一起展开到同一条直线再比中位，避免跨午夜错位。
            let combined = SleepActivityInsights.unwrappedClockMinutes(
                weekendEveOnsets + weekdayEveOnsets)
            let weekend = Array(combined.prefix(weekendEveOnsets.count))
            let weekday = Array(combined.suffix(weekdayEveOnsets.count))
            if let weekendMedian = SleepActivityInsights.median(weekend),
               let weekdayMedian = SleepActivityInsights.median(weekday) {
                weekendShift = weekendMedian - weekdayMedian
            }
        }
        let efficiencyEnough = recentEfficiencies.count >= 5 && priorEfficiencies.count >= 5
        return Report(
            nights: mainByWakeDay.count,
            typicalOnset: typical, onsetIQR: iqr, withinThirtyShare: share,
            weekendEveShiftMinutes: weekendShift,
            weekendEveNights: weekendEveOnsets.count,
            weekdayEveNights: weekdayEveOnsets.count,
            recentEfficiency: efficiencyEnough
                ? SleepActivityInsights.median(recentEfficiencies) : nil,
            priorEfficiency: efficiencyEnough
                ? SleepActivityInsights.median(priorEfficiencies) : nil,
            recentAwakeMedianMinutes: efficiencyEnough
                ? SleepActivityInsights.median(recentAwake) : nil)
    }

}
