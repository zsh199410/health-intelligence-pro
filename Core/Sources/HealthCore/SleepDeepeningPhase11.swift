import Foundation

/// Build 126 线A：睡眠深化十一期——入睡时段、醒来时段。
/// 主睡眠口径与三至十期一致（非清醒分期间隔 <2 小时归一夜、按醒来日
/// 归组、同日取最长、总睡眠 ≥180 分钟、只算完整日，今天醒来的不进）。
/// 窗口为近 90 个完整日（按醒来日），与三、四期近 28 天时刻规律错开：
/// 本期看入睡/醒来时刻落在哪个时段的分布，不算散布、不打分。
/// 入睡时刻以主睡眠首个非清醒样本估计、醒来时刻以末个样本估计，
/// 分段作息或记录缺失会影响结果；没有记录不等于没睡好，
/// 某个时段没出现不代表那个时段作息正常或异常。
public enum SleepDeepeningPhase11 {

    public struct Band: Equatable, Sendable {
        public let label: String
        public let nights: Int
        /// 占窗口内主睡眠夜数比例 0...1；窗口内无夜为 nil，不报 0%。
        public let share: Double?
        /// 该时段主睡眠时长中位数（分钟）；无记录为 nil，不填零。
        public let medianMinutes: Double?

        public var lineText: String {
            guard nights > 0, let share, let medianMinutes else {
                return "\(label)：没有记录到主睡眠。"
            }
            let pct = String(format: "%.1f", share * 100)
            return "\(label)：\(nights) 夜（占 \(pct)%），时长中位约 "
                + "\(SleepDeepeningPhase5.durationText(medianMinutes))。"
        }
    }

    public struct DaypartCalendar: Equatable, Sendable {
        /// 固定时段顺序，共 4 项。
        public let bands: [Band]
        public let totalNights: Int
        /// 窗口外（更早）主睡眠夜数，不进时段分布。
        public let outsideWindowNights: Int
        public let futureExcluded: Int
        let kindName: String
        let footer: String

        public var summaryLine: String {
            var line: String
            if totalNights == 0 {
                line = "近 90 个完整日暂无主睡眠记录，\(kindName)时段暂不能判断；"
                    + "没有记录不等于没睡好。"
            } else {
                let missing = bands.filter { $0.nights == 0 }.map(\.label)
                line = "近 90 个完整日共 \(totalNights) 夜主睡眠。"
                if !missing.isEmpty {
                    line += "\(missing.joined(separator: "、"))暂无记录，"
                        + "不代表那个时段作息正常或异常。"
                }
                line += footer
            }
            if outsideWindowNights > 0 {
                line += "\(outsideWindowNights) 夜在 90 天窗口外，未计入时段。"
            }
            if futureExcluded > 0 {
                line += "\(futureExcluded) 夜记录时间在未来，未计入。"
            }
            return line
        }
    }

    public struct Report: Equatable, Sendable {
        public let onsetCalendar: DaypartCalendar
        public let wakeCalendar: DaypartCalendar
    }

    // 入睡四段：21–23 点、23–1 点、1–5 点、5–21 点（白天至傍晚）。
    static func onsetBandIndex(hour: Int) -> Int {
        switch hour {
        case 21, 22: return 0
        case 23, 0: return 1
        case 1...4: return 2
        default: return 3
        }
    }

    // 醒来四段：5–7 点、7–9 点、9–18 点、18 点至次日 5 点。
    static func wakeBandIndex(hour: Int) -> Int {
        switch hour {
        case 5, 6: return 0
        case 7, 8: return 1
        case 9...17: return 2
        default: return 3
        }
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

        func calendarFor(labels: [String], kindName: String, footer: String,
                         index: (Int) -> Int,
                         moment: ((start: Date, end: Date, asleepSeconds: TimeInterval)) -> Date)
            -> DaypartCalendar {
            let bands: [Band] = labels.enumerated().map { offset, label in
                let inBand = nights.filter {
                    index(calendar.component(.hour, from: moment($0.value))) == offset
                }
                return Band(
                    label: label,
                    nights: inBand.count,
                    share: nights.isEmpty ? nil
                        : Double(inBand.count) / Double(nights.count),
                    medianMinutes: SleepActivityInsights.median(
                        inBand.map { $0.value.asleepSeconds / 60 }))
            }
            return DaypartCalendar(
                bands: bands,
                totalNights: nights.count,
                outsideWindowNights: outsideWindowNights,
                futureExcluded: futureExcluded,
                kindName: kindName,
                footer: footer)
        }

        return Report(
            onsetCalendar: calendarFor(
                labels: ["21–23 点入睡", "23–1 点入睡", "1–5 点入睡",
                         "5–21 点入睡（白天至傍晚）"],
                kindName: "入睡",
                footer: "入睡时刻以主睡眠首个样本估计，时段分布只描述记录到的作息，"
                    + "不判断早睡晚睡好坏，没有记录不等于没睡好。",
                index: onsetBandIndex,
                moment: { $0.start }),
            wakeCalendar: calendarFor(
                labels: ["5–7 点醒来", "7–9 点醒来", "9–18 点醒来",
                         "18 点至次日 5 点醒来"],
                kindName: "醒来",
                footer: "醒来时刻以主睡眠末个样本估计，时段分布只描述记录到的作息，"
                    + "不判断早起晚起好坏，没有记录不等于没睡好。",
                index: wakeBandIndex,
                moment: { $0.end }))
    }
}
