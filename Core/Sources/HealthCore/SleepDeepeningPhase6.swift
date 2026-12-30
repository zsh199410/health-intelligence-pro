import Foundation

/// Build 101 线A：睡眠深化六期——时长年龄分布、效率季节趋势。
/// 主睡眠口径与三、四、五期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟、只算完整日，今天醒来的不进）。
/// 数据来自月历同源约 186 天查询：90 天及以上前一档实际只覆盖约 186 天内，
/// 更早记录不在分布内；没有记录不等于没睡好。只和自己比，不打分、
/// 不作医学判定，年龄只说明记录新不新。
public enum SleepDeepeningPhase6 {

    // MARK: - 时长年龄分布

    public struct AgeBandDuration: Equatable, Sendable {
        /// 如「近 7 天」「90 天及以上前」。
        public let label: String
        public let nights: Int
        /// 占全部主睡眠夜数百分比 0...100；总数为 0 时为 0。
        public let sharePercent: Double
        /// 主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?

        public var lineText: String {
            guard let median = medianMinutes else {
                return "\(label)：没有记录到主睡眠。"
            }
            return "\(label)：\(nights) 夜（占 \(Int(sharePercent.rounded()))%），时长中位约 \(SleepDeepeningPhase5.durationText(median))。"
        }
    }

    public struct DurationAgeDistribution: Equatable, Sendable {
        /// 四档：近 7 天 / 7–29 天前 / 30–89 天前 / 90 天及以上前。
        public let bands: [AgeBandDuration]
        public let totalNights: Int
        /// 最近一夜距今天数（醒来日口径，至少 1）；无记录为 nil。
        public let latestAgeDays: Int?
        public let futureExcluded: Int

        public var summaryLine: String {
            guard totalNights > 0, bands.count == 4 else {
                return "近约 186 天没有记录到完整日主睡眠，先不判断；没有记录不等于没睡好。"
            }
            var parts: [String] = []
            if let latest = latestAgeDays {
                parts.append("最近一夜是 \(latest) 天前醒来的")
            }
            let recent = bands[0], oldest = bands[3]
            if recent.nights >= 3, oldest.nights >= 3,
               let recentMedian = recent.medianMinutes,
               let oldestMedian = oldest.medianMinutes {
                let diff = recentMedian - oldestMedian
                if diff >= 15 {
                    parts.append("近 7 天时长中位比 90 天及以上前长约 \(Int(diff.rounded())) 分钟")
                } else if diff <= -15 {
                    parts.append("近 7 天时长中位比 90 天及以上前短约 \(Int((-diff).rounded())) 分钟")
                } else {
                    parts.append("近 7 天时长中位与 90 天及以上前基本接近（相差不到 15 分钟）")
                }
            } else {
                parts.append("近 7 天与 90 天及以上前各满 3 夜才比较时长（近 7 天 \(recent.nights) 夜、90 天及以上前 \(oldest.nights) 夜）")
            }
            var line = parts.joined(separator: "；") + "。"
            line += "年龄只说明记录新不新、档间差不证明身体变化；今天醒来的未算完整日、不进分布，更早于约 186 天的记录不在分布内。"
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    // MARK: - 效率季节趋势

    public struct SeasonEfficiency: Equatable, Sendable {
        /// 如「2026年冬（12–2月）」；冬季按 12 月所在年命名。
        public let label: String
        public let isCurrentSeason: Bool
        public let nights: Int
        /// 效率中位数 0...1（睡着 ÷ 首末样本跨度）；无记录为 nil。
        public let medianEfficiency: Double?

        public var lineText: String {
            guard let median = medianEfficiency else {
                return "\(label)\(isCurrentSeason ? "（本季至今）" : "")：没有记录到主睡眠。"
            }
            return "\(label)\(isCurrentSeason ? "（本季至今）" : "")：\(nights) 夜，效率中位约 \(Int((median * 100).rounded()))%。"
        }
    }

    public struct SeasonalEfficiencyTrend: Equatable, Sendable {
        /// 五个季节实例，最早为去年同季，末为本季（未过完）。
        public let seasons: [SeasonEfficiency]
        public let futureExcluded: Int

        public var summaryLine: String {
            guard seasons.count == 5 else { return "季节数据不足，先不判断。" }
            var parts: [String] = []
            parts.append(comparison(current: seasons[4], other: seasons[3],
                                    otherName: "上一季"))
            parts.append(comparison(current: seasons[4], other: seasons[0],
                                    otherName: "去年同季"))
            var line = parts.joined(separator: "；") + "。"
            line += "效率是主睡眠时段内睡着占比、不是卧床效率；本季还没过完、夜数与整季不能直接比，季节差不代表睡得好坏。"
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }

        private func comparison(current: SeasonEfficiency, other: SeasonEfficiency,
                                otherName: String) -> String {
            guard current.nights >= 7, other.nights >= 7,
                  let currentMedian = current.medianEfficiency,
                  let otherMedian = other.medianEfficiency else {
                return "本季与\(otherName)各满 7 夜才比较效率（本季 \(current.nights) 夜、\(otherName) \(other.nights) 夜）"
            }
            let diffPoints = (currentMedian - otherMedian) * 100
            if diffPoints >= 2 {
                return "本季效率中位比\(otherName)高约 \(String(format: "%.1f", diffPoints)) 个百分点"
            }
            if diffPoints <= -2 {
                return "本季效率中位比\(otherName)低约 \(String(format: "%.1f", -diffPoints)) 个百分点"
            }
            return "本季效率中位与\(otherName)基本接近（相差不到 2 个百分点）"
        }
    }

    public struct Report: Equatable, Sendable {
        public let durationAge: DurationAgeDistribution
        public let seasonalEfficiency: SeasonalEfficiencyTrend
    }

    public static func evaluate(_ samples: [SleepInterval], endingAt now: Date,
                                calendar: Calendar = .current) -> Report {
        let today = calendar.startOfDay(for: now)
        // 会话：非清醒分期间隔 <2 小时归一段（与三、四、五期一致）。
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

        // 主睡眠：完整日醒来、同日取最长且 ≥180 分钟；未来醒来单列排除。
        var mainByWakeDay: [Date: (start: Date, end: Date, asleepSeconds: TimeInterval)] = [:]
        var futureExcluded = 0
        for session in sessions where session.asleepSeconds >= 180 * 60 {
            let wakeDay = calendar.startOfDay(for: session.end)
            if wakeDay > today {
                futureExcluded += 1
                continue
            }
            guard wakeDay < today else { continue } // 今天醒来未算完整日
            if session.asleepSeconds > (mainByWakeDay[wakeDay]?.asleepSeconds ?? 0) {
                mainByWakeDay[wakeDay] = session
            }
        }
        let nights = mainByWakeDay.sorted { $0.key < $1.key }

        // 时长年龄分布：按醒来日距今天数四档。
        let bandRanges: [(label: String, range: ClosedRange<Int>)] = [
            ("近 7 天", 0...6),
            ("7–29 天前", 7...29),
            ("30–89 天前", 30...89),
            ("90 天及以上前", 90...Int.max),
        ]
        let aged = nights.map { night -> (ageDays: Int, minutes: Double) in
            let age = calendar.dateComponents([.day], from: night.key, to: today).day ?? 0
            return (age, night.value.asleepSeconds / 60)
        }
        let bands = bandRanges.map { band -> AgeBandDuration in
            let durations = aged.filter { band.range.contains($0.ageDays) }
                .map(\.minutes)
            return AgeBandDuration(
                label: band.label,
                nights: durations.count,
                sharePercent: nights.isEmpty ? 0
                    : Double(durations.count) / Double(nights.count) * 100,
                medianMinutes: SleepActivityInsights.median(durations))
        }
        let durationAge = DurationAgeDistribution(
            bands: bands,
            totalNights: nights.count,
            latestAgeDays: aged.map(\.ageDays).min(),
            futureExcluded: futureExcluded)

        // 效率季节趋势：春 3–5 / 夏 6–8 / 秋 9–11 / 冬 12–2 月（与五期同口径）。
        func seasonStart(of date: Date) -> Date {
            let parts = calendar.dateComponents([.year, .month], from: date)
            let year = parts.year ?? 0, month = parts.month ?? 1
            let startMonth: Int, startYear: Int
            switch month {
            case 3...5: startMonth = 3; startYear = year
            case 6...8: startMonth = 6; startYear = year
            case 9...11: startMonth = 9; startYear = year
            case 12: startMonth = 12; startYear = year
            default: startMonth = 12; startYear = year - 1 // 1–2 月属上年冬
            }
            return calendar.date(from: DateComponents(
                year: startYear, month: startMonth, day: 1)) ?? today
        }
        func seasonLabel(start: Date) -> String {
            let parts = calendar.dateComponents([.year, .month], from: start)
            let name: String, months: String
            switch parts.month ?? 1 {
            case 3: name = "春"; months = "3–5月"
            case 6: name = "夏"; months = "6–8月"
            case 9: name = "秋"; months = "9–11月"
            default: name = "冬"; months = "12–2月"
            }
            return "\(parts.year ?? 0)年\(name)（\(months)）"
        }
        let currentSeasonStart = seasonStart(of: today)
        var seasons: [SeasonEfficiency] = []
        for offset in stride(from: -12, through: 0, by: 3) {
            guard let start = calendar.date(byAdding: .month, value: offset,
                                            to: currentSeasonStart),
                  let end = calendar.date(byAdding: .month, value: 3, to: start)
            else { continue }
            let efficiencies = nights
                .filter { $0.key >= start && $0.key < end }
                .map { night -> Double in
                    let span = night.value.end.timeIntervalSince(night.value.start)
                    return span > 0 ? min(1, night.value.asleepSeconds / span) : 0
                }
            seasons.append(SeasonEfficiency(
                label: seasonLabel(start: start),
                isCurrentSeason: offset == 0,
                nights: efficiencies.count,
                medianEfficiency: SleepActivityInsights.median(efficiencies)))
        }

        return Report(
            durationAge: durationAge,
            seasonalEfficiency: SeasonalEfficiencyTrend(
                seasons: seasons, futureExcluded: futureExcluded))
    }
}
