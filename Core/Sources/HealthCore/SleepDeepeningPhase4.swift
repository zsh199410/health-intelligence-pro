import Foundation

/// Build 91 线A：睡眠深化四期——醒来时刻规律、午睡规律。
/// 主睡眠口径与三期一致（非清醒分期间隔 <2 小时归一夜、按醒来日归组、
/// 同日取最长、总睡眠 ≥180 分钟、只算近 28 个完整日）。
/// 午睡 = 同窗内非主睡眠会话，睡着 15–179 分钟且 9:00–20:00 开始；
/// 只数记录：没记到午睡不等于没午睡，不打分、不作医学判定。
public enum SleepDeepeningPhase4 {

    public struct Report: Equatable, Sendable {
        public let nights: Int
        /// 典型醒来时刻（分钟，0..<1440）；<7 夜为 nil。
        public let typicalWake: Double?
        public let wakeIQR: Double?
        public let withinThirtyShare: Double?
        /// 周末醒来（周六、周日）相对工作日醒来的差（分钟，正 = 更晚）；
        /// 两边各 <2 夜为 nil。
        public let weekendWakeShiftMinutes: Double?
        public let weekendWakeNights: Int
        public let weekdayWakeNights: Int
        /// 近 28 个完整日午睡次数 / 有午睡天数。
        public let napCount: Int
        public let napDays: Int
        /// 午睡时长中位数（分钟）；无午睡为 nil。
        public let napMedianMinutes: Double?
        /// 典型午睡开始时刻；<3 次为 nil。
        public let typicalNapStart: Double?
        /// 近 14 个完整日 / 再前 14 个完整日午睡次数。
        public let recentNapCount: Int
        public let priorNapCount: Int

        public var wakeLine: String {
            guard let typical = typicalWake, let iqr = wakeIQR,
                  let share = withinThirtyShare else {
                return "近 28 个完整日记录主睡眠 \(nights) 夜，满 7 夜才看醒来规律；夜数少不等于作息不好。"
            }
            let level = iqr <= 30 ? "较规律" : iqr <= 60 ? "有波动" : "较分散"
            var line = "近 28 个完整日 \(nights) 夜，典型醒来约 \(SleepActivityInsights.clockText(typical))，醒来时刻四分位距约 \(Int(iqr.rounded())) 分钟（\(level)），\(Int((share * 100).rounded()))% 的夜落在典型时刻前后半小时内。"
            if let shift = weekendWakeShiftMinutes {
                if shift >= 30 {
                    line += "周末醒来（\(weekendWakeNights) 夜）比工作日醒来（\(weekdayWakeNights) 夜）平均晚约 \(Int(shift.rounded())) 分钟。"
                } else if shift <= -30 {
                    line += "周末醒来（\(weekendWakeNights) 夜）比工作日醒来（\(weekdayWakeNights) 夜）平均早约 \(Int((-shift).rounded())) 分钟。"
                } else {
                    line += "周末与工作日醒来时刻接近。"
                }
            }
            return line
        }

        public var napLine: String {
            guard napCount > 0, let median = napMedianMinutes else {
                return "近 28 个完整日没有记录到午睡；没记到不等于没午睡，手表没戴或没同步也会没有记录。"
            }
            var line = "近 28 个完整日记录午睡 \(napCount) 次、\(napDays) 天有午睡，单次时长中位约 \(Int(median.rounded())) 分钟"
            if let start = typicalNapStart {
                line += "，典型开始约 \(SleepActivityInsights.clockText(start))"
            }
            line += "；近两周 \(recentNapCount) 次、再前两周 \(priorNapCount) 次。只描述记录到的午睡，不评价该不该午睡。"
            return line
        }
    }

    public static func evaluate(_ samples: [SleepInterval], endingAt now: Date,
                                calendar: Calendar = .current) -> Report {
        let today = calendar.startOfDay(for: now)
        func empty() -> Report {
            Report(nights: 0, typicalWake: nil, wakeIQR: nil,
                   withinThirtyShare: nil, weekendWakeShiftMinutes: nil,
                   weekendWakeNights: 0, weekdayWakeNights: 0,
                   napCount: 0, napDays: 0, napMedianMinutes: nil,
                   typicalNapStart: nil, recentNapCount: 0, priorNapCount: 0)
        }
        guard let windowStart = calendar.date(byAdding: .day, value: -28, to: today) else {
            return empty()
        }
        // 会话：非清醒分期间隔 <2 小时归一段。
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

        // 主睡眠：窗内醒来、同日取最长且 ≥180 分钟。
        var mainByWakeDay: [Date: (start: Date, end: Date, asleepSeconds: TimeInterval)] = [:]
        for session in sessions
        where session.end >= windowStart && session.end < today
            && session.asleepSeconds >= 180 * 60 {
            let wakeDay = calendar.startOfDay(for: session.end)
            if session.asleepSeconds > (mainByWakeDay[wakeDay]?.asleepSeconds ?? 0) {
                mainByWakeDay[wakeDay] = session
            }
        }
        let mainStarts = Set(mainByWakeDay.values.map { $0.start })

        func clockMinutes(_ date: Date) -> Double {
            let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
            return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
                + Double(parts.second ?? 0) / 60
        }

        var wakes: [Double] = []
        var weekendWakes: [Double] = []
        var weekdayWakes: [Double] = []
        for (wakeDay, night) in mainByWakeDay {
            let wake = clockMinutes(night.end)
            wakes.append(wake)
            let weekday = calendar.component(.weekday, from: wakeDay) // 1=周日 7=周六
            if weekday == 1 || weekday == 7 {
                weekendWakes.append(wake)
            } else {
                weekdayWakes.append(wake)
            }
        }
        var typical: Double?, iqr: Double?, share: Double?
        if wakes.count >= 7 {
            let unwrapped = SleepActivityInsights.unwrappedClockMinutes(wakes).sorted()
            let median = SleepActivityInsights.median(unwrapped) ?? 0
            typical = SleepActivityInsights.wrapClock(median)
            iqr = SleepActivityInsights.percentile(unwrapped, 0.75)
                - SleepActivityInsights.percentile(unwrapped, 0.25)
            share = Double(unwrapped.filter { abs($0 - median) <= 30 }.count)
                / Double(unwrapped.count)
        }
        var weekendShift: Double?
        if weekendWakes.count >= 2, weekdayWakes.count >= 2 {
            let combined = SleepActivityInsights.unwrappedClockMinutes(
                weekendWakes + weekdayWakes)
            let weekend = Array(combined.prefix(weekendWakes.count))
            let weekday = Array(combined.suffix(weekdayWakes.count))
            if let weekendMedian = SleepActivityInsights.median(weekend),
               let weekdayMedian = SleepActivityInsights.median(weekday) {
                weekendShift = weekendMedian - weekdayMedian
            }
        }

        // 午睡：非主睡眠、睡着 15–179 分钟、9:00–20:00 开始、窗内结束。
        var napDurations: [Double] = []
        var napStarts: [Double] = []
        var napDaySet: Set<Date> = []
        var recentNaps = 0, priorNaps = 0
        for session in sessions
        where !mainStarts.contains(session.start)
            && session.end >= windowStart && session.end < today
            && session.asleepSeconds >= 15 * 60
            && session.asleepSeconds < 180 * 60 {
            let startClock = clockMinutes(session.start)
            guard startClock >= 540, startClock < 1200 else { continue }
            napDurations.append(session.asleepSeconds / 60)
            napStarts.append(startClock)
            let day = calendar.startOfDay(for: session.start)
            napDaySet.insert(day)
            let daysAgo = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            if (1...14).contains(daysAgo) {
                recentNaps += 1
            } else if (15...28).contains(daysAgo) {
                priorNaps += 1
            }
        }
        var typicalNapStart: Double?
        if napStarts.count >= 3 {
            let unwrapped = SleepActivityInsights.unwrappedClockMinutes(napStarts)
            if let median = SleepActivityInsights.median(unwrapped) {
                typicalNapStart = SleepActivityInsights.wrapClock(median)
            }
        }
        return Report(
            nights: mainByWakeDay.count,
            typicalWake: typical, wakeIQR: iqr, withinThirtyShare: share,
            weekendWakeShiftMinutes: weekendShift,
            weekendWakeNights: weekendWakes.count,
            weekdayWakeNights: weekdayWakes.count,
            napCount: napDurations.count, napDays: napDaySet.count,
            napMedianMinutes: SleepActivityInsights.median(napDurations),
            typicalNapStart: typicalNapStart,
            recentNapCount: recentNaps, priorNapCount: priorNaps)
    }
}
