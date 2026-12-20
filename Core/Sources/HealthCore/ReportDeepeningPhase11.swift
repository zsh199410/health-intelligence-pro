import Foundation

/// Build 129 线A：报告十一期纯逻辑。
/// 完整度时段（近 90 个完整日四类日指标记录落在
/// 晨/午/晚/夜哪个时段）与归档时段（同窗口逐时段
/// 可归档构成核对）。时段口径同全景/压力/心脏/心电
/// 十一期：晨 6–12 时、午 12–18 时、晚 18–24 时、
/// 夜 0–6 时，今天不进窗口。
///
/// 重要口径（日汇总锚点）：当前报告输入是每日汇总点，
/// 睡眠为归日日期、步数/静息心率/HRV 为趋势统计的
/// startDate，时间戳锚定在当日零点，并不代表实际
/// 测量时刻。这类零点锚点一律单列为「日汇总点
/// （无时段信息）」并排除在时段分布之外，绝不算作
/// 夜间记录；只有带真实时刻的记录点才进时段统计。
/// 因此当前页面多半会如实显示暂无带时刻记录点、
/// 暂不能判断时段分布，这不等于没有记录、更不等于
/// 夜间测的。把脉次数带真实测量时刻，零点按夜间计，
/// 只展示、不作归档门槛。完整度只说明记录覆盖，
/// 不是健康分数；某时段没记录不等于身体异常，
/// 缺失不等于正常；归档时段只核对分布、不判可归档，
/// 不生成新文件、不上传。
public enum ReportDeepeningPhase11 {

    /// 统计窗口：近 90 个完整日（算到昨日）。
    public static let windowDays = 90

    public enum Daypart: String, CaseIterable, Equatable, Hashable {
        case morning
        case afternoon
        case evening
        case night

        public var label: String {
            switch self {
            case .morning: return "晨（6–12时）"
            case .afternoon: return "午（12–18时）"
            case .evening: return "晚（18–24时）"
            case .night: return "夜（0–6时）"
            }
        }

        /// 按本地小时归时段；零点整的日汇总锚点不在此判定，
        /// 由调用方先行单列排除（把脉真实时刻除外）。
        static func of(hour: Int) -> Daypart {
            switch hour {
            case 6..<12: return .morning
            case 12..<18: return .afternoon
            case 18..<24: return .evening
            default: return .night
            }
        }
    }

    // MARK: - 完整度时段

    public struct CompletenessDaypart: Equatable, Sendable {
        public let daypart: Daypart
        /// 该时段四类有记录天数之和（类·天，同类同日同时段多点算一天）。
        public let categoryDays: Int
        /// 应有类·天（四类 × 窗口完整日数）。
        public let possibleCategoryDays: Int
        /// 该时段完整度百分比；全无带时刻记录点时为 nil
        /// （暂不能判断，不报 0%）。
        public let completenessPercent: Int?
        /// 该时段至少一类有记录的天数。
        public let recordedDays: Int
        public let line: String
    }

    public struct CompletenessDaypartCalendar: Equatable, Sendable {
        /// 固定顺序：晨、午、晚、夜。
        public let dayparts: [CompletenessDaypart]
        /// 窗口内带真实时刻的记录点数（已进时段统计）。
        public let timestampedPoints: Int
        /// 窗口内零点锚定的日汇总点数（无时段信息，已排除）。
        public let dayAnchoredPoints: Int
        /// 窗口外的记录点数（早于窗口、今天与未来，已排除）。
        public let outsideWindowPoints: Int
        public let summaryLine: String
        public let note: String
    }

    public static let completenessDaypartNote =
        "完整度时段是睡眠、步数、静息心率、HRV 四类日指标"
        + "带真实时刻的记录落在晨/午/晚/夜的类·天占比，"
        + "只说明记录覆盖，不是健康分数；只算近 \(windowDays) 个完整日，"
        + "今天不进窗口。日汇总点时间戳锚定在当日零点、无时段信息，"
        + "已排除在时段分布外，不算夜间记录。时段差只提示记录习惯"
        + "与佩戴时段，不证明身体变化；没记录不等于没发生，"
        + "覆盖低不等于不正常。"

    public static func completenessDaypartCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> CompletenessDaypartCalendar {
        let scan = scanPoints(inputs, now: now, calendar: calendar)
        let possible = 4 * windowDays
        let totalCategoryDays = Daypart.allCases.reduce(0) {
            $0 + scan.categoryDayTotal($1)
        }
        let dayparts = Daypart.allCases.map { part -> CompletenessDaypart in
            let days = scan.categoryDayTotal(part)
            let recorded = scan.recordedDays[part]?.count ?? 0
            let percentValue = totalCategoryDays > 0
                ? percent(days, possible) : nil
            let line: String
            if totalCategoryDays == 0 {
                line = "\(part.label)：暂无带时刻的记录点，"
                    + "暂不能判断该时段完整度"
                    + "（日汇总点无时段信息，不算夜间记录）。"
            } else if days == 0 {
                line = "\(part.label)：近 \(windowDays) 个完整日里"
                    + "没有带时刻的记录，完整度 0%"
                    + "（缺失不等于正常）。"
            } else {
                line = "\(part.label)：完整度 \(percentValue ?? 0)%"
                    + "（记录 \(days)/\(possible) 类·天，"
                    + "\(recorded) 天至少一类有记录）。"
            }
            return CompletenessDaypart(
                daypart: part, categoryDays: days,
                possibleCategoryDays: possible,
                completenessPercent: percentValue,
                recordedDays: recorded, line: line)
        }
        let summary: String
        if totalCategoryDays == 0 {
            summary = "完整度时段：近 \(windowDays) 个完整日里"
                + "暂无带时刻的记录点，暂不能判断时段分布；"
                + "这不等于没有记录，更不等于夜间测的。"
                + anchoredNote(scan.dayAnchoredPoints)
                + "完整度只说明记录齐不齐，不是健康分数。"
        } else {
            let ranked = dayparts.sorted {
                $0.categoryDays > $1.categoryDays
            }
            var text = "完整度时段：近 \(windowDays) 个完整日里"
                + "记录最集中在\(ranked.first?.daypart.label ?? "")"
                + "（\(ranked.first?.completenessPercent ?? 0)%）"
            if let last = ranked.last, last.categoryDays == 0 {
                text += "，\(last.daypart.label)暂无带时刻的记录"
                    + "（缺失不等于正常）"
            }
            summary = text + "。"
                + anchoredNote(scan.dayAnchoredPoints)
                + "时段差只提示记录习惯与佩戴时段，"
                + "不代表身体状态；完整度只说明记录齐不齐，"
                + "不是健康分数。"
        }
        return CompletenessDaypartCalendar(
            dayparts: dayparts,
            timestampedPoints: scan.timestampedPoints,
            dayAnchoredPoints: scan.dayAnchoredPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            summaryLine: summary,
            note: completenessDaypartNote)
    }

    // MARK: - 归档时段

    public struct ArchiveDaypart: Equatable, Sendable {
        public let daypart: Daypart
        public let sleepDays: Int
        public let stepsDays: Int
        public let restingDays: Int
        public let hrvDays: Int
        /// 该时段至少一类有记录的天数。
        public let recordedDays: Int
        /// 把脉次数（真实测量时刻，零点按夜间计；
        /// 只展示，不作归档门槛）。
        public let pulseCount: Int
        public let line: String
    }

    public struct ArchiveDaypartCalendar: Equatable, Sendable {
        /// 固定顺序：晨、午、晚、夜。
        public let dayparts: [ArchiveDaypart]
        public let timestampedPoints: Int
        public let dayAnchoredPoints: Int
        public let outsideWindowPoints: Int
        /// 窗口外的把脉次数（早于窗口、今天与未来，已排除）。
        public let pulseOutsideWindow: Int
        public let summaryLine: String
        public let note: String
    }

    public static let archiveDaypartNote =
        "归档时段只核对近 \(windowDays) 个完整日本机已有记录"
        + "落在各时段的构成，不判可归档、不生成新文件、不上传；"
        + "今天不进窗口。日汇总点时间戳锚定在当日零点、无时段信息，"
        + "已排除在时段分布外，不算夜间记录。没记录不等于没发生，"
        + "暂无不等于正常。把脉次数带真实测量时刻、只展示、"
        + "不作归档门槛。"

    public static func archiveDaypartCalendar(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current
    ) -> ArchiveDaypartCalendar {
        let scan = scanPoints(inputs, now: now, calendar: calendar)
        let totalCategoryDays = Daypart.allCases.reduce(0) {
            $0 + scan.categoryDayTotal($1)
        }
        let totalPulse = Daypart.allCases.reduce(0) {
            $0 + (scan.pulseCounts[$1] ?? 0)
        }
        let dayparts = Daypart.allCases.map { part -> ArchiveDaypart in
            let counts = scan.categoryDays[part] ?? [0, 0, 0, 0]
            let recorded = scan.recordedDays[part]?.count ?? 0
            let pulse = scan.pulseCounts[part] ?? 0
            let line: String
            if totalCategoryDays == 0 && pulse == 0 {
                line = "\(part.label)：暂无带时刻的记录点，"
                    + "暂不能判断该时段归档构成"
                    + "（日汇总点无时段信息，不算夜间记录）。"
            } else if scan.categoryDayTotal(part) == 0 && pulse == 0 {
                line = "\(part.label)：该时段暂无带时刻记录，"
                    + "把脉 0 次（缺失不等于正常）。"
            } else {
                line = "\(part.label)：睡眠 \(counts[0]) 天、"
                    + "步数 \(counts[1]) 天、静息心率 \(counts[2]) 天、"
                    + "HRV \(counts[3]) 天、把脉 \(pulse) 次"
                    + "（\(recorded) 天至少一类有记录；"
                    + "时段只核对分布，不判可归档）。"
            }
            return ArchiveDaypart(
                daypart: part,
                sleepDays: counts[0], stepsDays: counts[1],
                restingDays: counts[2], hrvDays: counts[3],
                recordedDays: recorded, pulseCount: pulse,
                line: line)
        }
        let summary: String
        if totalCategoryDays == 0 && totalPulse == 0 {
            summary = "归档时段：近 \(windowDays) 个完整日里"
                + "暂无带时刻的记录点，暂不能判断各时段归档构成；"
                + "这不等于没有记录，更不等于夜间测的。"
                + anchoredNote(scan.dayAnchoredPoints)
                + "暂无不等于正常。"
        } else if totalCategoryDays == 0 {
            summary = "归档时段：四类日指标暂无带时刻记录点，"
                + "暂不能判断各时段构成；把脉 \(totalPulse) 次"
                + "按真实测量时刻逐时段列出，只展示、不作归档门槛。"
                + anchoredNote(scan.dayAnchoredPoints)
        } else {
            let ranked = dayparts.sorted {
                $0.recordedDays > $1.recordedDays
            }
            summary = "归档时段：记录最集中在"
                + "\(ranked.first?.daypart.label ?? "")"
                + "（\(ranked.first?.recordedDays ?? 0) 天至少一类有记录），"
                + "把脉共 \(totalPulse) 次；时段只核对分布，"
                + "不判可归档。这只说明记录覆盖，不代表健康好坏。"
                + anchoredNote(scan.dayAnchoredPoints)
        }
        return ArchiveDaypartCalendar(
            dayparts: dayparts,
            timestampedPoints: scan.timestampedPoints,
            dayAnchoredPoints: scan.dayAnchoredPoints,
            outsideWindowPoints: scan.outsideWindowPoints,
            pulseOutsideWindow: scan.pulseOutsideWindow,
            summaryLine: summary,
            note: archiveDaypartNote)
    }

    // MARK: - 内部计算

    private struct Scan {
        let timestampedPoints: Int
        let dayAnchoredPoints: Int
        let outsideWindowPoints: Int
        /// 逐时段四类有记录天数（睡眠/步数/静息心率/HRV）。
        let categoryDays: [Daypart: [Int]]
        /// 逐时段至少一类有记录的日期集合。
        let recordedDays: [Daypart: Set<Date>]
        let pulseCounts: [Daypart: Int]
        let pulseOutsideWindow: Int

        func categoryDayTotal(_ part: Daypart) -> Int {
            (categoryDays[part] ?? []).reduce(0, +)
        }
    }

    /// 扫一遍四类记录点与把脉：窗口为近 90 个完整日
    /// [今日-90 天, 今日)，今天与未来、窗口外单列；
    /// 四类零点整锚点单列为日汇总点，不进时段；
    /// 非有限或非正值剔除不计数（同报告一至十期口径）。
    /// 把脉为真实测量时刻，零点按夜间计。
    private static func scanPoints(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date, calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day,
                                        value: -windowDays,
                                        to: today) ?? today
        let categories = [inputs.sleepHours, inputs.steps,
                          inputs.restingHeartRate, inputs.hrvSDNN]
        var timestamped = 0
        var anchored = 0
        var outside = 0
        var categoryDays: [Daypart: [Int]] = [:]
        var recordedDays: [Daypart: Set<Date>] = [:]
        for (index, values) in categories.enumerated() {
            var seen: Set<String> = []
            for value in values
            where value.value.isFinite && value.value > 0 {
                let day = calendar.startOfDay(for: value.date)
                guard day >= windowStart && day < today else {
                    outside += 1
                    continue
                }
                if value.date == day {
                    anchored += 1
                    continue
                }
                timestamped += 1
                let part = Daypart.of(
                    hour: calendar.component(.hour, from: value.date))
                recordedDays[part, default: []].insert(day)
                let key = "\(part.rawValue)|\(day.timeIntervalSince1970)"
                if seen.insert(key).inserted {
                    var counts = categoryDays[part] ?? [0, 0, 0, 0]
                    counts[index] += 1
                    categoryDays[part] = counts
                }
            }
        }
        var pulseCounts: [Daypart: Int] = [:]
        var pulseOutside = 0
        for session in inputs.pulseSessions {
            let day = calendar.startOfDay(for: session.date)
            guard day >= windowStart && day < today else {
                pulseOutside += 1
                continue
            }
            let part = Daypart.of(
                hour: calendar.component(.hour, from: session.date))
            pulseCounts[part, default: 0] += 1
        }
        return Scan(timestampedPoints: timestamped,
                    dayAnchoredPoints: anchored,
                    outsideWindowPoints: outside,
                    categoryDays: categoryDays,
                    recordedDays: recordedDays,
                    pulseCounts: pulseCounts,
                    pulseOutsideWindow: pulseOutside)
    }

    private static func anchoredNote(_ count: Int) -> String {
        count > 0
            ? "另有 \(count) 个日汇总点时间戳锚定在当日零点、"
                + "无时段信息，已排除在时段分布外。"
            : ""
    }

    private static func percent(_ numerator: Int,
                                _ denominator: Int) -> Int? {
        denominator > 0
            ? Int((Double(numerator) / Double(denominator) * 100).rounded())
            : nil
    }
}
