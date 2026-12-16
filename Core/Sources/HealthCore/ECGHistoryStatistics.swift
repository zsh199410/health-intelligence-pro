import Foundation

/// 近 90 天心电记录的本地统计：只数系统分类、算占比与间隔，
/// 不对分类做医学解释，更不生成诊断结论。
public struct ECGHistoryStatistics: Equatable, Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public let classification: String
        public let count: Int
        /// 占窗口内全部记录的比例，0...1。
        public let share: Double
        public var id: String { classification }
        public var countText: String { "\(count) 条" }
        public var shareText: String {
            String(format: "占 %.0f%%", share * 100)
        }
        public var lineText: String { "\(count) 条 · \(shareText)" }
    }

    public let windowDays: Int
    public let totalCount: Int
    /// 按条数降序、分类名升序，保证展示稳定。
    public let rows: [Row]
    public let latest: ECGSummary?
    public let previous: ECGSummary?
    /// 最近一次距今的中文说法，如「3 天前」；无记录为 nil。
    public let latestAgeText: String?
    /// 最近一次与上一次的间隔中文说法；不足两条为 nil。
    public let latestIntervalText: String?

    public var isEmpty: Bool { totalCount == 0 }

    public var summaryLine: String {
        guard let latest else {
            return "最近 \(windowDays) 天没有可读取的心电记录。没有记录不代表心脏正常，只是这段时间没测或没同步。"
        }
        var text = "最近 \(windowDays) 天共 \(totalCount) 条，最新一条是\(latest.classification)"
        if let latestAgeText { text += "（\(latestAgeText)）" }
        text += "。分类是苹果系统对单次测量的标注，这里只做计数，不作诊断。"
        return text
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current,
                                 windowDays: Int = 90) -> ECGHistoryStatistics {
        let days = max(1, windowDays)
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
        let inWindow = records
            .filter { $0.recordedAt >= start && $0.recordedAt <= now }
            .sorted { $0.recordedAt > $1.recordedAt }
        let total = inWindow.count
        var counts: [String: Int] = [:]
        for record in inWindow { counts[record.classification, default: 0] += 1 }
        let rows = counts
            .map { Row(classification: $0.key, count: $0.value,
                       share: total > 0 ? Double($0.value) / Double(total) : 0) }
            .sorted { $0.count != $1.count ? $0.count > $1.count
                                           : $0.classification < $1.classification }
        let latest = inWindow.first
        let previous = inWindow.count > 1 ? inWindow[1] : nil
        return ECGHistoryStatistics(
            windowDays: days,
            totalCount: total,
            rows: rows,
            latest: latest,
            previous: previous,
            latestAgeText: latest.map { ageText(from: $0.recordedAt, to: now) },
            latestIntervalText: (latest != nil && previous != nil)
                ? intervalText(from: previous!.recordedAt, to: latest!.recordedAt)
                : nil)
    }

    static func ageText(from date: Date, to now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 3600 {
            let minutes = Int(seconds / 60)
            return minutes <= 1 ? "刚刚" : "\(minutes) 分钟前"
        }
        if seconds < 86400 {
            return "\(Int(seconds / 3600)) 小时前"
        }
        return "\(Int(seconds / 86400)) 天前"
    }

    static func intervalText(from earlier: Date, to later: Date) -> String {
        let seconds = max(0, later.timeIntervalSince(earlier))
        if seconds < 3600 {
            return "相隔 \(max(1, Int(seconds / 60))) 分钟"
        }
        if seconds < 86400 {
            return "相隔 \(Int(seconds / 3600)) 小时"
        }
        let days = seconds / 86400
        if days < 10 {
            return String(format: "相隔 %.1f 天", days)
        }
        return "相隔 \(Int(days.rounded())) 天"
    }
}

/// 心电平均心率与最近一次把脉脉率的对照文案。
/// 两次测量时间不同，差值只展示、不解释为误差或异常。
public struct ECGPulseComparison: Equatable, Sendable {
    public let ecgRate: Double
    public let pulseRate: Double
    /// 把脉减心电，带符号。
    public let signedDifference: Double
    public let timeGapText: String

    public var differenceText: String {
        let rounded = Int(signedDifference.rounded())
        if rounded == 0 { return "相同（0 次/分）" }
        return rounded > 0 ? "把脉高 \(rounded) 次/分" : "把脉低 \(-rounded) 次/分"
    }

    public var noteText: String {
        "两次测量\(timeGapText)，不在同一时刻，差值不代表谁测错了，也不能据此判断异常。"
    }

    public static func compare(ecgRate: Double, ecgDate: Date,
                               pulseRate: Double, pulseDate: Date) -> ECGPulseComparison? {
        guard ecgRate.isFinite, pulseRate.isFinite, ecgRate > 0, pulseRate > 0 else {
            return nil
        }
        let gap = abs(pulseDate.timeIntervalSince(ecgDate))
        let gapText: String
        if gap < 3600 {
            gapText = "相隔 \(max(1, Int(gap / 60))) 分钟"
        } else if gap < 86400 {
            gapText = "相隔 \(Int(gap / 3600)) 小时"
        } else {
            gapText = "相隔 \(Int((gap / 86400).rounded())) 天"
        }
        return ECGPulseComparison(ecgRate: ecgRate, pulseRate: pulseRate,
                                  signedDifference: pulseRate - ecgRate,
                                  timeGapText: gapText)
    }
}
